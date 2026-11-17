import Foundation
import Testing

@testable import KaishaCore

/// A scripted process table.
struct FakeProcessTree: ProcessTree {
    var parents: [Int32: Int32]
    var ttys: [Int32: String] = [:]
    func parent(of pid: Int32) -> Int32? { parents[pid] }
    func tty(of pid: Int32) -> String? { ttys[pid] }
}

@Suite("Click to focus routing")
struct FocusRouterTests {
    func session(
        entrypoint: Entrypoint = .cli, pid: Int32? = 500, tmux: String? = nil, host: String? = nil
    )
        -> SessionState
    {
        var state = SessionState(
            id: "11111111-2222-4333-8444-555555555555", rootId: "default", name: "S", cwd: "/p",
            entrypoint: entrypoint, activity: .idle, now: .t0)
        state.pid = pid
        state.tmux = tmux
        state.hostSessionId = host
        return state
    }

    let tree = FakeProcessTree(parents: [500: 400, 400: 300, 300: 200], ttys: [500: "/dev/ttys004"])

    @Test("desktop sessions deep-link to the exact session")
    func desktop() {
        let route = FocusRouter.route(
            for: session(entrypoint: .claudeDesktop, host: "local_f6c3fa33-8344-40ac-b8a0-7d1e91097a53"), tree: tree
        ) { _ in nil }
        #expect(
            route == .desktop(URL(string: "claude://code/continue?session=local_f6c3fa33-8344-40ac-b8a0-7d1e91097a53")!)
        )
        #expect(FocusRouter.route(for: session(entrypoint: .claudeDesktop), tree: tree) { _ in nil } == .unavailable)
    }

    @Test("Terminal.app and iTerm2 sessions select their tab by TTY")
    func terminals() {
        #expect(
            FocusRouter.route(for: session(), tree: tree) { $0 == 200 ? "com.apple.Terminal" : nil }
                == .terminalTab(bundleId: "com.apple.Terminal", tty: "/dev/ttys004"))
        #expect(
            FocusRouter.route(for: session(), tree: tree) { $0 == 300 ? "com.googlecode.iterm2" : nil }
                == .terminalTab(bundleId: "com.googlecode.iterm2", tty: "/dev/ttys004"))
    }

    @Test("other terminals activate the owning app; tmux sessions select the pane")
    func others() {
        #expect(
            FocusRouter.route(for: session(), tree: tree) { $0 == 300 ? "dev.warp.Warp-Stable" : nil } == .app(pid: 300)
        )
        #expect(
            FocusRouter.route(for: session(tmux: "/private/tmp/tmux-501/default,1111,0"), tree: tree) { _ in nil }
                == .tmux(socket: "/private/tmp/tmux-501/default", panePID: 400, sessionPID: 500))
        #expect(FocusRouter.route(for: session(), tree: tree) { _ in nil } == .unavailable)
        #expect(FocusRouter.route(for: session(pid: nil), tree: tree) { _ in nil } == .unavailable)
    }

    @Test(
        "host session ids are validated before they reach a URL",
        arguments: ["local_abc-123", "local_", "abc", "local_a b", "local_x?y=1", "local_../../x"])
    func hostIds(value: String) {
        #expect(Validate.isHostSessionId(value) == (value == "local_abc-123"))
        #expect((FocusRouter.deepLink(hostSessionId: value) != nil) == (value == "local_abc-123"))
    }

    @Test("tmux socket paths are parsed defensively")
    func tmuxSocket() {
        #expect(FocusRouter.tmuxSocket("/private/tmp/tmux-501/default,1111,0") == "/private/tmp/tmux-501/default")
        #expect(FocusRouter.tmuxSocket("relative,1,0") == nil)
        #expect(FocusRouter.tmuxSocket("/tmp/../etc/x,1,0") == nil)
    }

    @Test("the registry's hostSessionId is decoded only when valid")
    func registryHostId() throws {
        func entry(_ host: String) throws -> RegistryEntry {
            let json =
                #"{"pid":42,"sessionId":"abcdef12-3456","cwd":"/p","entrypoint":"claude-desktop","hostSessionId":"\#(host)"}"#
            return try #require(RegistryEntry(data: Data(json.utf8)))
        }
        #expect(
            try entry("local_f6c3fa33-8344-40ac-b8a0-7d1e91097a53").hostSessionId
                == "local_f6c3fa33-8344-40ac-b8a0-7d1e91097a53")
        #expect(try entry("evil;rm").hostSessionId == nil)
    }

    @Test("the real process table answers for this test process")
    func darwinTree() {
        let tree = DarwinProcessTree()
        let pid = getpid()
        #expect(tree.parent(of: pid) != nil)
        #expect(tree.ancestors(of: pid).first == pid)
        #expect(tree.parent(of: 999_999) == nil)
    }
}
