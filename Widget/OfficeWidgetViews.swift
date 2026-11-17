import KaishaCore
import SwiftUI
import WidgetKit

/// Small: needs-you count plus three mini desks (FR-27).
struct SmallOfficeView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            WidgetHeader(snapshot: snapshot)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(snapshot.needsYou)")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(snapshot.needsYou > 0 ? WidgetStyle.accent : .primary)
                Text(snapshot.needsYou == 1 ? "needs you" : "need you").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(Array(snapshot.desks.prefix(3).enumerated()), id: \.offset) { _, desk in
                DeskRow(desk: desk, showsActivity: false)
            }
            Spacer(minLength: 0)
        }
        .widgetURL(
            snapshot.desks.first(where: { $0.needsYou == true })?.sessionId.flatMap(KaishaURL.focus)
                ?? URL(string: "kaisha://open"))
    }
}

/// Medium: six desks plus the two limit bars.
struct MediumOfficeView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                WidgetHeader(snapshot: snapshot)
                ForEach(Array(snapshot.desks.prefix(6).enumerated()), id: \.offset) { _, desk in DeskRow(desk: desk) }
                if snapshot.desks.isEmpty { Text("No one's at work yet").font(.caption).foregroundStyle(.secondary) }
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 6) {
                needsYouBadge
                limits
                Spacer(minLength: 0)
            }
            .frame(width: 100)
        }
    }

    @ViewBuilder private var limits: some View {
        if snapshot.usage?.fiveHourPct == nil, snapshot.usage?.sevenDayPct == nil {
            LimitsUnavailableNote()
        } else {
            WidgetLimitBar(title: "5-hour", percent: snapshot.usage?.fiveHourPct)
            WidgetLimitBar(title: "Weekly", percent: snapshot.usage?.sevenDayPct)
        }
    }

    private var needsYouBadge: some View {
        HStack(spacing: 3) {
            Image(systemName: "seal.fill").foregroundStyle(snapshot.needsYou > 0 ? WidgetStyle.accent : .secondary)
            Text("\(snapshot.needsYou) need you").font(.caption2.weight(.semibold))
        }
    }
}

/// Large: the office (every desk, state-colored) plus the time card and today's cost.
struct LargeOfficeView: View {
    let snapshot: WidgetSnapshot

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 3)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            WidgetHeader(snapshot: snapshot)
            if snapshot.desks.isEmpty {
                Text("No one's at work yet").font(.callout).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                ForEach(Array(snapshot.desks.prefix(12).enumerated()), id: \.offset) { _, desk in deskTile(desk) }
            }
            Spacer(minLength: 0)
            Divider()
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Time card").font(.caption2.weight(.semibold))
                    if snapshot.usage?.fiveHourPct == nil, snapshot.usage?.sevenDayPct == nil {
                        LimitsUnavailableNote()
                    } else {
                        WidgetLimitBar(title: "5-hour", percent: snapshot.usage?.fiveHourPct)
                        WidgetLimitBar(title: "Weekly", percent: snapshot.usage?.sevenDayPct)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Today").font(.caption2).foregroundStyle(.secondary)
                    Text(snapshot.usage?.todayCostUSD.map(ExpenseSlip.money) ?? "—")
                        .font(.callout.monospacedDigit().weight(.semibold))
                    Text(snapshot.usage?.todayTokens.map { "\(ExpenseSlip.tokens($0)) tokens" } ?? "")
                        .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                    Text("API-equivalent estimate").font(.system(size: 9)).foregroundStyle(.secondary)
                }
                .frame(width: 110, alignment: .leading)
            }
        }
    }

    private func deskTile(_ desk: WidgetSnapshot.Desk) -> some View {
        let color = WidgetStyle.color(desk.activityCode)
        let tile = VStack(alignment: .leading, spacing: 2) {
            Image(systemName: WidgetStyle.symbol(desk.activityCode)).foregroundStyle(color).font(.caption)
            Text(desk.label).font(.caption2.weight(desk.needsYou == true ? .semibold : .regular)).lineLimit(1)
                .foregroundStyle(.primary)
            Text(desk.since, style: .relative).font(.system(size: 9).monospacedDigit()).foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 5).fill(color.opacity(desk.needsYou == true ? 0.18 : 0.08)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(desk.label), \(desk.activityLabel ?? desk.activityCode)")
        return Group {
            if let id = desk.sessionId, let url = KaishaURL.focus(id) {
                Link(destination: url) { tile }.tint(.primary)
            } else {
                tile
            }
        }
    }
}
