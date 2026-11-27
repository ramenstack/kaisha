import Foundation

/// Where the clock alone puts each session (FR-32, FR-33): the waiting room, removed from it, or
/// the back zone. None of these change the reducer, so the tick compares placements to republish.
struct Placement: Equatable {
    var waiting: Set<String> = []
    var removed: Set<String> = []
    var back: Set<String> = []
}

extension SessionPipeline {
    func placement(of sessions: [SessionState], now: Date) -> Placement {
        var placement = Placement()
        for session in sessions {
            if WaitingRoom.isRemoved(session, now: now, after: waitingRoomAfter, removeAfter: waitingRoomRemoveAfter) {
                placement.removed.insert(session.id)
            } else if WaitingRoom.isWaiting(session, now: now, after: waitingRoomAfter) {
                placement.waiting.insert(session.id)
            } else if DeskZones.zone(for: session, now: now) == .back {
                placement.back.insert(session.id)
            }
        }
        return placement
    }
}
