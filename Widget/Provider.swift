import KaishaCore
import WidgetKit

struct OfficeEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

/// Reads the App Group `snapshot.json` the app writes (FR-27). The app reloads timelines when
/// the needs-you count changes; otherwise the widget refreshes every 15 min and says "as of".
struct OfficeProvider: TimelineProvider {
    func placeholder(in context: Context) -> OfficeEntry {
        OfficeEntry(date: .now, snapshot: .preview)
    }

    func getSnapshot(in context: Context, completion: @escaping (OfficeEntry) -> Void) {
        completion(OfficeEntry(date: .now, snapshot: context.isPreview ? .preview : Self.loadSnapshot()))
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

extension WidgetSnapshot {
    /// Gallery / placeholder content (no real data).
    static let preview = WidgetSnapshot(
        generatedAt: .now, needsYou: 1,
        desks: [
            .init(
                deskIndex: 0, label: "Payments API", activityCode: "needsPermission",
                since: .now.addingTimeInterval(-90),
                activityLabel: "Needs your OK for Bash", needsYou: true),
            .init(deskIndex: 1, label: "Docs site", activityCode: "coding", since: .now.addingTimeInterval(-300)),
            .init(deskIndex: 2, label: "Refactor", activityCode: "waitingOnPR", since: .now.addingTimeInterval(-900)),
            .init(deskIndex: 3, label: "Research", activityCode: "idle", since: .now.addingTimeInterval(-1200)),
        ],
        usage: .init(
            fiveHourPct: 62, fiveHourResetsAt: .now.addingTimeInterval(7200), sevenDayPct: 24,
            sevenDayResetsAt: .now.addingTimeInterval(3 * 86400), limitsCapturedAt: .now, todayCostUSD: 12.4,
            todayTokens: 18_300_000))
}
