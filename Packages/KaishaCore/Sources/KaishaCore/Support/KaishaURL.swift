import Foundation

/// `kaisha://` commands from the widget and elsewhere (PRD §12.3). Anything unexpected is ignored.
public enum KaishaURL: Sendable, Equatable {
    case focus(sessionId: String)
    case open
    case settings(tab: String?)

    public static func parse(_ url: URL) -> KaishaURL? {
        guard url.scheme?.lowercased() == "kaisha",
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        else { return nil }
        switch components.host?.lowercased() {
        case "focus":
            guard let id = components.queryItems?.first(where: { $0.name == "session" })?.value,
                Validate.isSessionId(id)
            else { return nil }
            return .focus(sessionId: id)
        case "open":
            return .open
        case "settings":
            let tab = components.path.split(separator: "/").first.map(String.init)
            return .settings(tab: tab.flatMap { ["enhanced", "general"].contains($0) ? $0 : nil })
        default:
            return nil
        }
    }

    public static func focus(_ sessionId: String) -> URL? {
        guard Validate.isSessionId(sessionId) else { return nil }
        var components = URLComponents()
        components.scheme = "kaisha"
        components.host = "focus"
        components.queryItems = [URLQueryItem(name: "session", value: sessionId)]
        return components.url
    }
}
