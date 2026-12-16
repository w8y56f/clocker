// Copyright © 2015–2026 Adrak Studio LLC

import Cocoa
import CoreLoggerKit
import CoreModelKit

final class FavouriteCheckboxCell: NSButtonCell {
    override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {
        // Align the checkbox glyph with the adjacent text without shifting its hit area.
        let verticalOffset: CGFloat = controlView.isFlipped ? -4 : 4
        super.draw(withFrame: cellFrame.offsetBy(dx: 0, dy: verticalOffset), in: controlView)
    }
}

struct PreferencesDataSourceConstants {
    static let timezoneNameIdentifier = "formattedAddress"
    static let customLabelIdentifier = "label"
    static let availableTimezoneIdentifier = "availableTimezones"
    static let favoriteTimezoneIdentifier = "favouriteTimezone"
}

protocol PreferenceSelectionUpdates: AnyObject {
    func preferenceSelectionDataSourceMarkAsFavorite(_ dataObject: TimezoneData)
    func preferenceSelectionDataSourceUnfavourite(_ dataObject: TimezoneData)
    func preferenceSelectionDataSourceRefreshTimezoneTable()
    func preferenceSelectionDataSourceRefreshMainTableView()
    func preferenceSelectionDataSourceTableViewSelectionDidChange(_ status: Bool)
    func preferenceSelectionDataSourceTable(didClick tableColumn: NSTableColumn)
}

class PreferencesDataSource: NSObject {
    private weak var updateDelegate: PreferenceSelectionUpdates?
    private let store: DataStore
    // A draft permutes saved row indices, so identical locations remain independent.
    private var snapshot: [Data] = []
    private var order: [Int] = []
    var orderDidChange: ((Bool) -> Void)?

    var selectedTimezones: [Data] {
        order.map { snapshot[$0] }
    }

    func synchronize(reset: Bool = false) {
        let latest = store.timezones()
        guard reset || latest != snapshot else { return }
        if !reset && latest.starts(with: snapshot) {
            order.append(contentsOf: snapshot.count..<latest.count)
        } else if reset || !sameLocations(in: latest) {
            order = Array(latest.indices)
        }
        snapshot = latest
        orderDidChange?(!order.elementsEqual(snapshot.indices))
    }

    private func sameLocations(in latest: [Data]) -> Bool {
        guard latest.count == snapshot.count else { return false }
        for (old, new) in zip(snapshot, latest) where old != new {
            guard !snapshot.contains(new),
                  let before = TimezoneData.customObject(from: old),
                  let after = TimezoneData.customObject(from: new) else { return false }
            if before.isSystemTimezone && after.isSystemTimezone { continue }
            guard before.placeID == after.placeID, before.timezoneID == after.timezoneID,
                  before.isSystemTimezone == after.isSystemTimezone else { return false }
        }
        return true
    }

    func sort(by precedes: (Data, Data) -> Bool) {
        synchronize()
        let saved = snapshot
        order.sort { precedes(saved[$0], saved[$1]) }
        orderDidChange?(!order.elementsEqual(snapshot.indices))
    }

    func applyOrder() {
        synchronize()
        guard !order.elementsEqual(snapshot.indices) else { return }
        store.setTimezones(selectedTimezones)
        synchronize(reset: true)
    }

    func remove(rows: IndexSet) {
        guard !rows.isEmpty, store.timezones() == snapshot, rows.allSatisfy(order.indices.contains) else { return }
        let removed = IndexSet(rows.map { order[$0] })
        order = order.filter { !removed.contains($0) }.map { $0 - removed.count(in: 0..<$0) }
        for index in removed.reversed() { snapshot.remove(at: index) }
        store.setTimezones(snapshot)
        orderDidChange?(!order.elementsEqual(snapshot.indices))
    }

    init(with store: DataStore, callbackDelegate delegate: PreferenceSelectionUpdates) {
        self.store = store
        updateDelegate = delegate
        super.init()
        synchronize()
    }
}

extension PreferencesDataSource: NSTableViewDelegate {
    func tableViewSelectionDidChange(_ notification: Notification) {
        if let tableView = notification.object as? NSTableView {
            updateDelegate?.preferenceSelectionDataSourceTableViewSelectionDidChange(tableView.selectedRow == -1)
        }
    }

    func tableView(_: NSTableView, writeRowsWith rowIndexes: IndexSet, to pboard: NSPasteboard) -> Bool {
        let data = NSKeyedArchiver.clocker_archive(with: rowIndexes)

        pboard.declareTypes([.dragSession], owner: self)
        pboard.setData(data, forType: .dragSession)

        return true
    }

