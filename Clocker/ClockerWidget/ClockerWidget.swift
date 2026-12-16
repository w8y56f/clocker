// Copyright © 2015–2026 Adrak Studio LLC

import SwiftUI
import WidgetKit

private struct ClockEntry: TimelineEntry {
    let date: Date
    let locations: [WidgetLocation]?
}

private struct ClockProvider: TimelineProvider {
    func placeholder(in context: Context) -> ClockEntry {
        ClockEntry(date: .now, locations: [
            WidgetLocation(label: "Singapore", timeZoneIdentifier: "Asia/Singapore"),
            WidgetLocation(label: "Los Angeles", timeZoneIdentifier: "America/Los_Angeles"),
            WidgetLocation(label: "Seoul", timeZoneIdentifier: "Asia/Seoul"),
        ])
    }

    func getSnapshot(in context: Context, completion: @escaping (ClockEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) :
            ClockEntry(date: .now, locations: try? WidgetLocations.read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ClockEntry>) -> Void) {
        let locations = try? WidgetLocations.read()
        let now = Date()
        let nextMinute = Date(timeIntervalSinceReferenceDate: (floor(now.timeIntervalSinceReferenceDate / 60) + 1) * 60)
        let entries = [ClockEntry(date: now, locations: locations)] + (0..<60).map { minute in
            ClockEntry(date: nextMinute.addingTimeInterval(Double(minute * 60)), locations: locations)
        }
        completion(Timeline(entries: entries, policy: .after(nextMinute.addingTimeInterval(3600))))
    }
}

private struct ClockWidgetView: View {
    let entry: ClockEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if let locations = entry.locations, !locations.isEmpty {
                HStack(spacing: 12) {
                    ForEach(Array(locations.prefix(family == .systemSmall ? 1 : 3).enumerated()), id: \.offset) { _, location in
                        clock(for: location)
                            .frame(maxWidth: .infinity)
                    }
                }
            } else if entry.locations == nil {
                Text("Open Clocker to load locations")
            } else {
                Text("Add a location in Clocker")
            }
        }
        .multilineTextAlignment(.center)
        .containerBackground(.fill.tertiary, for: .widget)
    }

    private func clock(for location: WidgetLocation) -> some View {
        let timeZone = location.timeZoneIdentifier.flatMap(TimeZone.init(identifier:)) ?? .autoupdatingCurrent
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let time = calendar.dateComponents([.hour, .minute], from: entry.date)
        let hour = Double(time.hour ?? 0)
        let minute = Double(time.minute ?? 0)

        return VStack(spacing: 5) {
            ZStack {
                Circle().strokeBorder(.secondary, lineWidth: 1)
                ForEach(0..<12) { tick in
                    VStack {
                        Capsule().fill(.secondary)
                            .frame(width: 1, height: tick.isMultiple(of: 3) ? 6 : 3)
                        Spacer(minLength: 0)
                    }
                    .padding(3)
                    .rotationEffect(.degrees(Double(tick) * 30))
                }
                hand(length: 15, width: 3, degrees: hour * 30 + minute / 2)
                hand(length: 22, width: 2, degrees: minute * 6)
            }
            .frame(width: 58, height: 58)
            .accessibilityHidden(true)
            Text(location.label).font(.caption).lineLimit(1)
            Text(entry.date, format: Date.FormatStyle(date: .omitted, time: .shortened, timeZone: timeZone))
                .font(.caption.monospacedDigit())
        }
        .accessibilityElement(children: .combine)
    }

    private func hand(length: CGFloat, width: CGFloat, degrees: Double) -> some View {
        Capsule()
            .frame(width: width, height: length)
            .offset(y: -length / 2)
            .rotationEffect(.degrees(degrees))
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
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
