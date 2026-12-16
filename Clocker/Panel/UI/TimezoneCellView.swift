// Copyright © 2015–2026 Adrak Studio LLC

import Cocoa
import CoreLoggerKit

class TimezoneCellView: NSTableCellView {
    @IBOutlet var customName: NSTextField!
    @IBOutlet var offsetLabel: NSTextField!
    @IBOutlet var relativeDate: NSTextField!
    @IBOutlet var time: NSTextField!
    @IBOutlet var sunriseSetTime: NSTextField!
    @IBOutlet var noteLabel: NSTextField!
    @IBOutlet var extraOptions: NSButton!
    @IBOutlet var sunriseImage: NSImageView!
    @IBOutlet var currentLocationIndicator: NSImageView!

    private static let minimumFontSizeForTime: Int = 10
    private static let minimumFontSizeForLabel: Int = 8

    var rowNumber: NSInteger = -1
    var isPopoverDisplayed: Bool = false

    override func awakeFromNib() {
        if ProcessInfo.processInfo.arguments.contains(UserDefaultKeys.testingLaunchArgument) {
            extraOptions.isHidden = false
            return
        }

        sunriseSetTime.alignment = .right

        canDrawSubviewsIntoLayer = true

        extraOptions.setAccessibility("extraOptionButton")
        customName.setAccessibility("CustomNameLabelForCell")
        noteLabel.setAccessibility("NoteLabel")
    }

    func setTextColor(color: NSColor) {
        [relativeDate, offsetLabel, customName, time, sunriseSetTime].forEach { $0?.textColor = color }
        noteLabel.textColor = .gray
    }

