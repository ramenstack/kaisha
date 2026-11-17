import Foundation

/// Reduces hook and status line stdin to allow-listed fields before anything crosses the socket
/// (PRD §13.1 Flow A "I"): tool inputs shrink to the keys a display target needs, tool responses,
/// prompts and messages are dropped, and every string is clamped to 2 KB. The result always fits
/// in one frame.
public enum PayloadMinimizer {
    /// Larger payloads (e.g. a huge `Write`) are dropped rather than parsed.
    public static let maxInputBytes = 8 << 20

    public static func hook(_ input: Data) -> Data? {
        minimize(input, allowed: HookEvent.allowedKeys) { key, value in
            switch key {
            case "tool_input":
                guard let object = value.object else { return nil }
                return .object(object.filter { ToolInputHints.allowedKeys.contains($0.key) })
            case "error":
                // StopFailure sends a code (`rate_limit`); PostToolUseFailure sends tool output — drop that.
                guard let code = value.string, code.count <= 64, code.allSatisfy({ $0.isLowercase || $0 == "_" })
                else { return nil }
                return value
            default:
                return value
            }
        }
    }

    public static func statusLine(_ input: Data) -> Data? {
        minimize(input, allowed: StatusLineSnapshot.allowedKeys) { key, value in
            // Only the workspace fields a status line needs; never added directories etc.
            guard key == "workspace", let object = value.object else { return value }
            return .object(object.filter { ["current_dir", "project_dir", "repo"].contains($0.key) })
        }
    }

    private static func minimize(
        _ input: Data, allowed: Set<String>, transform: (String, JSONValue) -> JSONValue?
    ) -> Data? {
        guard input.count <= maxInputBytes, let root = try? JSONValue(data: input), let object = root.object else {
            return nil
        }
        var kept: [String: Any] = [:]
        for (key, value) in object where allowed.contains(key) {
            if let value = transform(key, value) { kept[key] = value.foundationObject() }
        }
        guard let data = try? JSONSerialization.data(withJSONObject: kept, options: [.sortedKeys]),
            data.count + 256 <= Frame.maxBodyBytes
        else { return nil }
        return data
    }
}
