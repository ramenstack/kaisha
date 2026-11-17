import Foundation

/// An sRGB color from the art palette, written `#RRGGBB`.
public struct RGBColor: Sendable, Hashable, Decodable, CustomStringConvertible {
    public var red: UInt8
    public var green: UInt8
    public var blue: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public init?(hex: String) {
        guard hex.count == 7, hex.first == "#", let value = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        self.init(red: UInt8(value >> 16 & 0xFF), green: UInt8(value >> 8 & 0xFF), blue: UInt8(value & 0xFF))
    }

    public init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let color = RGBColor(hex: text) else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "\(text) is not a #RRGGBB color"))
        }
        self = color
    }

    public var hex: String { String(format: "#%02X%02X%02X", red, green, blue) }
    public var description: String { hex }

    /// 0…1 channels, for shaders and `NSColor`.
    public var unit: SIMD3<Float> { SIMD3(Float(red), Float(green), Float(blue)) / 255 }
}

/// The code-owned palette-swap map (`App/Resources/Sprites/palette-swap.json`, art guide §1.1).
/// Character sprites paint hair, suit and tie only with the key colors; the office shader swaps
/// each key for the matching shade of one variant — hair and suit per session, tie per project,
/// so every session in a repo wears the same tie.
public struct PaletteSwap: Sendable, Equatable {
    public enum Region: String, Sendable, CaseIterable, Decodable {
        case hair, suit, tie

        /// Shades each region reserves in the palette (dark → light; the tie: base, shade).
        public var shades: Int { self == .tie ? 2 : 3 }
    }

    public enum Basis: String, Sendable, Decodable {
        case session, project
    }

    public struct Variant: Sendable, Equatable, Decodable {
        public var name: String
        public var colors: [RGBColor]
    }

    public struct RegionMap: Sendable, Equatable, Decodable {
        public var keys: [RGBColor]
        public var choose: Basis
        public var variants: [Variant]
    }

    public enum Problem: Error, Equatable, CustomStringConvertible {
        case missingRegion(Region)
        case keyCount(Region)
        case noVariants(Region)
        case shadeCount(Region, variant: String)
        case sharedKey(RGBColor)

        public var description: String {
            switch self {
            case .missingRegion(let region): "palette-swap.json has no \(region.rawValue) region"
            case .keyCount(let region): "\(region.rawValue) needs exactly \(region.shades) keys"
            case .noVariants(let region): "\(region.rawValue) needs at least one variant"
            case .shadeCount(let region, let variant):
                "\(region.rawValue) variant \(variant) needs \(region.shades) colors"
            case .sharedKey(let color): "key \(color.hex) is used by more than one region"
            }
        }
    }

    public let regions: [Region: RegionMap]

    public init(regions: [Region: RegionMap]) throws {
        var seen = Set<RGBColor>()
        for region in Region.allCases {
            guard let map = regions[region] else { throw Problem.missingRegion(region) }
            guard map.keys.count == region.shades else { throw Problem.keyCount(region) }
            guard !map.variants.isEmpty else { throw Problem.noVariants(region) }
            if let bad = map.variants.first(where: { $0.colors.count != region.shades }) {
                throw Problem.shadeCount(region, variant: bad.name)
            }
            for key in map.keys where !seen.insert(key).inserted {
                throw Problem.sharedKey(key)
            }
        }
        self.regions = regions
    }

    /// Decodes and validates the JSON map. Unknown fields and regions are ignored.
    public init(json: Data) throws {
        struct File: Decodable { var regions: [String: RegionMap] }
        let file = try JSONDecoder().decode(File.self, from: json)
        var regions: [Region: RegionMap] = [:]
        for (name, map) in file.regions {
            if let region = Region(rawValue: name) { regions[region] = map }
        }
        try self.init(regions: regions)
    }

    /// Every key color, in a fixed order: hair, suit, tie (each in key order).
    public var keys: [RGBColor] {
        Region.allCases.flatMap { regions[$0]?.keys ?? [] }
    }

    /// The variant a session wears for one region.
    public func variant(_ region: Region, project: String, session: String) -> Variant? {
        guard let map = regions[region], !map.variants.isEmpty else { return nil }
        let basis = map.choose == .project ? project : session
        let index = StableHash.fnv1a("\(region.rawValue):\(basis)") % UInt64(map.variants.count)
        return map.variants[Int(index)]
    }

    /// Replacement colors in the same order as `keys`.
    public func targets(project: String, session: String) -> [RGBColor] {
        Region.allCases.flatMap { region -> [RGBColor] in
            guard let map = regions[region] else { return [] }
            return variant(region, project: project, session: session)?.colors ?? map.keys
        }
    }
}
