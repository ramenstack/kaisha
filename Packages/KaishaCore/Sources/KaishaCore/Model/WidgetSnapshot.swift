import Foundation

/// The minimal, versioned payload the sandboxed widget reads from the App Group container
/// (PRD §11 `WidgetSnapshot`). Labels and states only — never paths or tool targets.
public struct WidgetSnapshot: Codable, Sendable, Equatable {
    public struct Desk: Codable, Sendable, Equatable {
        /// Desk index, or -1 for a session in the break room (no free desk).
        public var deskIndex: Int
        public var label: String
        public var activityCode: String
        public var since: Date
        /// Human-readable activity, e.g. "Has a question for you". Optional for older snapshots.
        public var activityLabel: String?
        /// Whether this session needs the user. Optional for older snapshots.
        public var needsYou: Bool?
    }

    public var schema: Int
    public var generatedAt: Date
    public var needsYou: Int
    /// Needs-you sessions first, then by desk — the widget shows the top rows.
    public var desks: [Desk]

    public static let fileName = "snapshot.json"

    public init(schema: Int = 1, generatedAt: Date, needsYou: Int, desks: [Desk]) {
        self.schema = schema
        self.generatedAt = generatedAt
        self.needsYou = needsYou
        self.desks = desks
    }

    public init(office: OfficeSnapshot) {
        self.init(
            generatedAt: office.generatedAt,
            needsYou: office.needsYouCount,
            desks: office.allSessions.map { session in
                Desk(
                    deskIndex: session.deskIndex ?? -1, label: session.plateLabel,
                    activityCode: session.activity.code, since: session.activitySince,
                    activityLabel: session.activity.label, needsYou: session.activity.needsYou)
            })
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }

    public static func decode(_ data: Data) -> WidgetSnapshot? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let snapshot = try? decoder.decode(WidgetSnapshot.self, from: data), snapshot.schema == 1 else {
            return nil
        }
        return snapshot
    }
}
