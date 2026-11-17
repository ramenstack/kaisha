import Foundation

/// Performance probe for `scripts/perf-audit.sh` (PRD §7). Off unless the app is launched with
/// `KAISHA_PERF_TRACE=/path/trace.tsv`; then it appends `<epoch ms>\t<kind>\t<session id>\t<code>`
/// lines: `first-frame` when the office first renders, `snapshot` when a session's activity
/// changes in the store, `sprite` when the office scene applies it. Session ids and activity
/// codes only — never names, paths or targets.
@MainActor
enum PerfTrace {
    private static let handle: FileHandle? = {
        guard let path = ProcessInfo.processInfo.environment["KAISHA_PERF_TRACE"], !path.isEmpty else {
            return nil
        }
        guard
            FileManager.default.createFile(
                atPath: path, contents: nil, attributes: [.posixPermissions: 0o600])
        else { return nil }
        return FileHandle(forWritingAtPath: path)
    }()

    static var isEnabled: Bool { handle != nil }

    private static var lastCodes: [String: [String: String]] = [:]
    private static var firstFrameLogged = false

    static func firstFrame() {
        guard isEnabled, !firstFrameLogged else { return }
        firstFrameLogged = true
        write("first-frame", "-", "-")
    }

    /// Logs a session's activity code for `kind` when it differs from the last one logged.
    static func activity(_ kind: String, session: String, code: String) {
        guard isEnabled, lastCodes[kind]?[session] != code else { return }
        lastCodes[kind, default: [:]][session] = code
        write(kind, session, code)
    }

    private static func write(_ kind: String, _ session: String, _ code: String) {
        let millis = Int64((Date().timeIntervalSince1970 * 1_000).rounded())
        handle?.write(Data("\(millis)\t\(kind)\t\(session)\t\(code)\n".utf8))
    }
}
