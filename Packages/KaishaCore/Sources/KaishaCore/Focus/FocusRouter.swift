import Foundation

/// How to bring a session to the front (FR-23). Decided in Core (tested); performed by the app.
public enum FocusRoute: Sendable, Equatable {
    /// Desktop app: open `claude://code/continue?session=<hostSessionId>`; activate Claude.app on failure.
    case desktop(URL)
    /// Running inside tmux: select the pane, then raise the terminal hosting the tmux client.
    case tmux(socket: String, panePID: Int32, sessionPID: Int32)
    /// Terminal.app or iTerm2: select the tab with this TTY via Apple Events.
    case terminalTab(bundleId: String, tty: String)
    /// Any other host app: activate it.
    case app(pid: Int32)
    /// Nothing to focus (e.g. a background job); show a toast and copy the session id.
    case unavailable
}

public enum FocusRouter {
    public static let claudeDesktopBundleId = "com.anthropic.claudefordesktop"
    public static let terminalBundleIds: Set<String> = ["com.apple.Terminal", "com.googlecode.iterm2"]

    /// - Parameter bundleId: the bundle identifier of a GUI app with that pid, if it is one.
    public static func route(
        for session: SessionState, tree: any ProcessTree, bundleId: (Int32) -> String?
    ) -> FocusRoute {
        if session.entrypoint == .claudeDesktop {
            return session.hostSessionId.flatMap(deepLink(hostSessionId:)).map(FocusRoute.desktop) ?? .unavailable
        }
        guard let pid = session.pid else { return .unavailable }
        let chain = tree.ancestors(of: pid)
        if let tmux = session.tmux, let socket = tmuxSocket(tmux) {
            return .tmux(socket: socket, panePID: chain.dropFirst().first ?? pid, sessionPID: pid)
        }
        for ancestor in chain.dropFirst() {
            guard let bundle = bundleId(ancestor) else { continue }
            if terminalBundleIds.contains(bundle), let tty = tree.tty(of: pid) {
                return .terminalTab(bundleId: bundle, tty: tty)
            }
            return .app(pid: ancestor)
        }
        return .unavailable
    }

    /// `claude://code/continue?session=local_<id>` (confirmed by Spike S1), only for valid ids.
    public static func deepLink(hostSessionId: String) -> URL? {
        guard Validate.isHostSessionId(hostSessionId) else { return nil }
        var components = URLComponents()
        components.scheme = "claude"
        components.host = "code"
        components.path = "/continue"
        components.queryItems = [URLQueryItem(name: "session", value: hostSessionId)]
        return components.url
    }

    /// The registry's `tmux` value is `$TMUX`: `<socket path>,<server pid>,<session index>`.
    public static func tmuxSocket(_ value: String) -> String? {
        guard let socket = value.split(separator: ",").first.map(String.init), socket.hasPrefix("/"),
            !socket.contains(".."), socket.count < 256
        else { return nil }
        return socket
    }
}
