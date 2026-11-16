import Foundation
import Testing

@testable import KaishaCore

@Suite("Registry entries")
struct RegistryEntryTests {
    @Test("every captured registry fixture decodes")
    func capturedFixturesDecode() throws {
        let files = try Fixture.registryFiles()
        #expect(!files.isEmpty)
        for file in files {
            let entry = try #require(RegistryEntry(data: try Data(contentsOf: file)), "\(file.lastPathComponent)")
            #expect(entry.pid > 0)
            #expect(Validate.isSessionId(entry.sessionId))
            #expect(!entry.cwd.isEmpty)
        }
    }

    @Test("decodes known fields and maps enums")
    func decodesFields() throws {
        let entry = try #require(
            RegistryEntry(
                data: registryJSON(pid: 42, sessionId: "abcdef12-3456", status: "idle", entrypoint: "claude-desktop")))
        #expect(entry.pid == 42)
        #expect(entry.status == .idle)
        #expect(entry.entrypoint == .claudeDesktop)
        #expect(entry.startedAt == Date(timeIntervalSince1970: 1_794_850_000))
    }

    @Test(
        "rejects entries missing identity fields",
        arguments: [
            #"{"sessionId": "abcdef12-3456", "cwd": "/x"}"#,
            #"{"pid": 1, "cwd": "/x"}"#,
            #"{"pid": 1, "sessionId": "abcdef12-3456"}"#,
            #"{"pid": -5, "sessionId": "abcdef12-3456", "cwd": "/x"}"#,
            #"{"pid": 1, "sessionId": "../../etc/passwd", "cwd": "/x"}"#,
            #"[1, 2, 3]"#,
            "not json",
        ])
    func rejectsInvalid(json: String) {
        #expect(RegistryEntry(data: Data(json.utf8)) == nil)
    }

    @Test("tolerates unknown fields and wrong types for optional fields")
    func toleratesUnknownFields() throws {
        let json = #"""
            {"pid": 7, "sessionId": "abcdef12-3456", "cwd": "/x", "status": 12, "name": ["weird"],
             "brandNewField": {"a": 1}, "startedAt": "yesterday"}
            """#
        let entry = try #require(RegistryEntry(data: Data(json.utf8)))
        #expect(entry.name == nil)
        #expect(entry.startedAt == nil)
        #expect(entry.status == .other("unknown"))
    }
}

@Suite("Registry scanner")
struct RegistryScannerTests {
    @Test("returns live entries only and never reads .key files")
    func scansLiveEntries() throws {
        let temp = try TempDirectory()
        try temp.write(registryJSON(pid: 1, sessionId: "aaaaaaaa-0001", startedAt: 2), to: "sessions/1.json")
        try temp.write(registryJSON(pid: 2, sessionId: "aaaaaaaa-0002", startedAt: 1), to: "sessions/2.json")
        try temp.write(registryJSON(pid: 3, sessionId: "aaaaaaaa-0003"), to: "sessions/3.json")
        try temp.write(Data("secret".utf8), to: "sessions/1.deadbeef.key")
        let root = ClaudeRoot.make(path: temp.url, isDefault: true)

        let scan = RegistryScanner(liveness: FakeLiveness(alive: [1, 2])).scan(root)

        #expect(scan.rootExists)
        #expect(scan.entries.map(\.sessionId) == ["aaaaaaaa-0002", "aaaaaaaa-0001"])  // sorted by startedAt
    }

    @Test("ignores oversized and malformed files")
    func ignoresBadFiles() throws {
        let temp = try TempDirectory()
        try temp.write(Data(repeating: 0x20, count: RegistryScanner.maxFileBytes + 10), to: "sessions/9.json")
        try temp.write(Data("{".utf8), to: "sessions/8.json")
        let scan = RegistryScanner(liveness: FakeLiveness(alive: [8, 9])).scan(
            ClaudeRoot.make(path: temp.url, isDefault: true))
        #expect(scan.entries.isEmpty)
    }

    @Test("keeps the newest file when two describe the same session")
    func dedupesSessions() throws {
        let temp = try TempDirectory()
        var old =
            try JSONSerialization.jsonObject(with: registryJSON(pid: 1, sessionId: "aaaaaaaa-0001")) as? [String: Any]
        old?["statusUpdatedAt"] = 1000
        old?["status"] = "idle"
        var new =
            try JSONSerialization.jsonObject(with: registryJSON(pid: 2, sessionId: "aaaaaaaa-0001")) as? [String: Any]
        new?["statusUpdatedAt"] = 2000
        new?["status"] = "busy"
        try temp.write(try JSONSerialization.data(withJSONObject: old ?? [:]), to: "sessions/1.json")
        try temp.write(try JSONSerialization.data(withJSONObject: new ?? [:]), to: "sessions/2.json")

        let scan = RegistryScanner(liveness: FakeLiveness(alive: [1, 2])).scan(
            ClaudeRoot.make(path: temp.url, isDefault: true))
        #expect(scan.entries.count == 1)
        #expect(scan.entries.first?.status == .busy)
    }

    @Test("reports a missing root")
    func missingRoot() {
        let root = ClaudeRoot.make(path: URL(fileURLWithPath: "/nonexistent/kaisha-\(UUID())"), isDefault: true)
        let scan = RegistryScanner(liveness: FakeLiveness(alive: [])).scan(root)
        #expect(!scan.rootExists)
        #expect(scan.entries.isEmpty)
    }

    @Test("captured fixtures scan as live when their PIDs are alive")
    func capturedFixturesScan() throws {
        let temp = try TempDirectory()
        var pids = Set<Int32>()
        for file in try Fixture.registryFiles() {
            let data = try Data(contentsOf: file)
            if let entry = RegistryEntry(data: data) { pids.insert(entry.pid) }
            try temp.write(data, to: "sessions/\(file.lastPathComponent)")
        }
        let scan = RegistryScanner(liveness: FakeLiveness(alive: pids)).scan(
            ClaudeRoot.make(path: temp.url, isDefault: true))
        #expect(scan.entries.count == pids.count)
    }
}

@Suite("Process start parsing")
struct ProcStartTests {
    @Test("parses ps lstart format as UTC")
    func parsesUTC() throws {
        let date = try #require(ProcStart.parse("Mon Nov 16 18:27:45 2026"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        #expect(
            [parts.year, parts.month, parts.day, parts.hour, parts.minute, parts.second] == [2026, 11, 16, 18, 27, 45])
    }

    @Test("handles padded single-digit days and rejects garbage", arguments: ["Fri Nov  6 01:02:03 2026"])
    func paddedDay(value: String) {
        #expect(ProcStart.parse(value) != nil)
        #expect(ProcStart.parse("yesterday at noon") == nil)
    }

    @Test("the current process is alive and its start time verifies")
    func currentProcessAlive() throws {
        let pid = ProcessInfo.processInfo.processIdentifier
        let start = try #require(DarwinProcessLiveness.startTime(of: pid))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        calendar.locale = Locale(identifier: "en_US_POSIX")
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "EEE MMM d HH:mm:ss yyyy"
        let procStart = formatter.string(from: start)

        #expect(DarwinProcessLiveness().isAlive(pid: pid, procStart: procStart))
        #expect(!DarwinProcessLiveness().isAlive(pid: pid, procStart: "Mon Jan 1 00:00:00 2001"))
        #expect(!DarwinProcessLiveness().isAlive(pid: 0, procStart: nil))
    }
}
