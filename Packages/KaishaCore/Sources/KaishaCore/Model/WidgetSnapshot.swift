import Foundation

/// The minimal, versioned payload the sandboxed widget reads from the App Group container
/// (PRD §11 `WidgetSnapshot`). Labels and states only — never paths or tool targets.
public struct WidgetSnapshot: Codable, Sendable, Equatable {
    public struct Desk: Codable, Sendable, Equatable {
        public var deskIndex: Int
        public var label: String
        public var activityCode: String
        public var since: Date
    }

    public var schema: Int
    public var generatedAt: Date
    public var needsYou: Int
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
            desks: office.seated.compactMap { session in
                session.deskIndex.map {
                    Desk(
                        deskIndex: $0, label: session.plateLabel, activityCode: session.activity.code,
                        since: session.activitySince)
                }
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
