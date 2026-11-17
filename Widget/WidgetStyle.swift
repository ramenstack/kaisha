import KaishaCore
import SwiftUI

/// Design-profile colors for the widget (it can't share the app target's `Theme`).
enum WidgetStyle {
    static let accent = Color(red: 0.784, green: 0.216, blue: 0.176)  // hanko red #C8372D
    static let warning = Color(red: 0.878, green: 0.627, blue: 0.188)  // #E0A030
    static let done = Color(red: 0.298, green: 0.686, blue: 0.416)  // #4CAF6A
    static let glow = Color(red: 0.373, green: 0.816, blue: 0.878)  // #5FD0E0

    static func symbol(_ code: String) -> String {
        switch code {
        case "needsPermission": "seal.fill"
        case "needsAnswer": "hand.raised.fill"
        case "error": "exclamationmark.triangle.fill"
        case "rateLimited": "clock.badge.exclamationmark"
        case "waitingOnPR": "tray.full.fill"
        case "coding": "keyboard"
        case "running": "printer.fill"
        case "reading": "books.vertical.fill"
        case "delegating": "person.2.fill"
        case "compacting": "doc.badge.ellipsis"
        case "thinking": "ellipsis.bubble"
        case "done": "checkmark.circle.fill"
        case "napping": "zzz"
        case "arriving", "leaving": "figure.walk"
        default: "cup.and.saucer.fill"
        }
    }

    static func color(_ code: String) -> Color {
        switch code {
        case "needsPermission", "needsAnswer", "error": accent
        case "rateLimited", "waitingOnPR": warning
        case "coding", "running", "reading", "delegating", "compacting": glow
        case "done": done
        default: .secondary
        }
    }
}

/// One desk: glyph + name (+ activity). Tapping focuses that session.
struct DeskRow: View {
    let desk: WidgetSnapshot.Desk
    var showsActivity = true

    var body: some View {
        let needsYou = desk.needsYou ?? false
        let row = HStack(spacing: 5) {
            Image(systemName: WidgetStyle.symbol(desk.activityCode))
                .foregroundStyle(WidgetStyle.color(desk.activityCode))
                .frame(width: 14)
            Text(desk.label).fontWeight(needsYou ? .semibold : .regular).lineLimit(1).foregroundStyle(.primary)
            if showsActivity {
                Spacer(minLength: 2)
                Text(desk.activityLabel ?? desk.activityCode).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .font(.caption2)
        // VoiceOver: "<name>, <activity>" — not the glyph's symbol name.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(desk.label), \(desk.activityLabel ?? desk.activityCode)")
        if let id = desk.sessionId, let url = KaishaURL.focus(id) {
            Link(destination: url) { row }.tint(.primary)
        } else {
            row
        }
    }
}

/// Shown instead of empty bars when no plan limits arrived (they need Enhanced Mode).
struct LimitsUnavailableNote: View {
    var body: some View {
        Text("Plan limits need Enhanced Mode").font(.caption2).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A slim limit bar with its percentage.
struct WidgetLimitBar: View {
    let title: String
    let percent: Double?

    var body: some View {
        let value = min(100, max(0, percent ?? 0))
        let color = value >= 95 ? WidgetStyle.accent : value >= 80 ? WidgetStyle.warning : WidgetStyle.done
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Text(percent.map { "\(Int($0.rounded()))%" } ?? "—").font(.caption2.monospacedDigit().weight(.semibold))
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule().fill(color).frame(width: max(2, geometry.size.width * value / 100))
                }
            }
            .frame(height: 4)
        }
    }
}

/// "as of HH:mm" header used by every size.
struct WidgetHeader: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        HStack(spacing: 4) {
            Text("会社").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            Spacer()
            Text("as of ").font(.caption2).foregroundStyle(.secondary)
                + Text(snapshot.generatedAt, style: .time).font(.caption2).foregroundStyle(.secondary)
        }
    }
}
