import AppKit
import KaishaCore
import SpriteKit

/// Draws the city seen through the office windows for a sky phase: placeholder art until the
/// `tile_window_*_{day,dusk,night}` tiles exist (art guide §3.2). Each window gets its own
/// texture cut from one continuous panorama, so towers line up across windows and the horizon
/// stays level however the wall is skewed.
@MainActor
enum SkylineArt {
    struct Colors {
        var skyTop: UInt32
        var skyBottom: UInt32
        var far: UInt32
        var near: UInt32
        var glass: UInt32
        var lit: UInt32
    }

    static func colors(_ phase: SkyPhase) -> Colors {
        switch phase {
        case .day:
            Colors(skyTop: 0x8EC5EC, skyBottom: 0xCFE6F5, far: 0xB4C3D3, near: 0x93A3B8, glass: 0xD8E6F0, lit: 0xD8E6F0)
        case .dusk:
            Colors(skyTop: 0x6A5A8C, skyBottom: 0xE89A6A, far: 0x5E5470, near: 0x433C55, glass: 0x6C6380, lit: 0xF3DFA0)
        case .night:
            Colors(skyTop: 0x0F1220, skyBottom: 0x1C2138, far: 0x343B5C, near: 0x282D47, glass: 0x3C4466, lit: 0xF3DFA0)
        }
    }

    /// The part of the panorama that starts `xOffset` pixels from its left edge, `size` big.
    static func texture(phase: SkyPhase, city: Skyline, xOffset: Int, size: CGSize) -> SKTexture? {
        let width = max(1, Int(size.width.rounded(.up)))
        let height = max(1, Int(size.height.rounded(.up)))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.setShouldAntialias(false)
        let palette = colors(phase)
        func fill(_ hex: UInt32, _ rect: CGRect) {
            context.setFillColor(NSColor(hex: hex).cgColor)
            context.fill(rect)
        }

        // Sky in four flat bands (pixel art: no smooth gradients), bottom to top.
        let bottom = NSColor(hex: palette.skyBottom)
        let top = NSColor(hex: palette.skyTop)
        let band = CGFloat(height) / 4
        for index in 0..<4 {
            let color = bottom.blended(withFraction: CGFloat(index) / 3, of: top) ?? bottom
            context.setFillColor(color.cgColor)
            context.fill(CGRect(x: 0, y: CGFloat(index) * band, width: CGFloat(width), height: band.rounded(.up)))
        }
        if phase == .night {
            let moon = CGPoint(x: city.width * 2 / 3 - xOffset, y: height - 12)
            fill(0xF3EAD8, CGRect(x: moon.x, y: moon.y, width: 4, height: 4))
            fill(palette.skyTop, CGRect(x: moon.x + 2, y: moon.y + 2, width: 2, height: 2))
        }

        // Towers sit on the window's bottom edge; the city is `city.height` tall.
        for building in city.buildings {
            let x = building.x - xOffset
            guard x + building.width > 0, x < width else { continue }
            fill(
                building.near ? palette.near : palette.far,
                CGRect(x: x, y: 0, width: building.width, height: building.height))
            for cell in city.windows(of: building) {
                fill(palette.glass, CGRect(x: x + cell.x, y: cell.y, width: 1, height: 1))
            }
            for cell in city.litWindows(of: building, phase: phase) {
                fill(palette.lit, CGRect(x: x + cell.x, y: cell.y, width: 1, height: 1))
            }
        }

        guard let image = context.makeImage() else { return nil }
        let texture = SKTexture(cgImage: image)
        texture.filteringMode = .nearest
        return texture
    }
}
