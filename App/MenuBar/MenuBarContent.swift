import KaishaCore
import SwiftUI

/// The menu bar dropdown: needs-you sessions first, then everyone else (PRD FR-21).
struct MenuBarContent: View {
    let store: Store
    let panel: OfficePanelController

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
                        SessionRow(session: session, paths: store.paths)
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
            HStack {
                Button("Open Office") { panel.show() }
                Spacer()
                SettingsLink { Text("Settings…") }
                Button("Quit") { NSApp.terminate(nil) }
            }
            .buttonStyle(.borderless)
        }
        .padding(12)
        .frame(width: 340)
    }

    private func header(_ snapshot: OfficeSnapshot) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Kaisha").font(.headline)
            Text("会社").font(.caption).foregroundStyle(Theme.textMuted)
            Spacer()
            if snapshot.needsYouCount > 0 {
                Label("\(snapshot.needsYouCount) need you", systemImage: "seal.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.accent)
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
                Text("Claude Code data not found in ~/.claude")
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
        .accessibilityLabel("\(session.name), \(session.activity.label)")
        .help(paths.abbreviate(session.cwd))
    }
}
