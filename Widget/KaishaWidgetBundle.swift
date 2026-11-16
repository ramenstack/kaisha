import KaishaCore
import SwiftUI
import WidgetKit

@main
struct KaishaWidgetBundle: WidgetBundle {
    var body: some Widget {
        KaishaOfficeWidget()
    }
}

/// Phase 0 stub (PRD FR-27 lands in Phase 1): shows the needs-you count and desks from the
/// App Group snapshot, proving the app → widget data path (Spike S5).
struct KaishaOfficeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "KaishaOffice", provider: OfficeProvider()) { entry in
            OfficeWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Kaisha Office")
        .description("Who needs you, at a glance.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct OfficeEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct OfficeProvider: TimelineProvider {
    func placeholder(in context: Context) -> OfficeEntry {
        OfficeEntry(date: .now, snapshot: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (OfficeEntry) -> Void) {
        completion(OfficeEntry(date: .now, snapshot: Self.loadSnapshot()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<OfficeEntry>) -> Void) {
        let entry = OfficeEntry(date: .now, snapshot: Self.loadSnapshot())
        completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(15 * 60))))
    }

    static func loadSnapshot() -> WidgetSnapshot? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "KaishaAppGroup") as? String,
            let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group),
            let data = try? Data(contentsOf: container.appending(path: WidgetSnapshot.fileName))
        else { return nil }
        return WidgetSnapshot.decode(data)
    }
}

/// One session row: needs-you sessions get a red seal so the person waiting on you is obvious.
struct DeskRow: View {
    let desk: WidgetSnapshot.Desk

    var body: some View {
        let needsYou = desk.needsYou ?? false
        HStack(spacing: 4) {
            if needsYou {
                Image(systemName: "seal.fill").foregroundStyle(Color.red)
            }
            Text("\(desk.label) · \(desk.activityLabel ?? desk.activityCode)")
                .fontWeight(needsYou ? .semibold : .regular)
                .lineLimit(1)
        }
        .font(.caption2)
    }
}

struct OfficeWidgetView: View {
    let entry: OfficeEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("会社").font(.caption).foregroundStyle(.secondary)
                Spacer()
                if let snapshot = entry.snapshot {
                    Text(snapshot.generatedAt, style: .time).font(.caption2).foregroundStyle(.secondary)
                }
            }
            if let snapshot = entry.snapshot {
                Text("\(snapshot.needsYou)")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(snapshot.needsYou > 0 ? Color.red : Color.primary)
                Text(snapshot.needsYou == 1 ? "needs you" : "need you")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if family == .systemMedium {
                    ForEach(Array(snapshot.desks.prefix(4).enumerated()), id: \.offset) { _, desk in
                        DeskRow(desk: desk)
                    }
                }
            } else {
                Text("Open Kaisha to start").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }
}
