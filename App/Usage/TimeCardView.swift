import KaishaCore
import SwiftUI

/// Plan limits as an office time card (FR-14): 5-hour and weekly bars with reset countdowns, or why
/// there are none and how to get them (a limit check, ADR-0007, or a terminal session's status line).
struct TimeCardView: View {
    let card: TimeCard
    /// Turns plan-limit checks on (the card's own button); nil hides it.
    var onTurnOnChecks: (() -> Void)?
    /// The refresh button (`Store.refreshTimeCard`); nil hides it.
    var onRefresh: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Label("Time card", systemImage: "clock")
                    .font(.caption.weight(.semibold))
                Text("タイムカード").font(.caption2).foregroundStyle(Theme.textMuted)
                Spacer()
                if let asOf = card.asOf {
                    Text(asOf).font(.caption2.monospacedDigit()).foregroundStyle(Theme.warningText)
                }
                if let onRefresh {
                    Button(action: onRefresh) {
                        Image(systemName: "arrow.clockwise").font(.caption)
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(Theme.textMuted)
                    .disabled(card.isChecking)
                    .help("Refresh plan limits")
                    .accessibilityLabel("Refresh plan limits")
                    .accessibilityHint("Re-reads them now. A limit check runs at most every 15 minutes.")
                }
            }
            switch card.state {
            case .available:
                ForEach(card.bars, id: \.title) { bar in LimitBar(bar: bar) }
                if let footnote = card.footnote {
                    Text(footnote).font(.caption2.monospacedDigit()).foregroundStyle(Theme.textMuted)
                }
            case .noSource(let enhancedModeOn):
                note(
                    enhancedModeOn
                        ? "Plan limits come from a terminal session's status line, which the Desktop app "
                            + "doesn't run. Kaisha can check them with a small Claude request instead, which "
                            + "counts toward your plan."
                        : "Plan limits come from a terminal session's status line (Enhanced Mode), or from a "
                            + "small Claude request Kaisha can send for you, which counts toward your plan.")
                HStack(spacing: 12) {
                    if let onTurnOnChecks {
                        Button("Turn On Limit Checks", action: onTurnOnChecks)
                    }
                    if !enhancedModeOn {
                        Button("Enable Enhanced Mode…") { SettingsRouter.shared.open(.enhanced) }
                    }
                }
                .font(.caption)
                .buttonStyle(.link)
            case .waitingForData:
                note(
                    "Waiting for a terminal session's next reply. Its status line brings plan limits "
                        + "(Pro, Max and Ultra plans).")
            case .checking:
                note("Checking plan limits with a small Claude request…")
            case .waitingForCheck:
                note("Kaisha checks plan limits while a session works, at most every 15 minutes.")
            case .checkFailed(let reason):
                Label(
                    "Couldn't check plan limits: \(reason). Kaisha tries again later.",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.caption).foregroundStyle(Theme.warningText)
                .fixedSize(horizontal: false, vertical: true)
            }
            if card.state != .available, let footnote = card.footnote {
                Text(footnote).font(.caption2.monospacedDigit()).foregroundStyle(Theme.textMuted)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 6).fill(Theme.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.border))
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.caption).foregroundStyle(Theme.textMuted)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct LimitBar: View {
    let bar: TimeCard.Bar

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(bar.title).font(.caption)
                if bar.level != .normal {
                    Image(
                        systemName: bar.level == .critical
                            ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill"
                    )
                    .font(.caption2).foregroundStyle(color)
                }
                Spacer()
                Text(bar.percentText).font(.caption.monospacedDigit().weight(.semibold)).foregroundStyle(color)
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.border.opacity(0.6))
                    Capsule().fill(color).frame(width: max(3, geometry.size.width * (bar.fraction ?? 0)))
                        .opacity(bar.fraction == nil ? 0 : 1)
                }
            }
            .frame(height: 6)
            if let reset = bar.resetText {
                Text(reset).font(.caption2.monospacedDigit()).foregroundStyle(Theme.textMuted)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(bar.title) limit \(bar.percentText) used, "
                + (bar.resetText ?? "").replacingOccurrences(of: " · ", with: ", "))
    }

    private var color: Color {
        switch bar.level {
        case .critical: Theme.accent
        case .warning: Theme.warning
        case .normal: Theme.done
        }
    }
}
