import Foundation

/// Owns the usage ledger and transcript cursors and persists them together, ledger first, so a
/// crash can at worst lose the last few seconds of usage, never count it twice (FR-15).
public actor UsageEngine {
    public nonisolated let initialCursors: [String: TranscriptCursor]

    private var ledger: UsageLedger
    private var cursors: [String: TranscriptCursor]
    private let prices: PriceTable
    private let calendar: Calendar
    private let ledgerURL: URL
    private let cursorsURL: URL
    private let flushInterval: TimeInterval
    private var dirty = false
    private var lastFlush: Date?
    private var caughtUp = false

    public init(
        appSupport: URL, prices: PriceTable, calendar: Calendar = .current, flushInterval: TimeInterval = 10,
        now: Date = Date(), window: TimeInterval = TranscriptTailer.Config().window
    ) {
        self.prices = prices
        self.calendar = calendar
        self.flushInterval = flushInterval
        ledgerURL = appSupport.appending(path: "usage-ledger.json", directoryHint: .notDirectory)
        cursorsURL = appSupport.appending(path: "cursors.json", directoryHint: .notDirectory)

        let loadedLedger = Self.load(UsageLedger.self, from: ledgerURL)
        let loadedCursors = Self.load([String: TranscriptCursor].self, from: cursorsURL)
        var ledger = loadedLedger ?? UsageLedger()
        var cursors = loadedCursors ?? [:]
        if (loadedLedger == nil) != (loadedCursors == nil) {
            // One file is missing or corrupt: rescan the window from scratch rather than miscount.
            Log.usage.notice("Usage ledger and cursors out of sync; rescanning recent transcripts")
            cursors = [:]
            ledger.resetWindow(since: now.addingTimeInterval(-window), calendar: calendar)
        }
        ledger.prune(now: now, calendar: calendar)
        self.ledger = ledger
        self.cursors = cursors
        self.initialCursors = cursors
    }

    /// Applies one tailer batch: usage first, then the cursors that produced it.
    public func apply(_ batch: TranscriptTailer.Batch, now: Date) {
        for delta in batch.deltas { ledger.apply(delta, prices: prices, calendar: calendar) }
        for (path, cursor) in batch.cursors { cursors[path] = cursor }
        for path in batch.prunedCursors { cursors[path] = nil }
        caughtUp = batch.caughtUp
        if !batch.deltas.isEmpty || !batch.cursors.isEmpty || !batch.prunedCursors.isEmpty { dirty = true }
        flush(now: now)
    }

    public func setStatusLineCost(sessionId: String, usd: Decimal, now: Date) {
        ledger.setStatusLineCost(sessionId: sessionId, usd: usd, at: now)
        dirty = true
    }

    public func summary(now: Date) -> UsageSummary {
        ledger.summary(now: now, calendar: calendar, isComplete: caughtUp)
    }

    /// One local day's usage: the whole day and each session's share (the daily office report).
    public func day(_ date: String) -> (total: UsageTotals, bySession: [String: UsageTotals]) {
        (ledger.total(on: date), ledger.sessionUsage(on: date))
    }

    /// Writes the ledger, then the cursors, when dirty and the interval has passed (or `force`).
    public func flush(now: Date, force: Bool = false) {
        guard dirty else { return }
        if !force, let lastFlush, now.timeIntervalSince(lastFlush) < flushInterval { return }
        ledger.prune(now: now, calendar: calendar)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        do {
            try SecureFile.write(try encoder.encode(ledger), to: ledgerURL)
            try SecureFile.write(try encoder.encode(cursors), to: cursorsURL)
            dirty = false
            lastFlush = now
        } catch {
            Log.usage.error("Failed to save usage: \(String(describing: error), privacy: .public)")
        }
    }

    private static func load<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(type, from: data)
    }
}
