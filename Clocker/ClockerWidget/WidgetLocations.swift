// Copyright © 2015–2026 Adrak Studio LLC

import Foundation

struct WidgetLocation: Codable, Equatable {
    let label: String
    let timeZoneIdentifier: String?
    var format: String = "h:mm a"
}

struct WidgetSnapshot: Codable, Equatable {
    let locations: [WidgetLocation]
    let dayMode: Int
    let showUTC: Bool
    let chinese: Bool

    func translate(_ key: String) -> String {
        guard chinese else { return key }
        switch key {
        case "Yesterday": return "昨天"
        case "Today": return "今天"
        case "Tomorrow": return "明天"
        default: return key
        }
    }
}

enum WidgetLocations {
    static let kind = "ClockerLocations"

    static func read() throws -> WidgetSnapshot {
        try JSONDecoder().decode(WidgetSnapshot.self, from: Data(contentsOf: fileURL()))
    }

    static func write(_ snapshot: WidgetSnapshot) throws -> Bool {
        let url = try fileURL()
        guard (try? read()) != snapshot else { return false }
        try JSONEncoder().encode(snapshot).write(to: url, options: .atomic)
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

enum CardClock {
    static func formatted(_ date: Date, pattern: String, zone: TimeZone, locale: Locale) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = zone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }

    static func utcOffsetString(seconds: Int) -> String {
        guard seconds != 0 else { return "UTC" }
        let minutes = abs(seconds) / 60
        let sign = seconds < 0 ? "−" : "+"
        let fraction = minutes % 60
        let suffix = fraction == 0 ? "" : String(format: ":%02d", fraction)
        return "UTC\(sign)\(minutes / 60)\(suffix)"
    }

    static func cardDate(at instant: Date, zone: TimeZone, localZone: TimeZone, mode: Int, locale: Locale,
                         translate: (String) -> String) -> String {
        let targetOffset = zone.secondsFromGMT(for: instant)
        let localOffset = localZone.secondsFromGMT(for: instant)
        let difference = hourDifference((targetOffset - localOffset) / 60)
        let label: String
        switch mode {
        case 0:
            // Compare the two civil dates on a common calendar, including across year boundaries.
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = .gmt
            let localDay = calendar.startOfDay(for: instant.addingTimeInterval(TimeInterval(localOffset)))
            let targetDay = calendar.startOfDay(for: instant.addingTimeInterval(TimeInterval(targetOffset)))
            switch calendar.dateComponents([.day], from: localDay, to: targetDay).day {
            case -1: label = translate("Yesterday")
            case 0: label = translate("Today")
            case 1: label = translate("Tomorrow")
            default: label = formatted(instant, pattern: "EEE", zone: zone, locale: locale)
            }
        case 1:
            label = formatted(instant, pattern: "EEE", zone: zone, locale: locale)
        case 2:
            let format = locale.language.languageCode == .chinese ? "M月d日" : "MMM d"
            label = formatted(instant, pattern: format, zone: zone, locale: locale)
        default: return ""
        }
        return label + ", " + difference
    }

    private static func hourDifference(_ minutes: Int) -> String {
        let magnitude = abs(minutes)
        let sign = minutes < 0 ? "-" : "+"
        let fraction = magnitude % 60
        return sign + String(magnitude / 60) + "h" + (fraction == 0 ? "" : " " + String(fraction) + "m")
    }
}
