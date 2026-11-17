import KaishaCore
import SwiftUI

/// Tokens and API-equivalent cost as an expense slip (FR-15).
struct ExpenseSlipView: View {
    let slip: ExpenseSlip
    var showsSessions = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Label("Expense slip", systemImage: "yensign.circle")
                    .font(.caption.weight(.semibold))
                Text("経費").font(.caption2).foregroundStyle(Theme.textMuted)
                Spacer()
            }
            HStack(spacing: 16) {
                total(slip.today)
                total(slip.week)
                Spacer()
            }
            if !slip.models.isEmpty {
                Divider()
                ForEach(slip.models, id: \.title) { line in row(line) }
            }
            if showsSessions, !slip.sessions.isEmpty {
                Divider()
                ForEach(slip.sessions, id: \.title) { line in row(line) }
            }
            Text(slip.note).font(.caption2).foregroundStyle(Theme.textMuted)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 6).fill(Theme.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.border))
    }

    private func total(_ line: ExpenseSlip.Line) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(line.title).font(.caption2).foregroundStyle(Theme.textMuted)
            Text(line.cost).font(.callout.monospacedDigit().weight(.semibold))
            Text("\(line.tokens) tokens").font(.caption2.monospacedDigit()).foregroundStyle(Theme.textMuted)
        }
        .accessibilityElement(children: .combine)
    }

    private func row(_ line: ExpenseSlip.Line) -> some View {
        HStack {
            Text(line.title).font(.caption).lineLimit(1)
            Spacer()
            Text(line.tokens).font(.caption2.monospacedDigit()).foregroundStyle(Theme.textMuted)
            Text(line.cost).font(.caption.monospacedDigit()).frame(minWidth: 64, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}
