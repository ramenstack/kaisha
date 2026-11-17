import Foundation

extension TranscriptTailer {
    public struct Config: Sendable, Equatable {
        /// Transcripts modified within this window are scanned for usage.
        public var window: TimeInterval = 8 * 24 * 3600
        /// First-scan read cap (PRD: 2 MB/s).
        public var bytesPerSecond = 2_000_000
        public var tickInterval: Duration = .seconds(1)
        public var discoveryInterval: TimeInterval = 60
        /// How much of a live transcript's tail is read for branch/model/tool on first sight.
        public var infoTailBytes = 256 * 1024
        public var maxLineBytes = 8 << 20

        public init() {}
    }

    public struct LiveSession: Sendable, Hashable {
        public var rootId: String
        public var sessionId: String
        /// From hooks (`transcript_path`), when known.
        public var transcriptPath: String?

        public init(rootId: String, sessionId: String, transcriptPath: String? = nil) {
            self.rootId = rootId
            self.sessionId = sessionId
            self.transcriptPath = transcriptPath
        }
    }

    public struct Batch: Sendable, Equatable {
        public var deltas: [UsageDelta] = []
        /// Latest info for live sessions whose info changed.
        public var sessions: [TranscriptSessionInfo] = []
        /// Cursors advanced in this batch (path → cursor).
        public var cursors: [String: TranscriptCursor] = [:]
        /// Unread bytes across all tracked transcripts.
        public var backlogBytes: UInt64 = 0
        /// Cursors dropped because their transcript is gone or long untouched.
        public var prunedCursors: [String] = []
        /// True once the first discovery ran and the backlog reached zero.
        public var caughtUp = false

        var isEmpty: Bool { deltas.isEmpty && sessions.isEmpty && cursors.isEmpty && prunedCursors.isEmpty }
    }
}
