import KaishaCore
import SwiftUI

/// Plan limits as an office time card (FR-14): 5-hour and weekly bars with reset countdowns.
struct TimeCardView: View {
    let card: TimeCard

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
            }
            switch card.state {
            case .available:
                ForEach(card.bars, id: \.title) { bar in LimitBar(bar: bar) }
            case .enhancedModeOff:
                VStack(alignment: .leading, spacing: 2) {
                    Text("Plan limits come from your status line, which needs Enhanced Mode.")
                        .font(.caption).foregroundStyle(Theme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Enable Enhanced Mode…") { SettingsRouter.shared.open(.enhanced) }
                        .font(.caption)
                        .buttonStyle(.link)
                }
            case .waitingForData:
                Text(
                    "Waiting for a terminal session's next reply. Its status line brings plan limits "
                        + "(Pro, Max and Ultra plans)."
                )
                .font(.caption).foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            case .noTerminalSession:
                Text(
                    "Plan limits come from the status line, which only terminal sessions run, not the "
                        + "Desktop app. Send one message in a terminal session to fill this in."
                )
                .font(.caption).foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 6).fill(Theme.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.border))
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
        .accessibilityLabel("\(bar.title) limit \(bar.percentText) used, \(bar.resetText ?? "")")
    }

    private var color: Color {
        switch bar.level {
        case .critical: Theme.accent
        case .warning: Theme.warning
        case .normal: Theme.done
        }
    }
}
