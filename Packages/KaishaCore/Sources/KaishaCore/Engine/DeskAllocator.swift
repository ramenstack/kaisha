import Foundation

/// A persisted desk assignment (PRD §11 `DeskAssignment`).
public struct DeskRecord: Sendable, Equatable, Codable {
    public var deskIndex: Int
    public var assignedAt: Date
    public var lastSeenAt: Date
    public var pinned: Bool

    public init(deskIndex: Int, assignedAt: Date, lastSeenAt: Date, pinned: Bool = false) {
        self.deskIndex = deskIndex
        self.assignedAt = assignedAt
        self.lastSeenAt = lastSeenAt
        self.pinned = pinned
    }
}

/// Gives each session a stable desk (PRD FR-5). New sessions take a free desk in their zone, an active
/// newcomer the free window-zone desk nearest a window (`assign(zoned:…)`, DeskZones.swift, FR-33).
public struct DeskAllocator: Sendable, Equatable {
    public let deskCount: Int
    public internal(set) var records: [String: DeskRecord]
    public let retention: TimeInterval
    public let maxRecords: Int

    public init(
        deskCount: Int = 12, records: [String: DeskRecord] = [:], retention: TimeInterval = 7 * 24 * 3600,
        maxRecords: Int = 200
    ) {
        self.deskCount = deskCount
        self.records = records
        self.retention = retention
        self.maxRecords = maxRecords
    }

    /// Assigns desks to `sessionIds` (in arrival order). Sessions without a free desk map to `nil`.
    /// `preferred` (from Pin Desk) gives a new session its pinned desk when free; other new
    /// sessions avoid pinned desks while any other desk is free.
    public mutating func assign(_ sessionIds: [String], now: Date, preferred: [String: Int] = [:]) -> [String: Int?] {
        var taken = Set<Int>()
        var result: [String: Int?] = [:]

        // Keep existing desks, oldest assignment first, so conflicts resolve deterministically.
        let keepers = sessionIds.compactMap { id in records[id].map { (id, $0) } }
            .sorted { ($0.1.assignedAt, $0.0) < ($1.1.assignedAt, $1.0) }
        for (id, record) in keepers where record.deskIndex < deskCount && !taken.contains(record.deskIndex) {
            taken.insert(record.deskIndex)
            result[id] = record.deskIndex
            records[id]?.lastSeenAt = now
        }

        let reserved = Set(preferred.values)
        for id in sessionIds where result[id] == nil {
            let pinned = preferred[id].flatMap { $0 < deskCount && !taken.contains($0) ? $0 : nil }
            let unreserved = (0..<deskCount).first { !taken.contains($0) && !reserved.contains($0) }
            if let desk = pinned ?? unreserved ?? (0..<deskCount).first(where: { !taken.contains($0) }) {
                taken.insert(desk)
                result[id] = desk
                records[id] = DeskRecord(deskIndex: desk, assignedAt: now, lastSeenAt: now)
            } else {
                result[id] = .some(nil)
            }
        }

        pruneRecords(now: now)
        return result
    }

    mutating func pruneRecords(now: Date) {
        records = records.filter { $0.value.pinned || now.timeIntervalSince($0.value.lastSeenAt) <= retention }
        if records.count > maxRecords {
            let keep = records.sorted { $0.value.lastSeenAt > $1.value.lastSeenAt }.prefix(maxRecords)
            records = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
        }
    }
}