    func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo, row: Int, dropOperation _: NSTableView.DropOperation) -> Bool {
        guard info.draggingSource as? NSTableView === tableView, store.timezones() == snapshot else { return false }
        let pBoard = info.draggingPasteboard

        guard let data = pBoard.data(forType: .dragSession) else {
            assertionFailure("Data was unexpectedly nil")
            return false
        }

        guard let rowIndexes = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSIndexSet.self, from: data) else {
            assertionFailure("Row was unexpectedly nil")
            return false
        }

        let moving = rowIndexes as IndexSet
        guard !moving.isEmpty, moving.allSatisfy(order.indices.contains), (0...order.count).contains(row) else { return false }
        let entries = moving.map { order[$0] }
        let destination = row - moving.count(in: 0..<row)
        for index in moving.reversed() { order.remove(at: index) }
        order.insert(contentsOf: entries, at: destination)
        tableView.reloadData()
        tableView.deselectAll(nil)
        orderDidChange?(!order.elementsEqual(snapshot.indices))
        return true
    }

    func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo,
                   proposedRow row: Int, proposedDropOperation _: NSTableView.DropOperation) -> NSDragOperation {
        guard info.draggingSource as? NSTableView === tableView else { return [] }
        tableView.setDropRow(row, dropOperation: .above)
        return .move
    }

    func tableView(_: NSTableView, didClick tableColumn: NSTableColumn) {
        updateDelegate?.preferenceSelectionDataSourceTable(didClick: tableColumn)
    }
}

extension PreferencesDataSource: NSTableViewDataSource {
    func numberOfRows(in _: NSTableView) -> Int {
        return selectedTimezones.count
    }

    func tableView(_: NSTableView, objectValueFor tableColumn: NSTableColumn?, row: Int) -> Any? {
        var selectedDataSource: TimezoneData?

        if selectedTimezones.count > row,
           let model = TimezoneData.customObject(from: selectedTimezones[row])
        {
            selectedDataSource = model
        }

        if tableColumn?.identifier.rawValue == PreferencesDataSourceConstants.timezoneNameIdentifier {
            return handleTimezoneNameIdentifier(selectedDataSource)
        }

        if tableColumn?.identifier.rawValue == PreferencesDataSourceConstants.customLabelIdentifier {
            return selectedDataSource?.customLabel ?? ""
        }

        if tableColumn?.identifier.rawValue == PreferencesDataSourceConstants.favoriteTimezoneIdentifier {
            return selectedDataSource?.isFavourite ?? 0
        }

        return nil
    }

    private func handleTimezoneNameIdentifier(_ selectedDataSource: TimezoneData?) -> Any? {
        guard let model = selectedDataSource else {
            return nil
        }

        if let address = model.formattedAddress, address.isEmpty == false {
            return model.formattedAddress
        }

        return model.timezone()
    }

    func tableView(_: NSTableView, setObjectValue object: Any?, for _: NSTableColumn?, row: Int) {
        synchronize()
        guard order.indices.contains(row), let dataObject = TimezoneData.customObject(from: selectedTimezones[row]) else {
            return
        }

        if let edit = object as? String {
            setNewLabel(edit, for: dataObject, at: row)
        } else if let isFavouriteValue = object as? NSNumber {
            dataObject.isFavourite = isFavouriteValue.intValue
            insert(timezone: dataObject, at: row)
            dataObject.isFavourite == 1 ?
                updateDelegate?.preferenceSelectionDataSourceMarkAsFavorite(dataObject) :
                updateDelegate?.preferenceSelectionDataSourceUnfavourite(dataObject)
            updateStatusItem()
            updateDelegate?.preferenceSelectionDataSourceRefreshTimezoneTable()
        }

        updateDelegate?.preferenceSelectionDataSourceRefreshMainTableView()
    }

    private func setNewLabel(_ label: String, for dataObject: TimezoneData, at row: Int) {
        let formattedValue = label.trimmingCharacters(in: NSCharacterSet.whitespacesAndNewlines)

        if selectedTimezones.count > row {
            Logger.log(object: [
                "Old Label": dataObject.customLabel ?? "Error",
                "New Label": formattedValue,
            ],
            for: "Custom Label Changed")

            dataObject.setLabel(formattedValue)

            insert(timezone: dataObject, at: row)

            updateMenubarTitles()
        } else {
            Logger.log(object: [
                "MethodName": "SetObjectValue",
                "Selected Timezone Count": selectedTimezones.count,
                "Current Row": row,
            ],
            for: "Error in selected row count")
        }
    }

    private func insert(timezone: TimezoneData, at index: Int) {
        guard let encodedObject = NSKeyedArchiver.clocker_archive(with: timezone) else {
            return
        }
        guard store.timezones() == snapshot else {
            synchronize()
            updateDelegate?.preferenceSelectionDataSourceRefreshTimezoneTable()
            return
        }
        snapshot[order[index]] = encodedObject
        store.setTimezones(snapshot)
    }

    private func updateMenubarTitles() {
        if let appDelegate = NSApplication.shared.delegate as? AppDelegate {
            appDelegate.setupMenubarTimer()
        }
    }

    // TODO: This probably does not need to be used
    private func updateStatusItem() {
        guard let statusItem = (NSApplication.shared.delegate as? AppDelegate)?.statusItemForPanel() else {
            return
        }

        statusItem.refresh()
    }
}
