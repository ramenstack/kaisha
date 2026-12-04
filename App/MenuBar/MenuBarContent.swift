import KaishaCore
import SwiftUI

/// The menu bar dropdown: needs-you sessions first, then everyone else (PRD FR-21).
struct MenuBarContent: View {
    let store: Store
    let panel: OfficePanelController
    @Environment(\.openWindow) private var openWindow
    @AppStorage("menu.waitingRoomExpanded") private var waitingRoomExpanded = false
    @AppStorage(Store.Keys.waitingRoomHours) private var waitingRoomHours = WaitingRoom.defaultHours

    var body: some View {
        let snapshot = store.snapshot
        VStack(alignment: .leading, spacing: 10) {
            header(snapshot)
            Divider()
            if snapshot.isEmpty {
                emptyState(snapshot)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(snapshot.atWork) { session in row(session) }
                }
                // Focus feedback ("…copied", "brought the terminal forward") also shows here: the
                // office panel, where it normally appears, may be hidden.
                if let toast = panel.interaction.toast {
                    Label(toast, systemImage: "info.circle")
                        .font(.caption)
                        .foregroundStyle(Theme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !snapshot.overflow.isEmpty {
                    Text("+\(snapshot.overflow.count) in the break room")
                        .font(.caption)
                        .foregroundStyle(Theme.textMuted)
                }
                if !snapshot.waitingRoom.isEmpty {
                    waitingRoom(snapshot.waitingRoom)
                }
            }
            TimeCardView(
                card: store.timeCard, onTurnOnChecks: { store.setLimitsCheck(enabled: true) },
                onRefresh: { store.refreshTimeCard() }
            )
            .onAppear { store.requestLimitsCheck() }
            ExpenseSlipView(slip: ExpenseSlip.make(usage: snapshot.usage, sessions: snapshot.allSessions))
            Divider()
            if store.simulating != nil || SimulatorController.isAvailable {
                simulatorRow
            }
            HStack(spacing: 14) {
                Button("Export Today's Report…") { Task { await ReportExporter.export(store: store) } }
                Button("Welcome Tour…") { OnboardingController.shared.show() }
                Button("Waiting Room…") { SettingsRouter.shared.openWaitingRoom() }
                Spacer()
            }
            .buttonStyle(.link)
            .font(.caption)
            HStack {
                Button("Open Office") { panel.show() }
                Spacer()
                Button("Diagnostics…") {
                    NSApp.activate()
                    openWindow(id: "diagnostics")
                }
                Button("Settings…") { SettingsRouter.shared.open() }
                Button("Quit") { NSApp.terminate(nil) }
            }
            .buttonStyle(.borderless)
        }
        .padding(12)
        .frame(width: 340)
    }

    private func row(_ session: SessionState, since: Date? = nil) -> some View {
        SessionRow(
            session: session, paths: store.paths, since: since,
            onFocus: { panel.interaction.focus(session) },
            onClose: panel.interaction.canClose(session) ? { panel.interaction.close(session) } : nil)
    }

    /// Sessions quiet long enough to leave their desks (FR-32); still clickable.
    private func waitingRoom(_ sessions: [SessionState]) -> some View {
        DisclosureGroup(isExpanded: $waitingRoomExpanded) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(sessions) { session in row(session, since: session.idleStartedAt) }
                Button("Open the Waiting Room…") { SettingsRouter.shared.openWaitingRoom() }
                    .buttonStyle(.link).font(.caption)
            }
            .padding(.top, 4)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "chair.lounge").foregroundStyle(Theme.textMuted)
                Text("Waiting room").font(.callout)
                Text("待合室").font(.caption2).foregroundStyle(Theme.textMuted)
                Spacer()
                Text("\(sessions.count) quiet \(waitingRoomHours) h+")
                    .font(.caption).foregroundStyle(Theme.textMuted)
            }
        }
        .accessibilityLabel("Waiting room, \(sessions.count) quiet sessions")
    }

    /// Office simulator (FR-30): Debug builds, or hold ⌥ while opening the menu.
    private var simulatorRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "theatermasks").foregroundStyle(Theme.textMuted)
            if let name = store.simulating {
                Text("Simulating \(name)").font(.caption)
                Spacer()
                Button("Stop") { store.stopSimulation() }.buttonStyle(.link).font(.caption)
            } else {
                Text("Simulator").font(.caption).foregroundStyle(Theme.textMuted)
                Spacer()
                ForEach(SimulatorController.bundledTimelines, id: \.self) { name in
                    Button(name) {
                        SimulatorController.start(name, store: store)
                        panel.show()
                    }
                    .buttonStyle(.link).font(.caption)
                }
            }
        }
    }

    private func header(_ snapshot: OfficeSnapshot) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Kaisha").font(.headline)
            Text("会社").font(.caption).foregroundStyle(Theme.textMuted)
            Spacer()
            if snapshot.needsYouCount > 0 {
                Label("\(snapshot.needsYouCount) need you", systemImage: "seal.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.accentText)
            } else if !snapshot.isEmpty {
                Text(
                    "\(snapshot.seated.count + snapshot.overflow.count) at work"
                        + (snapshot.waitingRoom.isEmpty ? "" : " · \(snapshot.waitingRoom.count) waiting")
                )
                .font(.caption)
                .foregroundStyle(Theme.textMuted)
            }
        }
    }

    @ViewBuilder
    private func emptyState(_ snapshot: OfficeSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("No one's at work yet").font(.callout)
            if !snapshot.health.missingRoots.isEmpty {
                let missing = store.paths.claudeRoots.filter { snapshot.health.missingRoots.contains($0.id) }
                    .map { store.paths.abbreviate($0.path.path) }
                Text("Claude Code data not found in \(missing.isEmpty ? "~/.claude" : missing.joined(separator: ", "))")
                    .font(.caption)
                    .foregroundStyle(Theme.textMuted)
            } else {
                Text("Start a Claude Code session and it will take a desk.")
                    .font(.caption)
                    .foregroundStyle(Theme.textMuted)
            }
        }
    }
}

