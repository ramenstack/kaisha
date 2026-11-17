import Foundation

/// One line of a unified-style diff for the Enhanced Mode preview (FR-6).
public struct DiffLine: Sendable, Equatable, Hashable {
    public enum Kind: Sendable, Equatable, Hashable { case same, added, removed }
    public var kind: Kind
    public var text: String
}

/// Minimal LCS line diff — `settings.json` files are small, so clarity beats cleverness.
public enum LineDiff {
    public static let maxLines = 4000

    public static func diff(_ before: String, _ after: String) -> [DiffLine] {
        let old = lines(before)
        let new = lines(after)
        guard old.count <= maxLines, new.count <= maxLines else {
            return old.map { DiffLine(kind: .removed, text: $0) } + new.map { DiffLine(kind: .added, text: $0) }
        }
        // lengths[i][j] = LCS length of old[i...] and new[j...]
        var lengths = Array(repeating: Array(repeating: 0, count: new.count + 1), count: old.count + 1)
        for i in stride(from: old.count - 1, through: 0, by: -1) {
            for j in stride(from: new.count - 1, through: 0, by: -1) {
                lengths[i][j] = old[i] == new[j] ? lengths[i + 1][j + 1] + 1 : max(lengths[i + 1][j], lengths[i][j + 1])
            }
        }
        var result: [DiffLine] = []
        var i = 0
        var j = 0
        while i < old.count || j < new.count {
            if i < old.count, j < new.count, old[i] == new[j] {
                result.append(DiffLine(kind: .same, text: old[i]))
                i += 1
                j += 1
            } else if j < new.count, i == old.count || lengths[i][j + 1] >= lengths[i + 1][j] {
                result.append(DiffLine(kind: .added, text: new[j]))
                j += 1
            } else {
                result.append(DiffLine(kind: .removed, text: old[i]))
                i += 1
            }
        }
        return result
    }

    private static func lines(_ text: String) -> [String] {
        var lines = text.components(separatedBy: "\n")
        if lines.last == "" { lines.removeLast() }
        return lines
    }
}
