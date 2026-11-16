import KaishaCore
import SwiftUI

/// SF Symbol + color for each activity (design profile "Status → color + glyph").
/// Color is never the only signal: every state also has a glyph and a text label.
enum ActivityStyle {
    static func symbol(for activity: Activity) -> String {
        switch activity {
        case .needsPermission: "seal.fill"
        case .needsAnswer: "hand.raised.fill"
        case .error: "exclamationmark.triangle.fill"
        case .rateLimited: "clock.badge.exclamationmark"
        case .waitingOnPR: "tray.full.fill"
        case .coding: "keyboard"
        case .running: "printer.fill"
        case .reading: "books.vertical.fill"
        case .delegating: "person.2.fill"
        case .compacting: "doc.badge.ellipsis"
        case .thinking: "ellipsis.bubble"
        case .done: "checkmark.circle.fill"
        case .idle: "cup.and.saucer.fill"
        case .napping: "zzz"
        case .arriving: "figure.walk.arrival"
        case .leaving: "figure.walk.departure"
        case .unknown: "questionmark.circle"
        }
    }

    static func color(for activity: Activity) -> Color {
        switch activity {
        case .needsPermission, .needsAnswer, .error: Theme.accent
        case .rateLimited, .waitingOnPR: Theme.warning
        case .coding, .running, .reading, .delegating, .compacting: Theme.glow
        case .done: Theme.done
        case .thinking, .idle, .napping, .arriving, .leaving, .unknown: Theme.textMuted
        }
    }
}
