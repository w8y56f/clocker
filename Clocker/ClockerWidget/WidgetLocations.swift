// Copyright © 2015–2026 Adrak Studio LLC

import Foundation

struct WidgetLocation: Codable, Equatable {
    let label: String
    let timeZoneIdentifier: String?
}

enum WidgetLocations {
    static let kind = "ClockerLocations"

    static func read() throws -> [WidgetLocation] {
        try JSONDecoder().decode([WidgetLocation].self, from: Data(contentsOf: fileURL()))
    }

    static func write(_ locations: [WidgetLocation]) throws -> Bool {
        let url = try fileURL()
        guard (try? read()) != locations else { return false }
        try JSONEncoder().encode(locations).write(to: url, options: .atomic)
        return true
    }

    private static func fileURL() throws -> URL {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "ClockerWidgetAppGroup") as? String,
              !group.isEmpty,
              let directory = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
        else { throw CocoaError(.fileReadNoPermission) }
        return directory.appendingPathComponent("ClockerWidgetLocations.json")
    }
}
