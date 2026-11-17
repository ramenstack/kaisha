import Foundation

/// The city outside the office windows (art guide §3.2: day / dusk / night window art).
public enum SkyPhase: String, Sendable, CaseIterable {
    case day, dusk, night
}

/// The skyline seen through the office windows: which sky the local clock calls for, and a
/// deterministic city of towers with lit windows. No location access — the schedule is fixed
/// local hours, with dawn sharing the dusk sky.
public struct Skyline: Sendable, Equatable {
    public struct Building: Sendable, Equatable {
        /// Left edge and size in pixels; `near` towers are drawn in front of far ones.
        public var x: Int
        public var width: Int
        public var height: Int
        public var near: Bool
    }

    public struct Point: Sendable, Equatable, Hashable {
        public var x: Int
        public var y: Int
    }

    /// Local hours at which the sky changes: night → dawn (dusk sky) → day → dusk → night.
    public static let schedule: [(hour: Int, phase: SkyPhase)] = [(5, .dusk), (7, .day), (17, .dusk), (19, .night)]

    public static func phase(at date: Date, calendar: Calendar = .current) -> SkyPhase {
        let hour = calendar.component(.hour, from: date)
        return schedule.last(where: { $0.hour <= hour })?.phase ?? .night
    }

    /// When the sky next changes (DST-safe: the next wall-clock boundary in `calendar`).
    public static func nextChange(after date: Date, calendar: Calendar = .current) -> Date {
        let candidates = schedule.compactMap { entry in
            calendar.nextDate(
                after: date, matching: DateComponents(hour: entry.hour, minute: 0, second: 0),
                matchingPolicy: .nextTime)
        }
        return candidates.min() ?? date.addingTimeInterval(3_600)
    }

    /// Share of office windows lit in the towers.
    public static func litShare(_ phase: SkyPhase) -> Double {
        switch phase {
        case .day: 0
        case .dusk: 0.3
        case .night: 0.55
        }
    }

    public let width: Int
    public let height: Int
    public let buildings: [Building]
    private let seed: UInt64

    /// A city `width` pixels wide whose tallest tower fits in `height`; same seed, same city.
    public init(width: Int, height: Int, seed: UInt64 = 0x4B41_4953_4841) {
        self.width = max(1, width)
        self.height = max(8, height)
        self.seed = seed
        var random = SplitMix(seed: seed)
        var towers: [Building] = []
        for near in [false, true] {
            var x = -random.next(in: 0...4)
            while x < self.width {
                let towerWidth = near ? random.next(in: 5...9) : random.next(in: 6...12)
                let low = near ? self.height / 5 : self.height * 2 / 5
                let high = near ? self.height / 2 : self.height * 7 / 8
                towers.append(
                    Building(x: x, width: towerWidth, height: random.next(in: low...max(low, high)), near: near))
                x += towerWidth + (near ? random.next(in: 1...4) : random.next(in: 0...2))
            }
        }
        buildings = towers
    }

    /// Window cells of a tower, relative to its bottom-left corner (1 px every 3 px, inset).
    public func windows(of building: Building) -> [Point] {
        guard building.width >= 4, building.height >= 6 else { return [] }
        var cells: [Point] = []
        for y in stride(from: 3, to: building.height - 2, by: 3) {
            for x in stride(from: 2, to: building.width - 1, by: 3) {
                cells.append(Point(x: x, y: y))
            }
        }
        return cells
    }

    /// The window cells lit for `phase`; the same cells stay lit as night deepens.
    public func litWindows(of building: Building, phase: SkyPhase) -> [Point] {
        let share = Self.litShare(phase)
        guard share > 0 else { return [] }
        return windows(of: building).filter { cell in
            let key = "\(seed):\(building.x):\(building.near):\(cell.x):\(cell.y)"
            return Double(StableHash.fnv1a(key) % 1_000) / 1_000 < share
        }
    }
}

/// Small deterministic generator (SplitMix64) so the city is identical on every launch.
struct SplitMix {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }

    mutating func next(in range: ClosedRange<Int>) -> Int {
        range.lowerBound + Int(next() % UInt64(range.count))
    }
}
