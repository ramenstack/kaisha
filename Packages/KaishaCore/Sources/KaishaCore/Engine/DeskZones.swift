import Foundation

/// Desks by activity (FR-33): active sessions sit near the windows; sessions quiet for a few
/// minutes move to desks farther away. Which desks are near the windows comes from the app's
/// layout (`SessionPipeline.setWindowDeskOrder`).
public enum DeskZones {
    /// Quiet this long and a session moves away from the windows.
    public static let backAfter: TimeInterval = 5 * 60

    public enum Zone: Sendable, Equatable {
        /// Working, needs you, just finished or arriving: a desk near the windows.
        case window
        /// Quiet for `backAfter` or more: a desk away from the windows.
        case back
        /// On the way out: stays where it is.
        case keep
    }

    public static func zone(for session: SessionState, now: Date) -> Zone {
        switch session.activity {
        case .leaving:
            return .keep
        case .idle, .napping, .waitingOnPR:
            guard let start = session.idleStartedAt else { return .window }
            return now.timeIntervalSince(start) >= backAfter ? .back : .window
        default:
            return .window
        }
    }
}

extension DeskAllocator {
    /// Zoned desks (FR-33). `windowOrder` lists desk indices nearest-the-windows first; the first
    /// half is the window zone, the rest the back zone. A session keeps its desk while that desk is
    /// in its zone. Otherwise it takes a free desk in its zone (window zone: nearest the windows
    /// first; back zone: farthest first), and stays put when its zone is full. Pinned desks
    /// (`preferred`, from Pin Desk) win over zones. Sessions without any free desk map to `nil`.
    public mutating func assign(
        zoned sessions: [(id: String, zone: DeskZones.Zone)], now: Date, preferred: [String: Int] = [:],
        windowOrder: [Int]
    ) -> [String: Int?] {
        let order = Self.completeOrder(windowOrder, deskCount: deskCount)
        let windowZone = Set(order.prefix(deskCount / 2))
        let backOrder = Array(order.reversed())
        func fits(_ desk: Int, _ zone: DeskZones.Zone) -> Bool {
            switch zone {
            case .window: windowZone.contains(desk)
            case .back: !windowZone.contains(desk)
            case .keep: true
            }
        }

        var taken = Set<Int>()
        var result: [String: Int?] = [:]
        func take(_ id: String, _ desk: Int) {
            taken.insert(desk)
            result[id] = desk
        }
        func firstFree(_ desks: [Int], where condition: (Int) -> Bool = { _ in true }) -> Int? {
            desks.first { !taken.contains($0) && condition($0) }
        }

        // 1. Pinned desks.
        for (id, _) in sessions {
            if let pin = preferred[id], pin >= 0, pin < deskCount, !taken.contains(pin) { take(id, pin) }
        }
        // 2. Sessions already at a desk in their zone keep it (oldest assignment first).
        let current = sessions.filter { result[$0.id] == nil }
            .compactMap { session in records[session.id].map { (session: session, record: $0) } }
            .filter { $0.record.deskIndex < deskCount }
            .sorted { ($0.record.assignedAt, $0.session.id) < ($1.record.assignedAt, $1.session.id) }
        for (session, record) in current where fits(record.deskIndex, session.zone) && !taken.contains(record.deskIndex)
        {
            take(session.id, record.deskIndex)
        }
        // 3. Sessions at a desk in the wrong zone move when their zone has room, else stay put.
        for (session, record) in current where result[session.id] == nil {
            let target =
                switch session.zone {
                case .window: firstFree(order) { windowZone.contains($0) }
                case .back: firstFree(backOrder) { !windowZone.contains($0) }
                case .keep: Int?.none
                }
            if let target {
                take(session.id, target)
            } else if !taken.contains(record.deskIndex) {
                take(session.id, record.deskIndex)
            }
        }
        // 4. Newcomers (and anyone whose desk was taken): their zone first, then any free desk.
        for (id, zone) in sessions where result[id] == nil {
            let desk =
                switch zone {
                case .back: firstFree(backOrder) { !windowZone.contains($0) } ?? firstFree(backOrder)
                case .window, .keep: firstFree(order) { windowZone.contains($0) } ?? firstFree(order)
                }
            if let desk { take(id, desk) } else { result[id] = .some(nil) }
        }

        record(result, now: now)
        pruneRecords(now: now)
        return result
    }

    /// Remembers this round's desks: unchanged desks are refreshed, moves start a new record.
    private mutating func record(_ result: [String: Int?], now: Date) {
        for (id, desk) in result {
            guard let desk else { continue }
            if records[id]?.deskIndex == desk {
                records[id]?.lastSeenAt = now
            } else {
                records[id] = DeskRecord(
                    deskIndex: desk, assignedAt: now, lastSeenAt: now, pinned: records[id]?.pinned ?? false)
            }
        }
    }

    /// `windowOrder` cleaned up: valid, unique desk indices, then any desks it left out.
    static func completeOrder(_ windowOrder: [Int], deskCount: Int) -> [Int] {
        var seen = Set<Int>()
        let valid = windowOrder.filter { $0 >= 0 && $0 < deskCount && seen.insert($0).inserted }
        return valid + (0..<deskCount).filter { !seen.contains($0) }
    }
}