struct SessionRow: View {
    let session: SessionState
    let paths: Paths
    /// The time the trailing clock counts from (the waiting room passes when it went quiet).
    var since: Date?
    /// Go to the session's window (FR-23), the same as clicking its salaryman.
    var onFocus: () -> Void
    /// Close Session (FR-31), offered only for background sessions.
    var onClose: (() -> Void)?

    var body: some View {
        Button(action: onFocus) { content }
            .buttonStyle(SessionRowButtonStyle())
            .accessibilityLabel("\(session.name), \(session.activity.genericLabel)")
            .accessibilityHint("Goes to the session's window")
            .accessibilityActions {
                if let onClose { Button("Close session", action: onClose) }
            }
            .help(helpText)
            .contextMenu {
                Button("Go to Session", action: onFocus)
                if let onClose { Button("Close Session…", role: .destructive, action: onClose) }
            }
    }

    /// Background sessions have no window: clicking copies the command that opens them.
    private var helpText: String {
        let place = paths.abbreviate(session.cwd)
        return onClose == nil
            ? "Go to the session · \(place)"
            : "Runs in the background: copies the command that opens it · \(place)"
    }

    private var content: some View {
        HStack(spacing: 8) {
            Image(systemName: ActivityStyle.symbol(for: session.activity))
                .foregroundStyle(ActivityStyle.color(for: session.activity))
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(session.name).lineLimit(1)
                Text("\(session.project) · \(session.activity.label)")
                    .font(.caption)
                    .foregroundStyle(Theme.textMuted)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Text(since ?? session.activitySince, style: .relative)
                .font(.caption.monospacedDigit())
                .foregroundStyle(Theme.textMuted)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A full-width menu row: highlights on hover and press, like a menu item.
private struct SessionRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SessionRowHighlight(configuration: configuration)
    }
}

private struct SessionRowHighlight: View {
    let configuration: ButtonStyleConfiguration
    @State private var hovering = false

    var body: some View {
        configuration.label
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(Theme.surfaceRaised.opacity(configuration.isPressed ? 1 : hovering ? 0.7 : 0))
            )
            .onHover { hovering = $0 }
    }
}
