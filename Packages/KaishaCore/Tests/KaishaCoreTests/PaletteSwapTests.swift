import Foundation
import Testing

@testable import KaishaCore

@Suite("Palette swap")
struct PaletteSwapTests {
    static func repoMap() throws -> PaletteSwap {
        try PaletteSwap(json: Data(contentsOf: Repo.url("App/Resources/Sprites/palette-swap.json")))
    }

    /// `swap-*` entries of the art palette, in file order.
    static func paletteSwapSlots() throws -> [RGBColor] {
        let text = try String(contentsOf: Repo.url("docs/art/kaisha-palette.gpl"), encoding: .utf8)
        return text.split(separator: "\n").compactMap { line -> RGBColor? in
            let parts = line.split(whereSeparator: \.isWhitespace)
            guard parts.count == 4, parts[3].hasPrefix("swap-"),
                let red = UInt8(parts[0]), let green = UInt8(parts[1]), let blue = UInt8(parts[2])
            else { return nil }
            return RGBColor(red: red, green: green, blue: blue)
        }
    }

    @Test("the repository map is valid and its keys are the palette's swap slots")
    func repositoryMap() throws {
        let map = try Self.repoMap()
        #expect(map.keys.count == 8)
        #expect(map.keys == (try Self.paletteSwapSlots()))
        #expect(map.regions[.tie]?.choose == .project)
        #expect(map.regions[.hair]?.choose == .session)
        #expect(map.regions[.suit]?.choose == .session)
    }

    @Test("sessions in one project share a tie; hair and suit vary by session")
    func selection() throws {
        let map = try Self.repoMap()
        let sessions = (0..<200).map { "session-\($0)" }
        let ties = Set(sessions.map { map.variant(.tie, project: "kaisha", session: $0)?.name })
        #expect(ties.count == 1)
        let hair = Set(sessions.compactMap { map.variant(.hair, project: "kaisha", session: $0)?.name })
        let suits = Set(sessions.compactMap { map.variant(.suit, project: "kaisha", session: $0)?.name })
        #expect(hair.count == map.regions[.hair]?.variants.count)
        #expect(suits.count == map.regions[.suit]?.variants.count)
        let projectTies = Set((0..<100).compactMap { map.variant(.tie, project: "repo-\($0)", session: "s")?.name })
        #expect(projectTies.count == map.regions[.tie]?.variants.count)
    }

    @Test("choices are stable across launches")
    func stable() throws {
        #expect(StableHash.fnv1a("") == 0xcbf2_9ce4_8422_2325)
        #expect(StableHash.fnv1a("a") == 0xaf63_dc4c_8601_ec8c)
        let map = try Self.repoMap()
        let first = map.targets(project: "kaisha", session: "abc")
        #expect(first.count == 8)
        #expect(map.targets(project: "kaisha", session: "abc") == first)
    }

    @Test(
        "rejects maps that break the spec",
        arguments: [
            ("no hair", PaletteSwap.Problem.missingRegion(.hair)),
            ("two hair keys", .keyCount(.hair)),
            ("no suit variants", .noVariants(.suit)),
            ("short tie variant", .shadeCount(.tie, variant: "x")),
            ("tie shares a suit key", .sharedKey(RGBColor(red: 0x1F, green: 0x27, blue: 0x40))),
        ])
    func rejects(change: String, problem: PaletteSwap.Problem) {
        var regions = ["hair": Self.hair, "suit": Self.suit, "tie": Self.tie]
        switch change {
        case "no hair": regions["hair"] = nil
        case "two hair keys": regions["hair"] = Self.hairTwoKeys
        case "no suit variants": regions["suit"] = Self.suitNoVariants
        case "short tie variant": regions["tie"] = Self.tieShortVariant
        default: regions["tie"] = Self.tieSharingSuit
        }
        let body = regions.sorted { $0.key < $1.key }.map { "\"\($0.key)\":\($0.value)" }.joined(separator: ",")
        #expect(throws: problem) { try PaletteSwap(json: Data("{\"regions\":{\(body)}}".utf8)) }
    }

    @Test("rejects colors that aren't #RRGGBB")
    func badHex() {
        let json = ##"{"regions":{"hair":{"keys":["brown","#000001","#000002"],"choose":"session","variants":[]}}}"##
        #expect(throws: DecodingError.self) { try PaletteSwap(json: Data(json.utf8)) }
    }

    @Test(
        "hex parsing",
        arguments: [
            ("#3A2C25", RGBColor(red: 0x3A, green: 0x2C, blue: 0x25)),
            ("#ffffff", RGBColor(red: 255, green: 255, blue: 255)),
            ("3A2C25", nil), ("#FFF", nil), ("#GG0000", nil), ("#3A2C255", nil),
        ] as [(String, RGBColor?)])
    func hex(text: String, expected: RGBColor?) {
        #expect(RGBColor(hex: text) == expected)
        if let expected { #expect(RGBColor(hex: expected.hex) == expected) }
    }

    static let hair =
        ##"{"keys":["#3A2C25","#574236","#75594A"],"choose":"session","variants":[{"name":"a","colors":["#000001","#000002","#000003"]}]}"##
    static let hairTwoKeys =
        ##"{"keys":["#3A2C25","#574236"],"choose":"session","variants":[{"name":"a","colors":["#000001","#000002"]}]}"##
    static let suit =
        ##"{"keys":["#1F2740","#2E3A59","#46598A"],"choose":"session","variants":[{"name":"a","colors":["#000001","#000002","#000003"]}]}"##
    static let suitNoVariants = ##"{"keys":["#1F2740","#2E3A59","#46598A"],"choose":"session","variants":[]}"##
    static let tie =
        ##"{"keys":["#4B5BB8","#36428A"],"choose":"project","variants":[{"name":"a","colors":["#000001","#000002"]}]}"##
    static let tieShortVariant =
        ##"{"keys":["#4B5BB8","#36428A"],"choose":"project","variants":[{"name":"x","colors":["#000001"]}]}"##
    static let tieSharingSuit =
        ##"{"keys":["#4B5BB8","#1F2740"],"choose":"project","variants":[{"name":"a","colors":["#000001","#000002"]}]}"##
}
