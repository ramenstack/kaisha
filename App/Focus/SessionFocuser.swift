import AppKit
import KaishaCore

/// Brings a session to the front (FR-23): desktop deep link, tmux pane, Terminal/iTerm2 tab by
/// TTY, or the owning app. On failure the session id goes to the clipboard and a toast explains.
@MainActor
final class SessionFocuser {
    enum Outcome: Equatable {
        case focused
        /// Partly worked (e.g. the app came forward but not the exact tab).
        case approximate(String)
        case failed(String)
    }

    private let runner = ProcessRunner()
    private let tree = DarwinProcessTree()
    private let environment = ProcessInfo.processInfo.environment

    /// The route's case name only: safe to log publicly (no socket paths, URLs or TTYs).
    static func kind(of route: FocusRoute) -> String {
        switch route {
        case .desktop: "desktop"
        case .tmux: "tmux"
        case .terminalTab: "terminalTab"
        case .app: "app"
        case .unavailable: "unavailable"
        }
    }

    func focus(_ session: SessionState) async -> Outcome {
        let route = FocusRouter.route(for: session, tree: tree) { pid in
            NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
        }
        Log.focus.info("Focus route: \(Self.kind(of: route), privacy: .public)")
        switch route {
        case .desktop(let url):
            if NSWorkspace.shared.open(url) { return .focused }
            return activateClaudeApp() ? .approximate("Opened the Claude app") : failed(session)
        case .tmux(let socket, let panePID, let sessionPID):
            return await focusTmux(socket: socket, panePID: panePID, sessionPID: sessionPID)
                ? .focused : failed(session)
        case .terminalTab(let bundleId, let tty):
            if TerminalFocuser.focus(tty: tty, bundleId: bundleId) { return .focused }
            if let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).first, app.activate()
            {
                return .approximate("Couldn't find the exact tab; brought the terminal forward")
            }
            return failed(session)
        case .app(let pid):
            return NSRunningApplication(processIdentifier: pid)?.activate() == true ? .focused : failed(session)
        case .unavailable:
            return failed(session)
        }
    }

    private func failed(_ session: SessionState) -> Outcome {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(session.id, forType: .string)
        return .failed("Couldn't bring “\(session.name)” forward — session id copied")
    }

    private func activateClaudeApp() -> Bool {
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: FocusRouter.claudeDesktopBundleId)
            .first
        {
            return app.activate()
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: FocusRouter.claudeDesktopBundleId)
        else { return false }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        return true
    }

    // MARK: tmux (argv only)

    private func focusTmux(socket: String, panePID: Int32, sessionPID: Int32) async -> Bool {
        guard
            let tmux = ClaudeCLILocator().locate(
                executable: "tmux", environment: environment, home: FileManager.default.homeDirectoryForCurrentUser)
        else { return false }
        guard let panes = await run(tmux, ["-S", socket, "list-panes", "-a", "-F", "#{pane_pid} #{pane_id}"]) else {
            return false
        }
        let ancestors = Set(tree.ancestors(of: sessionPID))
        let pane = panes.split(separator: "\n").compactMap { line -> String? in
            let parts = line.split(separator: " ")
            guard parts.count == 2, let pid = Int32(parts[0]), ancestors.contains(pid) || pid == panePID,
                parts[1].hasPrefix("%"), parts[1].dropFirst().allSatisfy(\.isNumber)
            else { return nil }
            return String(parts[1])
        }.first
        guard let pane else { return false }
        _ = await run(tmux, ["-S", socket, "select-window", "-t", pane])
        _ = await run(tmux, ["-S", socket, "select-pane", "-t", pane])
        _ = await run(tmux, ["-S", socket, "switch-client", "-t", pane])
        await raiseTmuxClient(tmux: tmux, socket: socket)
        return true
    }

    /// Brings forward the terminal showing the tmux client (by its TTY when it's Terminal/iTerm2).
    private func raiseTmuxClient(tmux: URL, socket: String) async {
        guard let clients = await run(tmux, ["-S", socket, "list-clients", "-F", "#{client_pid} #{client_tty}"]),
            let first = clients.split(separator: "\n").first?.split(separator: " "), first.count == 2,
            let clientPID = Int32(first[0])
        else { return }
        let tty = String(first[1])
        for ancestor in tree.ancestors(of: clientPID).dropFirst() {
            guard let app = NSRunningApplication(processIdentifier: ancestor), let bundle = app.bundleIdentifier else {
                continue
            }
            if FocusRouter.terminalBundleIds.contains(bundle), TerminalFocuser.focus(tty: tty, bundleId: bundle) {
                return
            }
            app.activate()
            return
        }
    }

    private func run(_ executable: URL, _ arguments: [String]) async -> String? {
        guard
            let result = try? await runner.run(
                executable: executable, arguments: arguments, environment: environment, currentDirectory: nil,
                timeout: .seconds(3)),
            result.exitCode == 0
        else { return nil }
        return String(bytes: result.stdout, encoding: .utf8)
    }
}
