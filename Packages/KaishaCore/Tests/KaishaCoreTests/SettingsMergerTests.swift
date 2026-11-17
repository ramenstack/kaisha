import Foundation
import Testing

@testable import KaishaCore

/// Golden files live next to the inputs: `<case>.json` → `<case>.installed.json`.
/// Re-record with `KAISHA_RECORD_GOLDEN=1 swift test --filter SettingsMerger` and review the diff.
enum Golden {
    static let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appending(path: "Fixtures/settings")
    static var recording: Bool { ProcessInfo.processInfo.environment["KAISHA_RECORD_GOLDEN"] == "1" }

    static func input(_ name: String) throws -> Data { try Data(contentsOf: directory.appending(path: "\(name).json")) }

    static func check(_ actual: Data, against name: String) throws {
        let url = directory.appending(path: "\(name).installed.json")
        if recording { try actual.write(to: url) }
        let expected = try Data(contentsOf: url)
        #expect(
            actual == expected,
            "golden mismatch for \(name):\n\(String(bytes: actual, encoding: .utf8) ?? "")")
    }
}

@Suite("Settings merger")
struct SettingsMergerTests {
    static let goldenCases = ["empty", "existing-hooks", "statusline-padding"]

    @Test("install matches the golden file", arguments: goldenCases)
    func golden(name: String) throws {
        let result = try SettingsMerger.install(try Golden.input(name))
        try Golden.check(result.settings, against: name)
    }

    @Test("install is idempotent", arguments: goldenCases)
    func idempotent(name: String) throws {
        let first = try SettingsMerger.install(try Golden.input(name))
        let second = try SettingsMerger.install(first.settings, previousOriginal: first.originalStatusLine)
        #expect(second.settings == first.settings)
        #expect(second.originalStatusLine == first.originalStatusLine)
    }

    @Test("install → uninstall is semantically equal to the original", arguments: goldenCases)
    func roundTrip(name: String) throws {
        let original = try Golden.input(name)
        let installed = try SettingsMerger.install(original)
        let restored = try SettingsMerger.uninstall(
            installed.settings, originalStatusLine: installed.originalStatusLine)
        #expect(try OrderedJSON.parse(restored).semanticallyEquals(try OrderedJSON.parse(original)))
        let again = try SettingsMerger.uninstall(restored, originalStatusLine: installed.originalStatusLine)
        #expect(again == restored)
    }

    @Test("a missing settings file installs into a new one")
    func missingFile() throws {
        let result = try SettingsMerger.install(nil)
        #expect(try SettingsMerger.inspect(result.settings).isFullyInstalled)
        #expect(result.originalStatusLine == nil)
        let removed = try SettingsMerger.uninstall(result.settings, originalStatusLine: nil)
        #expect(String(bytes: removed, encoding: .utf8) == "{}\n")
    }

    @Test("every hook is an async command hook on the bridge; tool events match all tools")
    func shape() throws {
        let root = try OrderedJSON.parse(try SettingsMerger.install(nil).settings)
        for event in SettingsMerger.events {
            let group = try #require(root["hooks"]?[event]?.arrayValue?.last)
            let hook = try #require(group["hooks"]?.arrayValue?.first)
            #expect(hook["command"]?.stringValue == SettingsMerger.bridgeCommand)
            #expect(hook["async"] == .bool(true))
            #expect(hook["type"]?.stringValue == "command")
            #expect((group["matcher"]?.stringValue == "*") == SettingsMerger.toolEvents.contains(event))
        }
        #expect(root["statusLine"]?["command"]?.stringValue == SettingsMerger.wrapperCommand)
    }

    @Test("the user's own hooks, keys, numbers and status line padding are preserved")
    func preserves() throws {
        let result = try SettingsMerger.install(try Golden.input("existing-hooks"))
        let root = try OrderedJSON.parse(result.settings)
        let preToolUse = try #require(root["hooks"]?["PreToolUse"]?.arrayValue)
        #expect(preToolUse.first?["matcher"]?.stringValue == "Bash")
        #expect(preToolUse.count == 2)
        #expect(root["feedbackSurveyState"]?["lastShownTime"] == .number("1794850000123"))
        #expect(root["env"]?["MAX_THINKING_TOKENS"]?.stringValue == "1.50e3")

        let padded = try SettingsMerger.install(try Golden.input("statusline-padding"))
        #expect(padded.originalStatusLineCommand == "bash ~/.claude/statusline-command.sh")
        #expect(try OrderedJSON.parse(padded.settings)["statusLine"]?["padding"] == .number("0"))
    }

    @Test(
        "refuses JSONC, invalid JSON and unexpected shapes",
        arguments: [
            ("jsonc", SettingsMerger.MergeError.invalidJSON), ("trailing-comma", .invalidJSON),
            ("hooks-array", .unexpectedShape("hooks")), ("statusline-unsupported", .unsupportedStatusLine),
        ])
    func refuses(name: String, error: SettingsMerger.MergeError) throws {
        let input = try Golden.input(name)
        #expect(throws: error) { _ = try SettingsMerger.install(input) }
    }

    @Test("uninstall leaves a status line the user changed after install alone")
    func userChangedStatusLine() throws {
        let installed = try SettingsMerger.install(try Golden.input("statusline-padding"))
        var root = try OrderedJSON.parse(installed.settings)
        root.set("statusLine", .object([("type", .string("command")), ("command", .string("echo mine"))]))
        let restored = try OrderedJSON.parse(
            try SettingsMerger.uninstall(root.rendered(), originalStatusLine: installed.originalStatusLine))
        #expect(restored["statusLine"]?["command"]?.stringValue == "echo mine")
        #expect(restored["hooks"] == nil)
    }

    @Test("inspection reports partial installs and disabled hooks")
    func inspection() throws {
        let partial = Data(
            #"{"disableAllHooks":true,"hooks":{"Stop":[{"hooks":[{"type":"command","command":"~/.kaisha/bin/kaisha-bridge hook"}]}]}}"#
                .utf8)
        let inspection = try SettingsMerger.inspect(partial)
        #expect(inspection.installedEvents == ["Stop"])
        #expect(inspection.isInstalled)
        #expect(!inspection.isFullyInstalled)
        #expect(inspection.hooksDisabled)
    }
}

@Suite("Ordered JSON")
struct OrderedJSONTests {
    @Test("round-trips key order, number spelling and escapes")
    func roundTrip() throws {
        let text = #"{"b":1,"a":[1.50,-2e3,true,null],"s":"q\"\\\n\u0001é"}"#
        let value = try OrderedJSON.parse(Data(text.utf8))
        guard case .object(let pairs) = value else {
            Issue.record("not an object")
            return
        }
        #expect(pairs.map(\.key) == ["b", "a", "s"])
        #expect(value["a"]?.arrayValue?.first == .number("1.50"))
        #expect(try OrderedJSON.parse(value.rendered()) == value)
    }

    @Test("rejects non-JSON", arguments: ["", "{", #"{"a":1,}"#, "// c\n{}", "[01]", #"{"a":nul}"#, "{} {}"])
    func rejects(text: String) {
        #expect(throws: (any Error).self) { _ = try OrderedJSON.parse(Data(text.utf8)) }
    }
}
