import KaishaCore
import SpriteKit

/// Walking along the aisles: `OfficeScene` checks the way is clear, then moves the character
/// frame by frame. Plate and bubble hide while it walks.
extension SalarymanNode {
    /// On the floor: not still in the elevator and not faded out in the doorway.
    var isOnFloor: Bool { !inElevator && !isHidden }

    /// Puts the character at a spot at once (a new character, or Reduce Motion).
    func rest(at spot: FloorSpot) {
        walk = nil
        walkStrip = nil
        waitingSince = nil
        resting = spot
        place(at: OfficeLayout.grid.point(spot.point))
        setFacing(spot.facing)
        setOverlay(spot.overlay)
        setOverlaysShown(!spot.vanishes)
        playPose()
    }

    /// Waits in the elevator (an arrival) until its way out is clear.
    func waitInElevator() {
        rest(at: OfficeLayout.standSpots(.elevator)[0].spot)
        inElevator = true
        alpha = 0
    }

    /// Starts a walk to `spot` the scene found clear.
    func startWalking(_ walk: Walk, to spot: FloorSpot) {
        self.walk = walk
        walkingTo = spot
        waitingSince = nil
        if inElevator || isHidden {
            removeAction(forKey: "fade")
            inElevator = false
            isHidden = false
            alpha = 1
        }
        setOverlay(spot.overlay)
        setOverlaysShown(false)
    }

    /// Moves along the walk to `time`. True once it has arrived.
    func stepWalk(to time: TimeInterval) -> Bool {
        guard let walk else { return true }
        position = OfficeLayout.grid.point(walk.point(at: time))
        zPosition = IsoGrid.depth(position) + 0.5
        showWalking(Self.facing(of: walk.heading(at: time)))
        return time >= walk.end
    }

    /// Arrived: rests where the walk went (if the goal moved meanwhile, the scene sends it on)
    /// with that spot's facing, plate and bubble, and its pose. In the doorway on the way out it
    /// fades out instead.
    func finishWalk(then leave: (() -> Void)? = nil) {
        guard let spot = walkingTo else { return }
        walkingTo = nil
        rest(at: spot)
        guard spot.vanishes else { return }
        run(
            .sequence([
                .fadeOut(withDuration: 0.3), .run { [weak self] in self?.isHidden = true }, .run { leave?() },
            ]), withKey: "fade")
    }

    /// The walk strip facing the way it walks: SW/NE art, mirrored for SE/NW.
    private func showWalking(_ facing: ScreenFacing) {
        setFacing(facing)
        let strip = facing.isAway ? "ne" : "sw"
        guard strip != walkStrip else { return }
        walkStrip = strip
        // Arrivals walk toward the viewer (SW strip), leavers away (NE strip).
        play(AnimationCatalog.clip(for: facing.isAway ? .leaving : .arriving), reduceMotion: false)
    }

    /// Screen facing for a grid direction: down the screen is toward the viewer.
    static func facing(of heading: CGVector) -> ScreenFacing {
        let towardViewer = heading.dx + heading.dy >= 0
        let right = heading.dx - heading.dy > 0
        return towardViewer ? (right ? .southEast : .southWest) : (right ? .northEast : .northWest)
    }

    /// The figure as drawn on screen around the feet (a walker's plates and bubbles make way for it).
    var bodyFrame: CGRect {
        sprite.isHidden ? figure.calculateAccumulatedFrame() : sprite.frame
    }
}
