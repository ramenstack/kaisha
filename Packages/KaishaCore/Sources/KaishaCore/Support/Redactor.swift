import Foundation

/// How much of a tool's target the office shows (FR-11, FR-28 "tool-target privacy").
public enum ToolTargetPrivacy: String, Codable, CaseIterable, Sendable {
    /// No targets at all.
    case off
    /// File basename, program name, URL host — the default.
    case redacted
    /// The full path (home-abbreviated), command or URL, clamped.
    case full
}

/// Turns raw tool hints into a display target. The result is shown on screen only — never
/// logged, persisted or put in the widget snapshot (PRD §13.5).
public enum Redactor {
    public static func target(
        tool: String?, hints: ToolInputHints, privacy: ToolTargetPrivacy, homeDirectory: String? = nil
    ) -> String? {
        guard privacy != .off else { return nil }
        if let tool, tool.hasPrefix("mcp__") {
            // mcp__<server>__<tool>: the server name says enough.
            let parts = tool.split(separator: "_", omittingEmptySubsequences: true)
            return parts.count >= 2 ? clean(String(parts[1]), max: 32) : nil
        }
        if let path = hints.filePath {
            return privacy == .full ? clean(abbreviate(path, home: homeDirectory), max: 120) : basename(path)
        }
        if let command = hints.command {
            return privacy == .full ? clean(command, max: 120) : program(command)
        }
        if let url = hints.url {
            return privacy == .full ? clean(url, max: 120) : host(url)
        }
        if let subagent = hints.subagentType { return clean(subagent, max: 32) }
        if let pattern = hints.pattern, privacy == .full { return clean(pattern, max: 60) }
        return nil
    }

    /// Last path component, e.g. `/Users/x/client/.env` → `.env`.
    static func basename(_ path: String) -> String? {
        let last = path.split(separator: "/", omittingEmptySubsequences: true).last.map(String.init)
        return last.flatMap { clean($0, max: 48) }
    }

    /// The program a shell command runs: skips `VAR=value` assignments and wrappers like `sudo`,
    /// `env`, `time`, `nohup`, `exec`; strips any directory. `API_KEY=x npm publish` → `npm`.
    static func program(_ command: String) -> String? {
        let wrappers: Set<String> = ["sudo", "env", "time", "nohup", "exec", "command", "nice", "caffeinate"]
        let firstSegment = command.split(whereSeparator: { ";&|\n".contains($0) }).first.map(String.init) ?? command
        for token in firstSegment.split(whereSeparator: \.isWhitespace) {
            let word = token.trimmingCharacters(in: CharacterSet(charactersIn: "\"'()"))
            if word.isEmpty || word.contains("=") || word.hasPrefix("-") || wrappers.contains(word) { continue }
            return basename(word)
        }
        return nil
    }

    /// Host only — never credentials, path or query. Unparseable URLs show nothing.
    static func host(_ url: String) -> String? {
        guard let host = URLComponents(string: url)?.host, !host.isEmpty else { return nil }
        return clean(host, max: 64)
    }

    static func abbreviate(_ path: String, home: String?) -> String {
        guard let home, !home.isEmpty else { return path }
        if path == home { return "~" }
        return path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }

    /// Single line, printable, bounded.
    static func clean(_ value: String, max: Int) -> String? {
        let printable = value.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }
        let text = String(String.UnicodeScalarView(printable)).trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        return text.count <= max ? text : String(text.prefix(max - 1)) + "…"
    }
}
