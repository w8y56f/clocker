// Copyright © 2015–2026 Adrak Studio LLC

import AppIntents
import SwiftUI
import WidgetKit

private struct ClockEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

private struct ClockProvider: TimelineProvider {
    func placeholder(in context: Context) -> ClockEntry {
        ClockEntry(date: .now, snapshot: WidgetSnapshot(locations: [
            WidgetLocation(label: "Singapore", timeZoneIdentifier: "Asia/Singapore"),
            WidgetLocation(label: "Los Angeles", timeZoneIdentifier: "America/Los_Angeles"),
            WidgetLocation(label: "Seoul", timeZoneIdentifier: "Asia/Seoul"),
            WidgetLocation(label: "Sydney", timeZoneIdentifier: "Australia/Sydney"),
            WidgetLocation(label: "London", timeZoneIdentifier: "Europe/London"),
            WidgetLocation(label: "Tokyo", timeZoneIdentifier: "Asia/Tokyo"),
        ], dayMode: 0, showUTC: true, chinese: Locale.current.language.languageCode == .chinese))
    }

    func getSnapshot(in context: Context, completion: @escaping (ClockEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) :
            ClockEntry(date: .now, snapshot: try? WidgetLocations.read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ClockEntry>) -> Void) {
        let snapshot = try? WidgetLocations.read()
        let now = Date()
        let nextMinute = Date(timeIntervalSinceReferenceDate: (floor(now.timeIntervalSinceReferenceDate / 60) + 1) * 60)
        // Keep another hour of entries available if WidgetKit delays the next reload.
        let entries = [ClockEntry(date: now, snapshot: snapshot)] + (0..<120).map { minute in
            ClockEntry(date: nextMinute.addingTimeInterval(Double(minute * 60)), snapshot: snapshot)
        }
        completion(Timeline(entries: entries, policy: .after(nextMinute.addingTimeInterval(59 * 60))))
    }
}

// Handle taps in the widget so the system doesn't launch Clocker.
struct ClockWidgetTapIntent: AppIntent {
    static let title: LocalizedStringResource = "View Clocks"
    static let isDiscoverable = false
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult {
        .result()
    }
}

private struct ClockWidgetView: View {
    let entry: ClockEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetContentMargins) private var margins

    var body: some View {
        Button(intent: ClockWidgetTapIntent()) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(margins)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .containerBackground(Color(nsColor: .windowBackgroundColor), for: .widget)
    }

    private var content: some View {
        Group {
            if let snapshot = entry.snapshot, !snapshot.locations.isEmpty {
                let limit = family == .systemSmall ? 1 : (family == .systemMedium ? 3 : 6)
                VStack(spacing: 0) {
                    ForEach(Array(snapshot.locations.prefix(limit).enumerated()), id: \.offset) { index, location in
                        if index > 0 { Divider() }
                        row(location, snapshot: snapshot)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            } else {
                let chinese = entry.snapshot?.chinese ?? (Locale.current.language.languageCode == .chinese)
                if entry.snapshot == nil {
                    Text(chinese ? "请打开 Clocker 加载地点" : "Open Clocker to load locations")
                } else {
                    Text(chinese ? "请在 Clocker 中添加地点" : "Add a location in Clocker")
                }
            }
        }
    }

    private func row(_ location: WidgetLocation, snapshot: WidgetSnapshot) -> some View {
        let zone = location.timeZoneIdentifier.flatMap(TimeZone.init(identifier:)) ?? .autoupdatingCurrent
        let time = CardClock.formatted(entry.date, pattern: location.format, zone: zone,
                                       locale: Locale(identifier: "en_US_POSIX"))
        let day = CardClock.cardDate(at: entry.date, zone: zone, localZone: .autoupdatingCurrent,
                                     mode: snapshot.dayMode, locale: Locale(identifier: snapshot.chinese ? "zh-Hans" : "en_US"),
                                     translate: snapshot.translate)
        let offset = CardClock.utcOffsetString(seconds: zone.secondsFromGMT(for: entry.date))
        let small = family == .systemSmall
        let large = family == .systemLarge
        let name = HStack(spacing: 4) {
            if location.timeZoneIdentifier == nil {
                Image(systemName: "location.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(Text(snapshot.chinese ? "系统时区" : "System time zone"))
            }
            Text(verbatim: location.label).minimumScaleFactor(0.85)
        }.font(.system(size: large ? 14 : 13, weight: .bold))
        let digits = Text(verbatim: time)
            .font(.system(size: small ? 30 : (large ? 19 : 17), weight: .bold))
            .monospacedDigit()
            .minimumScaleFactor(0.7)
            .layoutPriority(1)

        return VStack(spacing: small ? 6 : 1) {
            if small {
                name
                digits
                if snapshot.showUTC { Text(verbatim: offset).foregroundStyle(.secondary) }
                if !day.isEmpty { Text(verbatim: day).foregroundStyle(.secondary) }
            } else {
                HStack(spacing: 6) {
                    name
                    Spacer(minLength: 0)
                    digits
                }
                if snapshot.showUTC || !day.isEmpty {
                    HStack(spacing: 6) {
                        if snapshot.showUTC { Text(verbatim: offset) }
                        Spacer(minLength: 0)
                        Text(verbatim: day)
                    }
                    .foregroundStyle(.secondary)
                }
            }
        }
        .font(.system(size: large || small ? 13 : 12))
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .accessibilityElement(children: .combine)
    }
}

@main
struct ClockerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetLocations.kind, provider: ClockProvider()) { entry in
            ClockWidgetView(entry: entry)
        }
        .configurationDisplayName("Clocker Time Zones")
        .description("See the current time in your saved locations.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}
