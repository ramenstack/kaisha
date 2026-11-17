import Foundation

/// Pure edits of the agent CLI's `settings.json` for Enhanced Mode (FR-6 – FR-8, PRD §12.4).
/// Kaisha owns exactly the hook entries whose command lives under `~/.kaisha/bin/` and, while
/// installed, the `statusLine.command`. Everything else is preserved byte-for-byte in order.
public enum SettingsMerger {
    public static let ownedPathMarker = "/.kaisha/bin/"
    public static let bridgeCommand = "~/.kaisha/bin/kaisha-bridge hook"
    public static let wrapperCommand = "~/.kaisha/bin/kaisha-statusline.sh"

    /// FR-9's event list, in install order.
    public static let events = [
        "SessionStart", "SessionEnd", "UserPromptSubmit", "PreToolUse", "PostToolUse", "PostToolUseFailure",
        "PermissionRequest", "Notification", "Stop", "StopFailure", "SubagentStart", "SubagentStop", "PreCompact",
        "PostCompact",
    ]
    static let toolEvents: Set<String> = ["PreToolUse", "PostToolUse", "PostToolUseFailure", "PermissionRequest"]

    public enum MergeError: Error, Equatable {
        /// Not strict JSON (comments, trailing commas, garbage) — refuse rather than guess.
        case invalidJSON
        case notAnObject
        case unexpectedShape(String)
        /// A status line that isn't `{"type": "command", "command": …}`.
        case unsupportedStatusLine
    }

    public struct Inspection: Sendable, Equatable {
        public var installedEvents: [String]
        public var statusLineWrapped: Bool
        /// `disableAllHooks: true` — Kaisha's hooks would never run.
        public var hooksDisabled: Bool

        public var isFullyInstalled: Bool { installedEvents == SettingsMerger.events && statusLineWrapped }
        public var isInstalled: Bool { !installedEvents.isEmpty || statusLineWrapped }
    }

    public struct InstallResult: Sendable, Equatable {
        public var settings: Data
        /// The user's own `statusLine` object, to restore on uninstall (nil if there was none).
        public var originalStatusLine: OrderedJSON?
        /// Its command, for the wrapper to run.
        public var originalStatusLineCommand: String?
    }

    // MARK: Inspect

    public static func inspect(_ data: Data?) throws -> Inspection {
        let root = try parse(data)
        let hooks = root["hooks"]
        let installed = events.filter { event in
            hooks?[event]?.arrayValue?.contains { group in group["hooks"]?.arrayValue?.contains(where: isOwned) ?? false
            }
                ?? false
        }
        return Inspection(
            installedEvents: installed, statusLineWrapped: isOwnedCommand(root["statusLine"]?["command"]?.stringValue),
            hooksDisabled: root["disableAllHooks"] == .bool(true))
    }

    // MARK: Install

    /// Adds Kaisha's async command hook for every event and wraps the status line. Idempotent.
    /// `previousOriginal` is the original status line recorded by an earlier install, used when
    /// the status line is already wrapped.
    public static func install(_ data: Data?, previousOriginal: OrderedJSON? = nil) throws -> InstallResult {
        var root = try removeOwnedHooks(from: try parse(data), dropEmpty: false)
        var hooks = root["hooks"] ?? .object([])
        guard hooks.isObject else { throw MergeError.unexpectedShape("hooks") }
        for event in events {
            var groups = hooks[event]?.arrayValue ?? []
            if hooks[event] != nil, hooks[event]?.arrayValue == nil {
                throw MergeError.unexpectedShape("hooks.\(event)")
            }
            groups.append(ownedGroup(for: event))
            hooks.set(event, .array(groups))
        }
        root.set("hooks", hooks)

        var original: OrderedJSON?
        if let statusLine = root["statusLine"] {
            guard statusLine["type"]?.stringValue == "command", let command = statusLine["command"]?.stringValue else {
                throw MergeError.unsupportedStatusLine
            }
            if isOwnedCommand(command) {
                original = previousOriginal
            } else {
                original = statusLine
                var wrapped = statusLine
                wrapped.set("command", .string(wrapperCommand))
                root.set("statusLine", wrapped)
            }
        } else {
            root.set("statusLine", .object([("type", .string("command")), ("command", .string(wrapperCommand))]))
        }
        return InstallResult(
            settings: root.rendered(), originalStatusLine: original,
            originalStatusLineCommand: original?["command"]?.stringValue)
    }

    // MARK: Uninstall

    /// Removes exactly Kaisha's entries and restores the original status line. Idempotent.
    public static func uninstall(_ data: Data?, originalStatusLine: OrderedJSON?) throws -> Data {
        var root = try removeOwnedHooks(from: try parse(data))
        if isOwnedCommand(root["statusLine"]?["command"]?.stringValue) {
            if let originalStatusLine { root.set("statusLine", originalStatusLine) } else { root.remove("statusLine") }
        }
        return root.rendered()
    }

    // MARK: Helpers

    static func parse(_ data: Data?) throws -> OrderedJSON {
        guard let data, !data.allSatisfy({ [0x20, 0x09, 0x0A, 0x0D].contains($0) }) else { return .object([]) }
        guard let root = try? OrderedJSON.parse(data) else { throw MergeError.invalidJSON }
        guard root.isObject else { throw MergeError.notAnObject }
        return root
    }

    static func ownedGroup(for event: String) -> OrderedJSON {
        let hook = OrderedJSON.object([
            ("type", .string("command")), ("command", .string(bridgeCommand)), ("async", .bool(true)),
        ])
        var pairs: [(key: String, value: OrderedJSON)] = []
        if toolEvents.contains(event) { pairs.append(("matcher", .string("*"))) }
        pairs.append(("hooks", .array([hook])))
        return .object(pairs)
    }

    static func isOwned(_ hook: OrderedJSON) -> Bool { isOwnedCommand(hook["command"]?.stringValue) }

    static func isOwnedCommand(_ command: String?) -> Bool { command?.contains(ownedPathMarker) ?? false }

    /// Drops owned hook entries; groups and events emptied by that removal go too, and so does
    /// `hooks` itself when nothing of the user's is left in it.
    static func removeOwnedHooks(from root: OrderedJSON, dropEmpty: Bool = true) throws -> OrderedJSON {
        guard let hooks = root["hooks"] else { return root }
        guard case .object(let eventPairs) = hooks else { throw MergeError.unexpectedShape("hooks") }
        var removedAny = false
        var keptEvents: [(key: String, value: OrderedJSON)] = []
        for (event, value) in eventPairs {
            guard case .array(let groups) = value else {
                keptEvents.append((event, value))
                continue
            }
            var keptGroups: [OrderedJSON] = []
            var eventChanged = false
            for group in groups {
                guard let inner = group["hooks"]?.arrayValue else {
                    keptGroups.append(group)
                    continue
                }
                let remaining = inner.filter { !isOwned($0) }
                if remaining.count == inner.count {
                    keptGroups.append(group)
                    continue
                }
                eventChanged = true
                if !remaining.isEmpty {
                    var trimmed = group
                    trimmed.set("hooks", .array(remaining))
                    keptGroups.append(trimmed)
                }
            }
            removedAny = removedAny || eventChanged
            if eventChanged && keptGroups.isEmpty && dropEmpty { continue }
            keptEvents.append((event, .array(keptGroups)))
        }
        var result = root
        if removedAny && keptEvents.isEmpty && dropEmpty {
            result.remove("hooks")
        } else {
            result.set("hooks", .object(keptEvents))
        }
        return result
    }
}
