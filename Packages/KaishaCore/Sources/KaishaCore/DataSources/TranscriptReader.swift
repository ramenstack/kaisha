import Foundation

/// Where the tailer left off in one transcript file (PRD §11 `TranscriptCursor`).
public struct TranscriptCursor: Codable, Sendable, Equatable {
    public var inode: UInt64
    public var offset: UInt64
    /// Hashes of recently counted usage keys (≤ `maxKeys`), so a re-read never double counts.
    public var recentMessageKeys: [String]

    /// Repeated records of one response are adjacent, so a short window suffices; it also keeps
    /// `cursors.json` small enough to rewrite every few seconds.
    public static let maxKeys = 128

    public init(inode: UInt64, offset: UInt64 = 0, recentMessageKeys: [String] = []) {
        self.inode = inode
        self.offset = offset
        self.recentMessageKeys = recentMessageKeys
    }

    /// Records a usage key; returns false if it was already counted.
    public mutating func remember(_ key: String) -> Bool {
        let digest = Self.digest(key)
        if recentMessageKeys.contains(digest) { return false }
        recentMessageKeys.append(digest)
        if recentMessageKeys.count > Self.maxKeys {
            recentMessageKeys.removeFirst(recentMessageKeys.count - Self.maxKeys)
        }
        return true
    }

    /// Stable 64-bit FNV-1a, hex — compact and identical across launches (unlike `Hasher`).
    static func digest(_ key: String) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in key.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x0000_0100_0000_01b3
        }
        return String(hash, radix: 16)
    }
}

/// Stat + incremental line reads for one append-only JSONL file.
public enum TranscriptReader {
    public struct FileInfo: Sendable, Equatable {
        public var inode: UInt64
        public var size: UInt64
        public var modifiedAt: Date
    }

    public struct Chunk: Sendable, Equatable {
        /// Complete lines (without the newline). A trailing partial line is left for the next read.
        public var lines: [Data]
        public var newOffset: UInt64
        public var bytesRead: Int
        /// Lines longer than the line cap that were skipped without parsing.
        public var skippedLines: Int
    }

    public static func info(_ url: URL) -> FileInfo? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
            attributes[.type] as? FileAttributeType == .typeRegular,
            let inode = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value,
            let size = (attributes[.size] as? NSNumber)?.uint64Value
        else { return nil }
        return FileInfo(inode: inode, size: size, modifiedAt: attributes[.modificationDate] as? Date ?? .distantPast)
    }

    /// Returns the cursor to resume from: a rotated (new inode) or truncated file restarts at 0,
    /// keeping the dedup keys.
    public static func resume(_ cursor: TranscriptCursor?, for file: FileInfo) -> TranscriptCursor {
        guard var cursor else { return TranscriptCursor(inode: file.inode) }
        if cursor.inode != file.inode || cursor.offset > file.size {
            cursor.inode = file.inode
            cursor.offset = 0
        }
        return cursor
    }

    /// Reads up to `maxBytes` of complete lines starting at `offset`.
    /// A line longer than `maxBytes` is read whole if it fits in `maxLineBytes`; longer lines are skipped.
    public static func read(_ url: URL, from offset: UInt64, maxBytes: Int, maxLineBytes: Int = 8 << 20) throws -> Chunk
    {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        try handle.seek(toOffset: offset)

        var buffer = try handle.read(upToCount: max(1, maxBytes)) ?? Data()
        var bytesRead = buffer.count
        guard !buffer.isEmpty else { return Chunk(lines: [], newOffset: offset, bytesRead: 0, skippedLines: 0) }

        // One long line: keep reading until it ends, or skip it once it passes the cap.
        while buffer.lastIndex(of: newline) == nil {
            guard let more = try handle.read(upToCount: 1 << 20), !more.isEmpty else {
                // The line is still being written.
                return Chunk(lines: [], newOffset: offset, bytesRead: bytesRead, skippedLines: 0)
            }
            bytesRead += more.count
            if let end = more.firstIndex(of: newline) {
                let length = buffer.count + more.distance(from: more.startIndex, to: end)
                if length > maxLineBytes {
                    return Chunk(
                        lines: [], newOffset: offset + UInt64(length) + 1, bytesRead: bytesRead, skippedLines: 1)
                }
                buffer.append(more[more.startIndex...end])
            } else if buffer.count + more.count > maxLineBytes {
                return try skipLine(
                    handle, startingAt: offset, alreadyRead: buffer.count + more.count, bytesRead: bytesRead)
            } else {
                buffer.append(more)
            }
        }

        guard let last = buffer.lastIndex(of: newline) else {
            return Chunk(lines: [], newOffset: offset, bytesRead: bytesRead, skippedLines: 0)
        }
        let complete = buffer[buffer.startIndex...last]
        let lines = complete.split(separator: newline, omittingEmptySubsequences: true).map { Data($0) }
        return Chunk(lines: lines, newOffset: offset + UInt64(complete.count), bytesRead: bytesRead, skippedLines: 0)
    }

    private static let newline = UInt8(ascii: "\n")

    /// Skips the rest of an oversized line whose first `alreadyRead` bytes were consumed.
    private static func skipLine(
        _ handle: FileHandle, startingAt offset: UInt64, alreadyRead: Int, bytesRead: Int
    ) throws -> Chunk {
        var consumed = UInt64(alreadyRead)
        var total = bytesRead
        while true {
            guard let next = try handle.read(upToCount: 1 << 20), !next.isEmpty else {
                // The oversized line is still being written; come back later.
                return Chunk(lines: [], newOffset: offset, bytesRead: total, skippedLines: 0)
            }
            total += next.count
            if let end = next.firstIndex(of: newline) {
                consumed += UInt64(next.distance(from: next.startIndex, to: end) + 1)
                return Chunk(lines: [], newOffset: offset + consumed, bytesRead: total, skippedLines: 1)
            }
            consumed += UInt64(next.count)
        }
    }
}
