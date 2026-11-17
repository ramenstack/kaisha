import AppKit
import KaishaCore
import Observation

/// Selection, hover card, toasts and the per-session actions of the office (FR-19, FR-22 – FR-24).
@MainActor
@Observable
final class OfficeInteraction {
    var selectedId: String?
    /// The session whose card is showing (hover or Space).
    var cardId: String?
    private(set) var toast: String?
    /// Rename Label: local display names by session id.
    private(set) var aliases: [String: String]
    /// Pin Desk: session name → desk index.
    private(set) var pins: [String: Int]

    @ObservationIgnored private let store: Store
    @ObservationIgnored private let focuser = SessionFocuser()
    @ObservationIgnored private var toastTask: Task<Void, Never>?

    init(store: Store) {
        self.store = store
        aliases = UserDefaults.standard.dictionary(forKey: Keys.aliases) as? [String: String] ?? [:]
        pins = UserDefaults.standard.dictionary(forKey: Keys.pins) as? [String: Int] ?? [:]
        store.setDeskPins(pins)
    }

    func displayName(_ session: SessionState) -> String {
        guard let alias = aliases[session.id], !alias.isEmpty else { return session.plateLabel }
        return alias.count <= 14 ? alias : String(alias.prefix(13)) + "…"
    }

    // MARK: Actions

    func focus(_ session: SessionState) {
        Task {
            switch await focuser.focus(session) {
            case .focused: break
            case .approximate(let message), .failed(let message): show(message)
            }
        }
    }

    func openPR(_ session: SessionState) {
        guard let url = session.pr?.url, url.scheme == "https" else { return }
        NSWorkspace.shared.open(url)
    }

    func revealProject(_ session: SessionState) {
        let url = URL(fileURLWithPath: session.cwd, isDirectory: true)
        guard FileManager.default.fileExists(atPath: url.path) else {
            show("That project folder no longer exists")
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func copySessionId(_ session: SessionState) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(session.id, forType: .string)
        show("Session id copied")
    }

    func rename(_ session: SessionState) {
        let alert = NSAlert()
        alert.messageText = "Rename “\(session.name)”"
        alert.informativeText = "Shown on the name plate in Kaisha only. Leave empty to use the session's own name."
        let field = NSTextField(string: aliases[session.id] ?? "")
        field.frame = NSRect(x: 0, y: 0, width: 240, height: 24)
        field.placeholderString = session.name
        alert.accessoryView = field
        alert.addButton(withTitle: "Rename")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        NSApp.activate()
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let alias = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        aliases[session.id] = alias.isEmpty ? nil : String(alias.prefix(40))
        UserDefaults.standard.set(aliases, forKey: Keys.aliases)
    }

    func isPinned(_ session: SessionState) -> Bool { pins[session.name] != nil }

    func togglePin(_ session: SessionState) {
        if pins[session.name] != nil {
            pins[session.name] = nil
            show("“\(session.name)” no longer has a reserved desk")
        } else if let desk = session.deskIndex {
            pins = pins.filter { $0.value != desk }
            pins[session.name] = desk
            show("Desk \(desk + 1) is now reserved for “\(session.name)”")
        }
        UserDefaults.standard.set(pins, forKey: Keys.pins)
        store.setDeskPins(pins)
    }

    // MARK: Keyboard

    /// Moves the selection through seated sessions in desk order (arrow keys).
    func moveSelection(by step: Int, in sessions: [SessionState]) {
        guard !sessions.isEmpty else { return }
        let index =
            sessions.firstIndex { $0.id == selectedId }.map { ($0 + step + sessions.count) % sessions.count } ?? 0
        selectedId = sessions[index].id
        if cardId != nil { cardId = selectedId }
    }

    func show(_ message: String) {
        toast = message
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }

    private enum Keys {
        static let aliases = "office.aliases"
        static let pins = "office.deskPins"
    }
}
