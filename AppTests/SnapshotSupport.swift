import AppKit
import SpriteKit
import SwiftUI
import XCTest

@testable import Kaisha

/// Snapshot testing for Kaisha's surfaces (Phase 1.1). Each view renders light and dark through
/// an offscreen window (as the Debug gallery does, so AppKit-backed controls draw too) and is
/// compared with `__Snapshots__/macos-<major>/<name>-<appearance>.png`.
///
/// - Record: `TEST_RUNNER_KAISHA_RECORD_SNAPSHOTS=1 xcodebuild test …` writes the references.
/// - References are per macOS major version, because text rendering differs between releases.
///   On a version without references (e.g. a CI runner) the render is still checked (right size,
///   not blank) and the comparison is skipped with a note.
/// - Renders are sRGB whatever the main display is (a Display P3 screen, an external monitor or a
///   CI runner's virtual display), so one set of references fits every Mac on that version.
@MainActor
enum Snapshot {
    static let record = ProcessInfo.processInfo.environment["KAISHA_RECORD_SNAPSHOTS"] == "1"
    static let major = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
    /// Share of pixels allowed to differ by more than `channelTolerance` (anti-aliasing noise).
    static let allowedDifference = 0.005
    static let channelTolerance = 24

    static var directory: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appending(path: "__Snapshots__/macos-\(major)", directoryHint: .isDirectory)
    }

    static func assert<Content: View>(
        _ name: String, size: CGSize, file: StaticString = #filePath, line: UInt = #line,
        @ViewBuilder _ view: () -> Content
    ) async throws {
        let content = AnyView(view())
        var missing: [String] = []
        for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let rep = try await render(content, size: size, appearance: appearance)
            if try !check(rep, named: "\(name)-\(suffix)", size: size, file: file, line: line) {
                missing.append("\(name)-\(suffix)")
            }
        }
        if !missing.isEmpty {
            throw XCTSkip("Rendered fine; no macOS \(major) reference for \(missing.joined(separator: ", ")).")
        }
    }

    /// The office scene as SpriteKit draws it (1 point = 1 pixel).
    static func assertScene(
        _ name: String, scene: SKScene, file: StaticString = #filePath, line: UInt = #line
    )
        async throws
    {
        let view = SKView(frame: CGRect(origin: .zero, size: scene.size))
        let window = offscreenWindow(size: scene.size, appearance: .aqua)
        window.contentView = view
        view.presentScene(scene)
        try await Task.sleep(for: .milliseconds(500))
        let texture = try XCTUnwrap(view.texture(from: scene, crop: scene.frame), "SpriteKit didn't render")
        let rep = NSBitmapImageRep(cgImage: texture.cgImage())
        window.orderOut(nil)
        if try !check(rep, named: name, size: scene.size, file: file, line: line) {
            throw XCTSkip("Rendered fine; no macOS \(major) reference for \(name).")
        }
    }

    private static func offscreenWindow(size: CGSize, appearance: NSAppearance.Name) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(origin: CGPoint(x: -20_000, y: -20_000), size: size), styleMask: [.borderless],
            backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: appearance)
        window.orderFrontRegardless()
        return window
    }

    private static func render(
        _ view: AnyView, size: CGSize, appearance: NSAppearance.Name
    ) async throws
        -> NSBitmapImageRep
    {
        let window = offscreenWindow(size: size, appearance: appearance)
        let host = NSHostingView(
            rootView: view.frame(width: size.width, height: size.height, alignment: .topLeading)
                .background(Theme.surface))
        host.sizingOptions = []  // keep the requested size; don't grow to the content's ideal size
        host.frame = NSRect(origin: .zero, size: size)
        window.contentView = host
        try await Task.sleep(for: .milliseconds(400))
        host.layoutSubtreeIfNeeded()
        let rep = try sRGBBitmap(size: size)
        host.cacheDisplay(in: host.bounds, to: rep)
        window.orderOut(nil)
        return rep
    }

    /// An empty sRGB bitmap, 1 pixel per point. `bitmapImageRepForCachingDisplay` would use the
    /// display's colour space instead, so the same view gave different pixels on a Display P3
    /// screen and on an external monitor.
    private static func sRGBBitmap(size: CGSize) throws -> NSBitmapImageRep {
        let rep = try XCTUnwrap(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
            )?.retagging(with: .sRGB), "couldn't make an sRGB bitmap")
        rep.size = size
        return rep
    }

    /// Checks one render; false when there's no reference to compare with on this macOS version.
    private static func check(
        _ rep: NSBitmapImageRep, named name: String, size: CGSize, file: StaticString, line: UInt
    ) throws -> Bool {
        XCTAssertEqual(
            CGSize(width: rep.size.width, height: rep.size.height), size, "\(name): wrong size", file: file, line: line)
        XCTAssertGreaterThan(distinctColors(rep), 3, "\(name) rendered blank", file: file, line: line)
        let url = directory.appending(path: "\(name).png")
        if record {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: url, options: .atomic)
            return true
        }
        guard let data = try? Data(contentsOf: url), let reference = NSBitmapImageRep(data: data) else {
            return false
        }
        let difference = Self.difference(rep, reference)
        if difference > allowedDifference {
            let actual = FileManager.default.temporaryDirectory.appending(path: "kaisha-snapshot-\(name).png")
            try? rep.representation(using: .png, properties: [:])?.write(to: actual)
            XCTFail(
                "\(name): \(String(format: "%.2f", difference * 100))% of pixels differ (allowed "
                    + "\(allowedDifference * 100)%). Actual: \(actual.path)", file: file, line: line)
        }
        return true
    }

    /// Share of pixels whose color differs by more than `channelTolerance` in any channel.
    static func difference(_ lhs: NSBitmapImageRep, _ rhs: NSBitmapImageRep) -> Double {
        guard lhs.pixelsWide == rhs.pixelsWide, lhs.pixelsHigh == rhs.pixelsHigh else { return 1 }
        var differing = 0
        for y in 0..<lhs.pixelsHigh {
            for x in 0..<lhs.pixelsWide {
                guard let a = lhs.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                    let b = rhs.colorAt(x: x, y: y)?.usingColorSpace(.sRGB)
                else { continue }
                let delta = max(
                    abs(a.redComponent - b.redComponent), abs(a.greenComponent - b.greenComponent),
                    abs(a.blueComponent - b.blueComponent), abs(a.alphaComponent - b.alphaComponent))
                if delta * 255 > CGFloat(channelTolerance) { differing += 1 }
            }
        }
        return Double(differing) / Double(max(1, lhs.pixelsWide * lhs.pixelsHigh))
    }

    private static func distinctColors(_ rep: NSBitmapImageRep) -> Int {
        var colors = Set<UInt32>()
        let stepX = max(1, rep.pixelsWide / 40)
        let stepY = max(1, rep.pixelsHigh / 40)
        for y in stride(from: 0, to: rep.pixelsHigh, by: stepY) {
            for x in stride(from: 0, to: rep.pixelsWide, by: stepX) {
                guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                colors.insert(
                    UInt32(color.redComponent * 255) << 16 | UInt32(color.greenComponent * 255) << 8
                        | UInt32(color.blueComponent * 255))
                if colors.count > 3 { return colors.count }
            }
        }
        return colors.count
    }
}
