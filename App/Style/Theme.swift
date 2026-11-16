import AppKit
import SwiftUI

/// Design tokens from `.claude/design-profile.md` (provisional until Claude Design tokens land).
enum Theme {
    static let surface = Color.dynamic(light: 0xF3EAD8, dark: 0x2B2622)
    static let surfaceRaised = Color.dynamic(light: 0xFBF6EC, dark: 0x3A332D)
    static let textPrimary = Color.dynamic(light: 0x2B2622, dark: 0xF3EAD8)
    static let textMuted = Color.dynamic(light: 0x7A6E62, dark: 0xB3A796)
    static let border = Color.dynamic(light: 0xD8CBB3, dark: 0x4A4139)
    static let accent = Color.dynamic(light: 0xC8372D, dark: 0xE0574C)
    static let warning = Color.dynamic(light: 0xE0A030, dark: 0xF0B848)
    static let done = Color.dynamic(light: 0x4CAF6A, dark: 0x62C47F)
    static let glow = Color(hex: 0x5FD0E0)
    static let sakura = Color(hex: 0xF2A7B8)
}

extension Color {
    init(hex: UInt32) {
        self.init(nsColor: NSColor(hex: hex))
    }

    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(
            nsColor: NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(hex: dark) : NSColor(hex: light)
            })
    }
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha)
    }
}
