import KaishaCore
import SwiftUI

/// The menu bar dropdown: needs-you sessions first, then everyone else (PRD FR-21).
struct MenuBarContent: View {
    let store: Store
    let panel: OfficePanelController
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let snapshot = store.snapshot
        VStack(alignment: .leading, spacing: 10) {
            header(snapshot)
            Divider()
            if snapshot.isEmpty {
                emptyState(snapshot)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(snapshot.allSessions) { session in
                        SessionRow(
                            session: session, paths: store.paths,
                            onClose: panel.interaction.canClose(session)
                                ? { panel.interaction.close(session) } : nil)
                    }
                }
                if !snapshot.overflow.isEmpty {
                    Text("+\(snapshot.overflow.count) in the break room")
                        .font(.caption)
                        .foregroundStyle(Theme.textMuted)
                }
            }
            TimeCardView(
                card: TimeCard.make(
                    limits: snapshot.limits, enhancedModeOn: store.enhancedModeInstalled, now: snapshot.generatedAt))
            ExpenseSlipView(slip: ExpenseSlip.make(usage: snapshot.usage, sessions: snapshot.allSessions))
            Divider()
            if store.simulating != nil || SimulatorController.isAvailable {
                simulatorRow
            }
            HStack(spacing: 14) {
                Button("Export Today's Report…") { Task { await ReportExporter.export(store: store) } }
                Button("Welcome Tour…") { OnboardingController.shared.show() }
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
                Text("\(snapshot.seated.count + snapshot.overflow.count) at work")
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
    /// Close Session (FR-31), offered only for background sessions.
    var onClose: (() -> Void)?

    var body: some View {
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
            Text(session.activitySince, style: .relative)
                .font(.caption.monospacedDigit())
                .foregroundStyle(Theme.textMuted)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(session.name), \(session.activity.genericLabel)")
        .accessibilityActions {
            if let onClose { Button("Close session", action: onClose) }
        }
        .help(paths.abbreviate(session.cwd))
        .contextMenu {
            if let onClose { Button("Close Session…", role: .destructive, action: onClose) }
        }
    }
}