    var fullDateText = ""
    private static let weekdayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        return formatter
    }()
    private var detailWidth: NSLayoutConstraint?
    private var lastDetailWidth: CGFloat = -1
    var extraDetailHeight: CGFloat = 0

    override func layout() {
        super.layout()
        if bounds.width != lastDetailWidth, relativeDate != nil {
            arrangeDetails()
        }
    }

    private func arrangeDetails() {
        lastDetailWidth = bounds.width
        guard bounds.width > 0, let font = relativeDate.font else { return }
        func width(_ text: String, font: NSFont) -> CGFloat {
            text.isEmpty ? 0 : ceil((text as NSString).size(withAttributes: [.font: font]).width) + 6
        }
        let available = max(0, bounds.width - customName.frame.minX - 20)
        let offset = width(offsetLabel.stringValue, font: offsetLabel.font ?? font)
        let gap: CGFloat = offset > 0 ? 4 : 0
        let sun = sunriseSetTime.isHidden ? 0 : 24 + width(sunriseSetTime.stringValue, font: sunriseSetTime.font ?? font)
        var date = fullDateText
        if width(date, font: font) + offset + gap + sun > available {
            let weekday = date.prefix { $0 != "," }
            let english = Self.weekdayFormatter
            if let index = english.weekdaySymbols.firstIndex(of: String(weekday)) {
                date = english.shortWeekdaySymbols[index] + String(date.dropFirst(weekday.count))
            }
        }
        let moveSun = sun > 0 && width(date, font: font) + offset + gap + sun > available
        var split = false
        if width(date, font: font) + offset + gap > available, let separator = date.range(of: ", ") {
            date.replaceSubrange(separator, with: "\n")
            split = true
        }
        relativeDate.cell?.usesSingleLineMode = !split
        relativeDate.cell?.wraps = split
        relativeDate.stringValue = date
        let measured = date.components(separatedBy: "\n").map { width($0, font: font) }.max() ?? 0
        if detailWidth == nil {
            detailWidth = relativeDate.widthAnchor.constraint(equalToConstant: measured)
            detailWidth?.isActive = true
        }
        detailWidth?.constant = measured
        let dateHeight: CGFloat = split ? 42 : 22
        relativeDate.constraints.first { $0.identifier == "relative-day-height" }?.constant = dateHeight
        for constraint in constraints {
            switch constraint.identifier {
            case "sun-image-top", "sun-time-top": constraint.constant = moveSun ? dateHeight : -2
            case "sun-image-leading": constraint.constant = moveSun ? -offsetLabel.intrinsicContentSize.width : gap
            default: break
            }
        }
        extraDetailHeight = (split ? 20 : 0) + (moveSun ? 22 : 0)
    }

    func setupLayout() {
        currentLocationIndicator.toolTip = "This location follows your Mac’s system time zone.".localized()
        relativeDate.isHidden = fullDateText.isEmpty
        offsetLabel.isHidden = offsetLabel.stringValue.isEmpty
        let hasDetails = !relativeDate.isHidden || !offsetLabel.isHidden || !sunriseSetTime.isHidden
        let usesSecondLine = hasDetails || !currentLocationIndicator.isHidden
        for constraint in constraints where constraint.identifier == "custom-name-top-space" {
            constraint.constant = usesSecondLine ? 12 : 27
        }
        let sunriseWidth = sunriseSetTime.intrinsicContentSize.width
        for constraint in sunriseSetTime.constraints where constraint.identifier == "width" {
            constraint.constant = sunriseSetTime.isHidden ? 0 : max(0, sunriseWidth) + 3
        }

        setupTheme()
        arrangeDetails()
    }

    private func setupTheme() {
        let themer = Themer.shared()

        setTextColor(color: themer.mainTextColor())
        updateCardAppearance()

        extraOptions.image = themer.extraOptionsImage()
        extraOptions.alternateImage = themer.extraOptionsHighlightedImage()

        currentLocationIndicator.image = themer.currentLocationImage()

        setupTextSize()
    }

    func updateCardAppearance() {
        guard rowNumber >= 0 else { return }

        let themer = Themer.shared()
        wantsLayer = true
        layer?.cornerRadius = 9
        layer?.borderWidth = 1
        layer?.backgroundColor = themer.locationCardColor(for: rowNumber).cgColor
        layer?.borderColor = themer.panelCardBorderColor().cgColor
    }

    private func setupTextSize() {
        guard let userFontSize = DataStore.shared().retrieve(key: UserDefaultKeys.userFontSizePreference) as? NSNumber else {
            assertionFailure("User Font Size is in unexpected format")
            return
        }

        guard let customFont = customName.font,
              let timeFont = time.font
        else {
            assertionFailure("User Font Size is in unexpectedly nil")
            return
        }

        let newFontSize = CGFloat(TimezoneCellView.minimumFontSizeForLabel + (userFontSize.intValue * 1))
        let newTimeFontSize = CGFloat(TimezoneCellView.minimumFontSizeForTime + (userFontSize.intValue * 2))

        let fontManager = NSFontManager.shared

        customName.font = fontManager.convert(customFont, toSize: newFontSize)
        time.font = fontManager.convert(timeFont, toSize: newTimeFontSize)
    }

    @IBAction func showExtraOptions(_ sender: NSButton) {
        let isWindowFloating = DataStore.shared().shouldDisplay(ViewType.showAppInForeground)

        var searchView = superview

        while searchView != nil, searchView is PanelTableView == false {
            searchView = searchView?.superview
        }

        guard let panelTableView = searchView as? PanelTableView,
              let enclosingScroller = panelTableView.enclosingScrollView
        else {
            // We might be coming from the preview tableview!
            return
        }

        let visibleRect = enclosingScroller.contentView.visibleRect
        let range = panelTableView.rows(in: visibleRect)

        let count = range.length
        let currentRow = labs(rowNumber + 1 - count)
        let yCoordinate = CGFloat(currentRow * 68 + 34)

        let relativeRect = CGRect(x: 0,
                                  y: yCoordinate,
                                  width: frame.size.width,
                                  height: frame.size.height)

        if isWindowFloating == false {
            guard let panel = PanelController.panel() else { return }
            isPopoverDisplayed = panel.showNotesPopover(forRow: rowNumber,
                                                        relativeTo: bounds,
                                                        andButton: sender)
        } else {
            let floatingPanel = FloatingWindowController.shared()
            isPopoverDisplayed = floatingPanel.showNotesPopover(forRow: rowNumber,
                                                                relativeTo: superview?.convert(bounds, to: nil) ?? relativeRect,
                                                                andButton: sender)
        }

        Logger.log(object: nil, for: "Open Extra Options")
    }

    func setNoteLabel(hidden: Bool) {
        noteLabel.isHidden = hidden
        for constraint in noteLabel.constraints where constraint.identifier == "note-label-height" {
            constraint.constant = hidden ? 0 : 22
        }
    }

    private var panelTable: PanelTableView? {
        var ancestor = superview
        while let view = ancestor {
            if let table = view as? PanelTableView { return table }
            ancestor = view.superview
        }
        return nil
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let hit = super.hitTest(point) else { return nil }
        // AppKit asks the hit view whether to deliver the first click in an inactive window.
        if panelTable != nil, hit is NSTextField || hit is NSImageView {
            return self
        }
        return hit
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        panelTable != nil || super.acceptsFirstMouse(for: event)
    }

    override var mouseDownCanMoveWindow: Bool { false }

    override func mouseDown(with event: NSEvent) {
        guard event.clickCount == 1 else { return }

        if let table = panelTable, let window {
            let start = event.locationInWindow
            while let nextEvent = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
                if nextEvent.type == .leftMouseUp {
                    break
                }
                let point = nextEvent.locationInWindow
                if hypot(point.x - start.x, point.y - start.y) >= 4,
                   table.beginLocationDrag(from: self, event: nextEvent) {
                    return
                }
            }
        }

        let clipboardCopy = "\(customName.stringValue) - \(time.stringValue)"
        let pasteboard = NSPasteboard.general
        pasteboard.declareTypes([.string], owner: nil)
        pasteboard.setString(clipboardCopy, forType: .string)
        window?.contentView?.makeToast("Copied to Clipboard".localized())
        window?.endEditing(for: nil)
    }

    override func rightMouseDown(with event: NSEvent) {
        super.rightMouseDown(with: event)
        showExtraOptions(extraOptions)
        Logger.log(object: nil, for: "Right Click Open Options")
    }
}
