import Foundation

/// Incrementally tails transcripts under each root's `projects/` (FR-3, FR-15):
/// live sessions' main transcripts first (branch, model, in-flight tool), then every transcript
/// modified within the usage window (usage deltas), within a bytes-per-second read budget.
/// Cursors come back in each batch so the usage engine can persist them together with the
/// totals they produced.
public actor TranscriptTailer {
    private struct TrackedFile {
        let url: URL
        let rootId: String
        /// Session id from the path (`<id>.jsonl`, or `<id>/subagents/*.jsonl`).
        let sessionIdHint: String?
        /// A session's own transcript (not a subagent's).
        let isMain: Bool
        var size: UInt64 = 0
        var modifiedAt: Date = .distantPast
        /// Offset through which live info has been folded in; ingestion only updates info after it.
        var infoOffset: UInt64?
        /// Size at which a read made no progress (an unterminated last line); skipped until it grows.
        var stalledAtSize: UInt64?
    }

    private let roots: [ClaudeRoot]
    private let config: Config
    private var cursors: [String: TranscriptCursor]
    private var files: [String: TrackedFile] = [:]
    private var live: [String: LiveSession] = [:]
    private var trackers: [String: TranscriptSessionTracker] = [:]
    private var prunedCursors: [String] = []
    private var lastDiscovery: Date?
    private var lastTick: Date?
    private var wasCaughtUp = false
    private var task: Task<Void, Never>?

    public init(roots: [ClaudeRoot], cursors: [String: TranscriptCursor], config: Config = Config()) {
        self.roots = roots
        self.cursors = cursors
        self.config = config
    }

    /// Starts tailing on a utility-priority task and returns the batch stream. Call once.
    public func batches() -> AsyncStream<Batch> {
        let (stream, continuation) = AsyncStream.makeStream(of: Batch.self, bufferingPolicy: .unbounded)
        let interval = config.tickInterval
        task = Task(priority: .utility) { [weak self] in
            while !Task.isCancelled {
                guard let self else { break }
                if let batch = await self.tick(now: Date()) { continuation.yield(batch) }
                try? await Task.sleep(for: interval)
            }
            continuation.finish()
        }
        continuation.onTermination = { [weak self] _ in Task { await self?.stop() } }
        return stream
    }

    public func stop() {
        task?.cancel()
        task = nil
    }

    /// Sessions currently in the office; their transcripts are read first and report info.
    public func setLiveSessions(_ sessions: [LiveSession]) {
        let next = Dictionary(sessions.map { ($0.sessionId, $0) }, uniquingKeysWith: { first, _ in first })
        for id in live.keys where next[id] == nil { trackers[id] = nil }
        live = next
        for session in sessions { trackMainFile(for: session) }
    }

    // MARK: Tick (internal for tests)

    /// One scheduling round: discovery when due, live tails, then the usage backlog within budget.
    func tick(now: Date) -> Batch? {
        if lastDiscovery.map({ now.timeIntervalSince($0) >= config.discoveryInterval }) ?? true {
            discover(now: now)
            lastDiscovery = now
        }
        for session in live.values where mainPath(for: session.sessionId) == nil { trackMainFile(for: session) }

        var batch = Batch()
        var changedInfo: Set<String> = []
        // Budget by elapsed time, so throttled (utility QoS) sleeps don't slow the average below the cap.
        let elapsed = lastTick.map { min(2, max(0.5, now.timeIntervalSince($0))) } ?? 1
        lastTick = now
        var budget = Int(Double(config.bytesPerSecond) * elapsed)

        // 1. Live info tails (first sight only), so the office knows branch/model/tool right away.
        for (path, file) in files where file.isMain && file.infoOffset == nil {
            guard let id = file.sessionIdHint, live[id] != nil else { continue }
            budget -= readInfoTail(path: path, sessionId: id)
            changedInfo.insert(id)
        }

        // 2. Ingest: live main files first, then the rest newest-first.
        let order = files.keys.sorted { lhs, rhs in
            let left = priority(of: lhs)
            let right = priority(of: rhs)
            return left != right
                ? left > right : (files[lhs]?.modifiedAt ?? .distantPast) > (files[rhs]?.modifiedAt ?? .distantPast)
        }
        for path in order where budget > 0 {
            budget -= ingest(path: path, budget: budget, into: &batch, changedInfo: &changedInfo)
        }

        batch.sessions = changedInfo.sorted().compactMap { trackers[$0]?.info }
        batch.prunedCursors = prunedCursors
        prunedCursors.removeAll()
        batch.backlogBytes = files.reduce(0) { sum, entry in
            guard entry.value.stalledAtSize != entry.value.size else { return sum }
            return sum + entry.value.size - min(entry.value.size, cursors[entry.key]?.offset ?? 0)
        }
        batch.caughtUp = lastDiscovery != nil && batch.backlogBytes == 0
        defer { wasCaughtUp = batch.caughtUp }
        return batch.isEmpty && batch.caughtUp == wasCaughtUp ? nil : batch
    }

    // MARK: Discovery

    private func discover(now: Date) {
        var seen: Set<String> = []
        var existing: Set<String> = []
        for root in roots {
            let projects = root.path.appending(path: "projects", directoryHint: .isDirectory)
            guard
                let enumerator = FileManager.default.enumerator(
                    at: projects,
                    includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey, .fileSizeKey],
                    options: [.skipsHiddenFiles, .skipsPackageDescendants])
            else { continue }
            let base = projects.standardizedFileURL.pathComponents.count
            for case let url as URL in enumerator {
                let depth = url.standardizedFileURL.pathComponents.count - base
                if depth > 4 { enumerator.skipDescendants() }
                guard url.pathExtension == "jsonl",
                    let values = try? url.resourceValues(
                        forKeys: [.contentModificationDateKey, .isRegularFileKey, .fileSizeKey]),
                    values.isRegularFile == true
                else { continue }
                let modified = values.contentModificationDate ?? .distantPast
                let path = url.standardizedFileURL.path
                let age = now.timeIntervalSince(modified)
                // Cursors outlive the window so a transcript appended to later (resume) never double counts.
                if age <= Self.cursorRetention { existing.insert(path) }
                guard age <= config.window else { continue }
                seen.insert(path)
                var file = files[path] ?? Self.makeFile(url: url, rootId: root.id, depth: depth)
                // Size and date up front, so backlog and newest-first ordering are right before the first read.
                file.size = UInt64(max(0, values.fileSize ?? 0))
                file.modifiedAt = modified
                files[path] = file
            }
        }
        // Forget files that disappeared or aged out (live files are re-added on demand).
        for (path, file) in files where !seen.contains(path) {
            if file.isMain, let id = file.sessionIdHint, live[id] != nil { continue }
            files[path] = nil
        }
        let pruned = cursors.keys.filter { !existing.contains($0) && files[$0] == nil }
        for path in pruned { cursors[path] = nil }
        prunedCursors.append(contentsOf: pruned)
    }

    /// Cursors are kept this long after a transcript's last modification.
    static let cursorRetention: TimeInterval = 60 * 24 * 3600

    private static func makeFile(url: URL, rootId: String, depth: Int) -> TrackedFile {
        let stem = url.deletingPathExtension().lastPathComponent
        if depth == 2 {
            return TrackedFile(
                url: url, rootId: rootId, sessionIdHint: Validate.isSessionId(stem) ? stem : nil, isMain: true)
        }
        // <project>/<sessionId>/subagents/<agent>.jsonl
        let owner = url.deletingLastPathComponent().deletingLastPathComponent().lastPathComponent
        return TrackedFile(
            url: url, rootId: rootId, sessionIdHint: Validate.isSessionId(owner) ? owner : nil, isMain: false)
    }

    private func mainPath(for sessionId: String) -> String? {
        files.first { $0.value.isMain && $0.value.sessionIdHint == sessionId }?.key
    }

    private func trackMainFile(for session: LiveSession) {
        guard mainPath(for: session.sessionId) == nil, let root = roots.first(where: { $0.id == session.rootId })
        else { return }
        let projects = root.path.appending(path: "projects", directoryHint: .isDirectory).standardizedFileURL
        var candidate: URL?
        if let hinted = session.transcriptPath.map({ URL(fileURLWithPath: $0).standardizedFileURL }),
            hinted.path.hasPrefix(projects.path + "/"), hinted.lastPathComponent == session.sessionId + ".jsonl"
        {
            candidate = hinted
        } else if let dirs = try? FileManager.default.contentsOfDirectory(
            at: projects, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        {
            candidate = dirs.lazy.map { $0.appending(path: session.sessionId + ".jsonl") }
                .first { FileManager.default.fileExists(atPath: $0.path) }
        }
        guard let url = candidate?.standardizedFileURL else { return }
        let path = url.path
        files[path] = TrackedFile(url: url, rootId: root.id, sessionIdHint: session.sessionId, isMain: true)
    }

    private func priority(of path: String) -> Int {
        guard let file = files[path] else { return 0 }
        if file.isMain, let id = file.sessionIdHint, live[id] != nil { return 2 }
        return 1
    }

    // MARK: Reading

    /// Reads the tail of a live transcript for branch/model/in-flight tool. Returns bytes read.
    private func readInfoTail(path: String, sessionId: String) -> Int {
        guard var file = files[path], let stat = TranscriptReader.info(file.url) else { return 0 }
        file.size = stat.size
        file.modifiedAt = stat.modifiedAt
        let start = stat.size > UInt64(config.infoTailBytes) ? stat.size - UInt64(config.infoTailBytes) : 0
        var tracker = TranscriptSessionTracker(rootId: file.rootId, sessionId: sessionId)
        var used = 0
        if let chunk = try? TranscriptReader.read(
            file.url, from: start, maxBytes: config.infoTailBytes, maxLineBytes: config.maxLineBytes)
        {
            used = chunk.bytesRead
            // When starting mid-file the first line is partial; skip it.
            for line in chunk.lines.dropFirst(start > 0 ? 1 : 0) {
                if let record = TranscriptRecord.parse(line) { tracker.apply(record) }
            }
            file.infoOffset = chunk.newOffset
        } else {
            file.infoOffset = stat.size
        }
        trackers[sessionId] = tracker
        files[path] = file
        return used
    }

    /// Reads new lines of one file into the batch. Returns bytes read.
    private func ingest(path: String, budget: Int, into batch: inout Batch, changedInfo: inout Set<String>) -> Int {
        guard var file = files[path], let stat = TranscriptReader.info(file.url) else { return 0 }
        file.size = stat.size
        file.modifiedAt = stat.modifiedAt
        defer { files[path] = file }

        var cursor = TranscriptReader.resume(cursors[path], for: stat)
        if cursor.offset == 0, cursors[path]?.offset ?? 0 > 0 { file.infoOffset = file.infoOffset.map { _ in 0 } }
        guard cursor.offset < stat.size, file.stalledAtSize != stat.size else {
            if cursors[path] != cursor { cursors[path] = cursor; batch.cursors[path] = cursor }
            return 0
        }

        // Stop chunks at the info boundary so lines after it always update live info.
        var limit = budget
        if let infoOffset = file.infoOffset, cursor.offset < infoOffset {
            limit = min(limit, Int(clamping: infoOffset - cursor.offset))
        }
        guard limit > 0,
            let chunk = try? TranscriptReader.read(
                file.url, from: cursor.offset, maxBytes: limit, maxLineBytes: config.maxLineBytes)
        else { return 0 }

        guard chunk.newOffset > cursor.offset || chunk.skippedLines > 0 else {
            file.stalledAtSize = stat.size
            return max(chunk.bytesRead, 1)
        }
        file.stalledAtSize = nil
        let updatesInfo = file.isMain && (file.infoOffset.map { cursor.offset >= $0 } ?? false)
        for line in chunk.lines {
            guard let record = TranscriptRecord.parse(line) else { continue }
            let sessionId = record.sessionId ?? file.sessionIdHint
            if let sessionId, let usage = record.usage, let key = record.messageKey, !usage.isZero, cursor.remember(key)
            {
                batch.deltas.append(
                    UsageDelta(
                        rootId: file.rootId, sessionId: sessionId, messageKey: key, model: record.model ?? "unknown",
                        at: Self.responseDate(record.at, modifiedAt: stat.modifiedAt),
                        isSidechain: record.isSidechain || !file.isMain, isFast: record.isFast, tokens: usage))
            }
            if updatesInfo, let id = file.sessionIdHint, trackers[id] != nil {
                trackers[id]?.apply(record)
                changedInfo.insert(id)
            }
        }
        cursor.offset = chunk.newOffset
        cursors[path] = cursor
        batch.cursors[path] = cursor
        if updatesInfo { file.infoOffset = chunk.newOffset }
        return max(chunk.bytesRead, 1)
    }

    /// The date a response counts on: its own timestamp, but never later than the file's last change,
    /// since no line is written after that (a timestamp from a clock set ahead would land on a future
    /// day). Without a timestamp, the file's date. Only usage uses this; live info keeps the raw dates.
    static func responseDate(_ recorded: Date?, modifiedAt: Date) -> Date {
        guard let recorded else { return modifiedAt }
        // An unreadable modification date (`.distantPast`) can't bound anything.
        return modifiedAt == .distantPast ? recorded : min(recorded, modifiedAt)
    }
}
