import Foundation

/// Time each session spent in each kind of state, per local day — the "hours per state" of the
/// daily office report. Counted only while Kaisha runs (gaps longer than `maxGap`, such as sleep
/// or Kaisha being closed, are not counted). Stores metadata only: name, project and branch.
public struct OfficeTimeLedger: Sendable, Equatable {
    public enum Bucket: String, Sendable, CaseIterable {
        case working, needsYou, waitingOnPR, idle, blocked

        /// Arriving, leaving and unknown aren't counted.
        public init?(_ activity: Activity) {
            switch activity {
            case .thinking, .coding, .running, .reading, .delegating, .compacting: self = .working
            case .needsPermission, .needsAnswer: self = .needsYou
            case .waitingOnPR: self = .waitingOnPR
            case .idle, .napping, .done: self = .idle
            case .error, .rateLimited: self = .blocked
            case .arriving, .leaving, .unknown: return nil
            }
        }

        public var title: String {
            switch self {
            case .working: "Working"
            case .needsYou: "Needs you"
            case .waitingOnPR: "Waiting on PR"
            case .idle: "Idle"
            case .blocked: "Blocked"
            }
        }
    }

    /// Seconds per bucket.
    public struct Durations: Codable, Sendable, Equatable {
        public var working: Double = 0
        public var needsYou: Double = 0
        public var waitingOnPR: Double = 0
        public var idle: Double = 0
        public var blocked: Double = 0

        public init() {}

        public subscript(bucket: Bucket) -> Double {
            get {
                switch bucket {
                case .working: working
                case .needsYou: needsYou
                case .waitingOnPR: waitingOnPR
                case .idle: idle
                case .blocked: blocked
                }
            }
            set {
                switch bucket {
                case .working: working = newValue
                case .needsYou: needsYou = newValue
                case .waitingOnPR: waitingOnPR = newValue
                case .idle: idle = newValue
                case .blocked: blocked = newValue
                }
            }
        }

        public var total: Double { Bucket.allCases.reduce(0) { $0 + self[$1] } }

        public mutating func add(_ other: Durations) {
            for bucket in Bucket.allCases { self[bucket] += other[bucket] }
        }
    }

    public struct SessionDay: Codable, Sendable, Equatable {
        public var name: String
        public var project: String
        public var branch: String?
        public var firstSeen: Date
        public var lastSeen: Date
        public var seconds: Durations
    }

    /// Longer gaps between observations (sleep, Kaisha closed) count as nothing.
    public static let maxGap: TimeInterval = 120
    public static let retentionDays = 35

    /// Local day (`YYYY-MM-DD`) → session id → that session's day.
    public private(set) var days: [String: [String: SessionDay]] = [:]
    private var lastAt: Date?
    private var lastBuckets: [String: Bucket] = [:]

    public init() {}

    /// Credits the time since the previous observation to the state each session was in, then
    /// records the sessions now present.
    public mutating func observe(_ sessions: [SessionState], at now: Date, calendar: Calendar) {
        if let lastAt, now > lastAt {
            let elapsed = min(now.timeIntervalSince(lastAt), Self.maxGap)
            let day = UsageLedger.dayString(lastAt, calendar: calendar)
            for (id, bucket) in lastBuckets {
                days[day]?[id]?.seconds[bucket] += elapsed
            }
        }
        let today = UsageLedger.dayString(now, calendar: calendar)
        var buckets: [String: Bucket] = [:]
        for session in sessions {
            var entry =
                days[today]?[session.id]
                ?? SessionDay(name: "", project: "", firstSeen: now, lastSeen: now, seconds: Durations())
            entry.name = Validate.clamp(session.name, maxLength: 80)
            entry.project = Validate.clamp(session.project, maxLength: 80)
            entry.branch = session.gitBranch.map { Validate.clamp($0, maxLength: 120) }
            entry.lastSeen = now
            days[today, default: [:]][session.id] = entry
            if let bucket = Bucket(session.activity) { buckets[session.id] = bucket }
        }
        lastAt = now
        lastBuckets = buckets
    }

    public func day(_ date: String) -> [String: SessionDay] { days[date] ?? [:] }

    public mutating func prune(now: Date, calendar: Calendar) {
        guard let oldest = calendar.date(byAdding: .day, value: -Self.retentionDays, to: now) else {
            return
        }
        let cutoff = UsageLedger.dayString(oldest, calendar: calendar)
        days = days.filter { $0.key >= cutoff }
    }
}

// MARK: - Persistence (`office-time.json`)

extension OfficeTimeLedger: Codable {
    private enum CodingKeys: String, CodingKey { case schema, days }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard try container.decode(Int.self, forKey: .schema) == 1 else {
            throw DecodingError.dataCorruptedError(
                forKey: .schema, in: container, debugDescription: "unknown schema")
        }
        days = try container.decode([String: [String: SessionDay]].self, forKey: .days)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(1, forKey: .schema)
        try container.encode(days, forKey: .days)
    }

    public static func == (lhs: OfficeTimeLedger, rhs: OfficeTimeLedger) -> Bool {
        lhs.days == rhs.days
    }
}

/// Persists the time ledger to `<appSupport>/office-time.json` (0600, directory 0700).
public struct OfficeTimeStore: Sendable {
    public let fileURL: URL

    public init(appSupport: URL) {
        fileURL = appSupport.appending(path: "office-time.json", directoryHint: .notDirectory)
    }

    public func load() -> OfficeTimeLedger {
        guard let data = try? Data(contentsOf: fileURL) else { return OfficeTimeLedger() }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode(OfficeTimeLedger.self, from: data)) ?? OfficeTimeLedger()
    }

    public func save(_ ledger: OfficeTimeLedger) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        do {
            try SecureFile.write(try encoder.encode(ledger), to: fileURL)
        } catch {
            Log.usage.error("Failed to save office time: \(String(describing: error), privacy: .public)")
        }
    }
}
