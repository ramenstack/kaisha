import Foundation

/// Input validation helpers for untrusted identifiers (PRD §12.1, §13.2 V5).
public enum Validate {
    /// Session ids: ASCII letters, digits and `-`, 8–64 characters.
    public static func isSessionId(_ value: String) -> Bool {
        (8...64).contains(value.count)
            && value.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
    }

    /// Desktop session ids: `^local_[A-Za-z0-9-]{1,64}$` (the only ids the deep link accepts).
    public static func isHostSessionId(_ value: String) -> Bool {
        let prefix = "local_"
        guard value.hasPrefix(prefix) else { return false }
        let rest = value.dropFirst(prefix.count)
        return (1...64).contains(rest.count)
            && rest.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
    }

    /// TTY device paths as reported by `ps`: `/dev/ttys<digits>`.
    public static func isTTYPath(_ value: String) -> Bool {
        let prefix = "/dev/ttys"
        guard value.hasPrefix(prefix) else { return false }
        let digits = value.dropFirst(prefix.count)
        return !digits.isEmpty && digits.count <= 4 && digits.allSatisfy(\.isNumber)
    }

    /// Truncates untrusted strings so a hostile payload can't balloon memory or UI.
    public static func clamp(_ value: String, maxLength: Int = 2048) -> String {
        value.count <= maxLength ? value : String(value.prefix(maxLength))
    }
}
