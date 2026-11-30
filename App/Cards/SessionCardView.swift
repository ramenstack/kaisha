import KaishaCore
import SwiftUI

/// The hover card (FR-22): who, where, what, how long, how much, the prompt cache, and the PR.
struct SessionCardView: View {
    let session: SessionState
    let displayName: String
    let paths: Paths

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: ActivityStyle.symbol(for: session.activity))
                    .foregroundStyle(ActivityStyle.color(for: session.activity))
                Text(displayName).font(.headline).lineLimit(1)
                Spacer(minLength: 4)
                Text(session.hostLabel).font(.caption2).foregroundStyle(Theme.textMuted)
            }
            Text(paths.abbreviate(session.cwd)).font(.caption).foregroundStyle(Theme.textMuted).lineLimit(1)
                .truncationMode(.middle)
            if let branch = session.gitBranch {
                Label(branch, systemImage: "arrow.triangle.branch").font(.caption).lineLimit(1)
            }
            Divider()
            HStack(alignment: .firstTextBaseline) {
                Text(session.activity.label).font(.callout.weight(.medium)).lineLimit(1)
                Spacer()
                Text(session.activitySince, style: .relative)
                    .font(.caption.monospacedDigit()).foregroundStyle(Theme.textMuted)
            }
            if let target = session.toolTarget {
                Text(target).font(.caption.monospaced()).foregroundStyle(Theme.textMuted).lineLimit(1)
            }
            HStack(spacing: 10) {
                if let model = session.modelDisplayName ?? session.model.map(ExpenseSlip.modelName) {
                    Label(model, systemImage: "cpu").lineLimit(1)
                }
                if let context = session.contextPercentage {
                    Text("ctx \(Int(context.rounded()))%").monospacedDigit()
                }
                if let usage = session.usage {
                    Text("\(ExpenseSlip.tokens(usage.totals.tokens.total)) tok").monospacedDigit()
                    Text(ExpenseSlip.money(usage.displayCostUSD)).monospacedDigit()
                }
            }
            .font(.caption)
            .foregroundStyle(Theme.textMuted)
            if let cache = session.promptCache {
                PromptCacheLine(cache: cache)
            }
            if let pr = session.pr {
                HStack(spacing: 6) {
                    Image(systemName: "tray.full.fill").foregroundStyle(
                        pr.needsAttention ? Theme.accent : Theme.warning)
                    Text("PR #\(pr.number)" + pr.badgeSuffix).font(.caption).lineLimit(1)
                }
            }
        }
        .padding(10)
        .frame(width: 280, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 6).fill(Theme.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.border))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
        .accessibilityElement(children: .combine)
    }
}
