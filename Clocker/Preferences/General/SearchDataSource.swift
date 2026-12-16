// Copyright © 2015–2026 Adrak Studio LLC

import Cocoa
import CoreModelKit

enum RowType {
    case city
    case timezone
}

enum SearchLocation {
    case onboarding
    case preferences
}

private enum CountryIndex {
    static let zones: [String: String] = {
        guard let url = Bundle.main.url(forResource: "zone", withExtension: "tab"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [:] }
        var result: [String: String] = [:]
        for line in text.split(separator: "\n") where !line.hasPrefix("#") {
            let fields = line.split(separator: "\t")
            guard fields.count >= 3 else { continue }
            result[String(fields[2])] = String(fields[0])
        }
        result["Asia/Calcutta"] = result["Asia/Kolkata"]
        return result
    }()

    static let names: [String: Set<String>] = {
        let locales = [Locale(identifier: "en_US"), Locale(identifier: "zh_Hans")]
        var names: [String: Set<String>] = [
            "US": ["usa", "united states of america"], "GB": ["uk", "britain", "great britain"],
            "CN": ["china", "中国"], "KR": ["republic of korea", "南韩"], "KP": ["北韩"],
        ]
        for code in Set(zones.values) {
            for locale in locales {
                if let name = locale.localizedString(forRegionCode: code) {
                    names[code, default: []].insert(name.lowercased())
                }
            }
        }
        return names
    }()

    static func matches(_ query: String) -> Set<String> {
        if query == "korea" { return ["KR", "KP"] }
        let exact = names.filter { $0.key.lowercased() == query || $0.value.contains(query) }
        if !exact.isEmpty { return Set(exact.keys) }
        guard query.count >= 3 else { return [] }
        return Set(names.filter { $0.value.contains { $0.contains(query) } }.keys)
    }
}

struct TimezoneMetadata {
    let timezone: NSTimeZone
    let tags: Set<String>
    let formattedName: String
    let abbreviation: String
    fileprivate var countryCode: String? { CountryIndex.zones[formattedName] }
}

class SearchDataSource: NSObject {
    private var searchField: NSSearchField!
    private var matchedCountries = Set<String>()
    private var resultsChanged = false
    private var finalArray: [RowType] = []
    private var location: SearchLocation = .preferences
    private var dataTask: URLSessionDataTask? = .none
    private static let aliases: [String: Set<String>] = [
        "Asia/Calcutta": ["india", "indian", "kolkata", "calcutta", "mumbai", "delhi", "hyderabad", "noida"],
        "America/Los_Angeles": ["pst", "pdt", "los angeles", "california", "san francisco", "bay area", "pacific standard time"],
        "America/New_York": ["est", "edt", "florida", "new york"],
    ]

    private var filteredArray: [TimezoneData] = [] // Filtered results from the Google API
    private var timezoneArray: [TimezoneMetadata] = [] // All timezones
    var timezoneFilteredArray: [TimezoneMetadata] = [] // Filtered timezones list based on search input

    init(with searchField: NSSearchField, location: SearchLocation = .preferences) {
        super.init()
        self.searchField = searchField
        self.location = location
        setupTimezoneDatasource()
        calculateChangesets()
    }

    func cleanupFilterArray() {
        filteredArray = []
    }

    func setFilteredArrayValue(_ newArray: [TimezoneData]) {
        resultsChanged = true
        filteredArray = newArray
    }

    func placeForRow(_ row: Int) -> RowType {
        return finalArray[row]
    }

    // Returns result from finalArray based on the type i.e. city or timezone
    func retrieveResult(_ row: Int) -> Any? {
        let currentRowType = finalArray[row]

        switch currentRowType {
        case .timezone:
            return retrieveSelectedTimezone(row)
        case .city:
            if filteredArray.count == 0 {
                return nil
            }
            let timezoneData = filteredArray[row % filteredArray.count]
            return timezoneData
        }
    }

    func retrieveFilteredResultFromGoogleAPI(_ index: Int) -> TimezoneData? {
        if index >= filteredArray.count {
            return nil
        }

        return filteredArray[index % filteredArray.count]
    }

    func resultsCount() -> Int {
        return finalArray.count
    }

