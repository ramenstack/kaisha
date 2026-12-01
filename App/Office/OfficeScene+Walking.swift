import SpriteKit

/// Walking: every frame, walkers move along their aisle routes, a walk starts only once its whole
/// way is clear of every other walker and everyone standing still (otherwise the character waits
/// its turn), and plates and bubbles make way for walkers.
extension OfficeScene {
    /// Moves every walker one frame, starts the walks whose way is clear (longest-waiting first),
    /// and hides any plate or bubble a walker would pass under.
    func stepWalks() {
        let movers = Array(characters.values) + departing
        for node in movers where node.walk != nil && node.stepWalk(to: walkClock) {
            node.finishWalk { [weak self, weak node] in
                guard let self, let node, let index = self.departing.firstIndex(of: node) else { return }
                self.departing.remove(at: index)
                node.removeFromParent()
            }
        }
        let waiting = movers.filter { $0.walk == nil && $0.goal != nil && $0.goal != $0.resting && $0.parent != nil }
        for node in waiting where node.waitingSince == nil { node.waitingSince = walkClock }
        for node in waiting.sorted(by: { ($0.waitingSince ?? 0, $0.sessionId) < ($1.waitingSince ?? 0, $1.sessionId) })
        {
            guard let from = node.resting, let goal = node.goal else { continue }
            let walk = Walk(points: Aisles.route(from: from, to: goal), start: walkClock)
            if isClear(walk, for: node, among: movers) { node.startWalking(walk, to: goal) }
        }
        makeWay(movers)
    }

    /// A walk is clear when, all the way, it keeps two shadows' width (plus a margin for the
    /// frame steps) from every other walker and a spot's clearance from everyone standing still.
    private func isClear(_ walk: Walk, for node: SalarymanNode, among movers: [SalarymanNode]) -> Bool {
        let step = 1.0 / 30
        let vanishes = node.goal?.vanishes == true
        for other in movers where other !== node && other.isOnFloor {
            if let theirs = other.walk {
                let gone = other.goal?.vanishes == true
                for time in stride(from: walk.start, through: max(walk.end, theirs.end), by: step) {
                    if (vanishes && time > walk.end) || (gone && time > theirs.end) { continue }
                    if distance(walk.point(at: time), theirs.point(at: time)) < 0.35 { return false }
                }
            } else if let still = other.resting?.point {
                for time in stride(from: walk.start, through: walk.end, by: step)
                where distance(walk.point(at: time), still) < Aisles.spotClearance - 0.01 {
                    return false
                }
            }
        }
        return true
    }

    /// Plates and bubbles show only for a character home at its goal, and hide while a walker (or
    /// a leaver in the doorway) passes under them. In transit, a character shows neither.
    private func makeWay(_ movers: [SalarymanNode]) {
        let walkers = movers.filter { ($0.walk != nil || $0.resting?.vanishes == true) && $0.isOnFloor }
            .map { $0.bodyFrame.offsetBy(dx: $0.position.x, dy: $0.position.y) }
        for node in movers where node.walk == nil {
            guard node.isOnFloor, node.resting == node.goal, node.goal?.vanishes != true else {
                node.setOverlaysShown(false)
                continue
            }
            let overlays = ([node.plateFrame] + node.bubbleFrames).map {
                $0.offsetBy(dx: node.position.x, dy: node.position.y)
            }
            node.setOverlaysShown(!overlays.contains { overlay in walkers.contains { $0.intersects(overlay) } })
        }
    }

    private func distance(_ lhs: CGPoint, _ rhs: CGPoint) -> CGFloat { hypot(lhs.x - rhs.x, lhs.y - rhs.y) }
}
