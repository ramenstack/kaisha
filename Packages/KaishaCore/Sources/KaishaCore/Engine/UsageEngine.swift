import Foundation

/// Owns the usage ledger and the transcript cursors that produced it, and saves both in one file
/// (`usage.json`) with one atomic write. A crash loses at most the reading since the last save, and the
/// cursors saved with the ledger make the next launch read exactly that again, so nothing counts twice
/// (FR-15).
public actor UsageEngine {
    public nonisolated let initialCursors: [String: TranscriptCursor]

    private var ledger: UsageLedger
    private var cursors: [String: TranscriptCursor]
    private let prices: PriceTable
    private let calendar: Calendar
    private let storeURL: URL
    /// The two files used before `usage.json` (written one after the other, so a crash between the
    /// writes could count usage twice). Read once to migrate, deleted after the first save.
    private let legacyURLs: [URL]
    private var legacyFilesLeft: Bool
    private let flushInterval: TimeInterval
    private var dirty: Bool
    private var lastFlush: Date?
    private var caughtUp = false

    /// `usage.json`: the ledger and the cursors as one document.
    private struct Store: Codable {
        var schema = 1
        var ledger: UsageLedger
        var cursors: [String: TranscriptCursor]
    }

    public init(
        appSupport: URL, prices: PriceTable, calendar: Calendar = .current, flushInterval: TimeInterval = 10,
        now: Date = Date(), window: TimeInterval = TranscriptTailer.Config().window
    ) {
        self.prices = prices
        self.calendar = calendar
        self.flushInterval = flushInterval
        storeURL = appSupport.appending(path: "usage.json", directoryHint: .notDirectory)
        let legacyLedgerURL = appSupport.appending(path: "usage-ledger.json", directoryHint: .notDirectory)
        let legacyCursorsURL = appSupport.appending(path: "cursors.json", directoryHint: .notDirectory)
        legacyURLs = [legacyLedgerURL, legacyCursorsURL]
        legacyFilesLeft = legacyURLs.contains { FileManager.default.fileExists(atPath: $0.path) }

        var ledger: UsageLedger
        var cursors: [String: TranscriptCursor]
        if let store = Self.load(Store.self, from: storeURL), store.schema == 1 {
            ledger = store.ledger
            cursors = store.cursors
        } else {
            if FileManager.default.fileExists(atPath: storeURL.path) {
                Log.usage.notice("Usage file unreadable; counting recent transcripts again")
            }
            let loadedLedger = Self.load(UsageLedger.self, from: legacyLedgerURL)
            let loadedCursors = Self.load([String: TranscriptCursor].self, from: legacyCursorsURL)
            ledger = loadedLedger ?? UsageLedger()
            cursors = loadedCursors ?? [:]
            if (loadedLedger == nil) != (loadedCursors == nil) {
                // One old file is missing or corrupt: rescan the window from scratch rather than miscount.
                Log.usage.notice("Usage ledger and cursors out of sync; rescanning recent transcripts")
                cursors = [:]
                // With no ledger there is nothing to keep, so nothing to protect from the rescan.
                if loadedLedger != nil {
                    ledger.resetWindow(since: now.addingTimeInterval(-window), calendar: calendar)
                }
            }
        }
        ledger.prune(now: now, calendar: calendar)
        self.ledger = ledger
        self.cursors = cursors
        self.initialCursors = cursors
        // Migrate at the first save, even if nothing new is read.
        dirty = legacyFilesLeft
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

    /// Writes the ledger and cursors in one atomic write when dirty and the interval has passed (or `force`).
    public func flush(now: Date, force: Bool = false) {
        guard dirty else { return }
        if !force, let lastFlush, now.timeIntervalSince(lastFlush) < flushInterval { return }
        ledger.prune(now: now, calendar: calendar)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        do {
            try SecureFile.write(try encoder.encode(Store(ledger: ledger, cursors: cursors)), to: storeURL)
            dirty = false
            lastFlush = now
        } catch {
            Log.usage.error("Failed to save usage: \(String(describing: error), privacy: .public)")
            return
        }
        if legacyFilesLeft {
            for url in legacyURLs { try? FileManager.default.removeItem(at: url) }
            legacyFilesLeft = false
        }
    }

    private static func load<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(type, from: data)
    }
}