    private func setupTimezoneDatasource() {
        timezoneArray = []

        let anywhereOnEarth = TimezoneMetadata(timezone: NSTimeZone(abbreviation: "GMT-1200")!,
                                               tags: ["aoe", "anywhere on earth"],
                                               formattedName: "Anywhere on Earth",
                                               abbreviation: "AOE")
        let utcTimezone = TimezoneMetadata(timezone: NSTimeZone(abbreviation: "GMT")!,
                                           tags: ["utc", "gmt", "universal"],
                                           formattedName: "UTC",
                                           abbreviation: "GMT")

        timezoneArray.append(anywhereOnEarth)
        timezoneArray.append(utcTimezone)

        for identifier in TimeZone.knownTimeZoneIdentifiers {
            if let timezoneObject = TimeZone(identifier: identifier) {
                // Force-cast explicity since we get the identifier from `knownTimeZoneIdentifiers`
                let abbreviation = timezoneObject.abbreviation()!
                let identifier = timezoneObject.identifier
                var tags: Set<String> = [abbreviation.lowercased(), identifier.lowercased()]
                let aliasKey = identifier == "Asia/Kolkata" ? "Asia/Calcutta" : identifier
                if let aliases = Self.aliases[aliasKey] {
                    tags.formUnion(aliases)
                }

                let timezoneIdentifier = NSTimeZone(name: identifier)!
                let timezoneMetadata = TimezoneMetadata(timezone: timezoneIdentifier,
                                                        tags: tags,
                                                        formattedName: identifier,
                                                        abbreviation: abbreviation)
                timezoneArray.append(timezoneMetadata)
            }
        }
    }

    @discardableResult func calculateChangesets() -> Bool {
        var changesets: [RowType] = []

        func addTimezonesIfNeeded(_ data: [TimezoneMetadata]) {
            data.forEach { _ in
                changesets.append(.timezone)
            }
        }

        if searchField.stringValue.isEmpty, location == .preferences {
            addTimezonesIfNeeded(timezoneArray)
        } else {
            filteredArray.forEach { _ in
                changesets.append(.city)
            }
            addTimezonesIfNeeded(timezoneFilteredArray)
        }

        defer { resultsChanged = false }
        if changesets != finalArray || (resultsChanged && !searchField.stringValue.isEmpty) {
            finalArray = changesets
            return true
        }

        return false
    }

    func searchTimezones(_ searchString: String) {
        let query = searchString.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        matchedCountries = CountryIndex.matches(query)
        let countryOnly = query == "korea" || matchedCountries.contains { code in
            code.lowercased() == query || CountryIndex.names[code]?.contains(query) == true
        }
        timezoneFilteredArray = timezoneArray.filter { metadata in
            if let code = metadata.countryCode, matchedCountries.contains(code) { return true }
            return !countryOnly && metadata.tags.contains { $0.contains(query) }
        }
        if query == "korea", let seoul = timezoneFilteredArray.firstIndex(where: { $0.countryCode == "KR" }) {
            timezoneFilteredArray.swapAt(0, seoul)
        }
        resultsChanged = true
    }

    func retrieveSelectedTimezone(_ selectedIndex: Int) -> TimezoneMetadata {
        if searchField.stringValue.isEmpty { return timezoneArray[selectedIndex] }
        // Remote city results precede the local time zones.
        return timezoneFilteredArray[selectedIndex - filteredArray.count]
    }
}

extension SearchDataSource: NSTableViewDataSource {
    func numberOfRows(in _: NSTableView) -> Int {
        return finalArray.count
    }

    func tableView(_ tableView: NSTableView, viewFor _: NSTableColumn?, row: Int) -> NSView? {
        let currentRowType = finalArray[row]

        switch currentRowType {
        case .timezone:
            return timezoneCell(tableView, currentRowType, row)
        case .city:
            return cityCell(tableView, currentRowType, row)
        }
    }
}

extension SearchDataSource: NSTableViewDelegate {
    func tableView(_: NSTableView, heightOfRow _: Int) -> CGFloat {
        return 30
    }
}

extension SearchDataSource {
    private func timezoneCell(_ tableView: NSTableView, _: RowType, _ row: Int) -> NSView? {
        if let message = tableView.makeView(withIdentifier: NSUserInterfaceItemIdentifier(rawValue: "resultCell"), owner: self) as? SearchResultTableViewCell {
            let metadata = retrieveSelectedTimezone(row)
            var title = metadata.formattedName + " (\(metadata.abbreviation))"
            if !searchField.stringValue.isEmpty, let code = metadata.countryCode,
               matchedCountries.contains(code),
               let name = InterfaceLanguage.panelDateLocale.localizedString(forRegionCode: code) {
                title += " · " + name
            }
            message.sourceName.stringValue = title
            message.sourceName.toolTip = title
            return message
        }
        return nil
    }

    private func cityCell(_ tableView: NSTableView, _: RowType, _ row: Int) -> NSView? {
        if let cityCell = tableView.makeView(withIdentifier: NSUserInterfaceItemIdentifier(rawValue: "resultCell"), owner: self) as? SearchResultTableViewCell {
            let timezoneData = filteredArray[row % filteredArray.count]
            cityCell.sourceName.stringValue = timezoneData.formattedAddress ?? "Error"
            cityCell.sourceName.toolTip = cityCell.sourceName.stringValue
            return cityCell
        }

        return nil
    }
}

class SearchResultTableViewCell: NSTableCellView {
    @IBOutlet var sourceName: NSTextField!
}

class HeaderTableViewCell: NSTableCellView {
    @IBOutlet var headerField: NSTextField!
}
