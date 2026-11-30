import CoreGraphics
import Foundation

/// One walk along the aisles at a steady pace, in grid coordinates: where the walker is at any
/// moment, so the scene can move it frame by frame and check a new walk against the others.
struct Walk {
    /// Tiles per second (about 54 pt/s on screen).
    static let speed: CGFloat = 1.5

    let points: [CGPoint]
    let start: TimeInterval
    /// Distance walked at each point.
    private let distances: [CGFloat]

    init(points: [CGPoint], start: TimeInterval) {
        self.points = points.isEmpty ? [.zero] : points
        self.start = start
        var walked: CGFloat = 0
        var distances: [CGFloat] = [0]
        for (from, to) in zip(self.points, self.points.dropFirst()) {
            walked += hypot(to.x - from.x, to.y - from.y)
            distances.append(walked)
        }
        self.distances = distances
    }

    var length: CGFloat { distances.last ?? 0 }
    var end: TimeInterval { start + TimeInterval(length / Self.speed) }
    var destination: CGPoint { points[points.count - 1] }

    /// Where the walker is at `time` (at the start before it, at the end after it).
    func point(at time: TimeInterval) -> CGPoint {
        let walked = min(max(CGFloat(time - start) * Self.speed, 0), length)
        guard let index = distances.lastIndex(where: { $0 <= walked }), index < points.count - 1 else {
            return destination
        }
        let span = distances[index + 1] - distances[index]
        let fraction = span > 0 ? (walked - distances[index]) / span : 0
        let from = points[index]
        let to = points[index + 1]
        return CGPoint(x: from.x + (to.x - from.x) * fraction, y: from.y + (to.y - from.y) * fraction)
    }

    /// The direction of the leg being walked at `time` (grid delta).
    func heading(at time: TimeInterval) -> CGVector {
        let walked = min(max(CGFloat(time - start) * Self.speed, 0), length)
        let index = min(distances.lastIndex(where: { $0 <= walked }) ?? 0, points.count - 2)
        guard index >= 0, index + 1 < points.count else { return .zero }
        return CGVector(dx: points[index + 1].x - points[index].x, dy: points[index + 1].y - points[index].y)
    }
}

/// The aisle network (`OfficeLayout.aisleLinks`) and shortest routes over it.
enum Aisles {
    /// How close a walk may come to anyone at a seat or stand spot (two 0.15-tile shadows).
    static let spotClearance: CGFloat = 0.32
    /// How close a walk may come to a desk or prop.
    static let furnitureClearance: CGFloat = 0.17

    static let nodes: [CGPoint] = {
        var nodes: [CGPoint] = []
        for (first, second) in OfficeLayout.aisleLinks {
            if !nodes.contains(first) { nodes.append(first) }
            if !nodes.contains(second) { nodes.append(second) }
        }
        return nodes
    }()

    private static let neighbours: [[Int]] = {
        var neighbours = Array(repeating: [Int](), count: nodes.count)
        for (first, second) in OfficeLayout.aisleLinks {
            guard let a = nodes.firstIndex(of: first), let b = nodes.firstIndex(of: second) else { continue }
            neighbours[a].append(b)
            neighbours[b].append(a)
        }
        return neighbours
    }()

    /// From one spot to another: out to its aisle point, the shortest way along the aisles, in.
    static func route(from start: FloorSpot, to end: FloorSpot) -> [CGPoint] {
        guard start.point != end.point else { return [start.point] }
        guard let a = nodes.firstIndex(of: start.aisle), let b = nodes.firstIndex(of: end.aisle) else {
            return [start.point, end.point]
        }
        let path = shortestPath(from: a, to: b)
        guard !path.isEmpty else { return [start.point, end.point] }
        let points: [CGPoint] = [start.point] + path.map { nodes[$0] } + [end.point]
        var route: [CGPoint] = []
        for point in points where route.last != point { route.append(point) }
        return route
    }

    /// Dijkstra over the aisle nodes (a few dozen, so a linear scan for the next node is fine).
    /// Empty when `end` can't be reached.
    private static func shortestPath(from start: Int, to end: Int) -> [Int] {
        var distance = Array(repeating: CGFloat.infinity, count: nodes.count)
        var previous = Array(repeating: -1, count: nodes.count)
        var done = Array(repeating: false, count: nodes.count)
        distance[start] = 0
        while let current = distance.indices.filter({ !done[$0] && distance[$0] < .infinity })
            .min(by: { distance[$0] < distance[$1] })
        {
            if current == end { break }
            done[current] = true
            for next in neighbours[current] where !done[next] {
                let step = hypot(nodes[next].x - nodes[current].x, nodes[next].y - nodes[current].y)
                if distance[current] + step < distance[next] {
                    distance[next] = distance[current] + step
                    previous[next] = current
                }
            }
        }
        var path = [end]
        while let last = path.last, last != start, previous[last] >= 0 { path.append(previous[last]) }
        return path.last == start ? path.reversed() : []
    }
}
