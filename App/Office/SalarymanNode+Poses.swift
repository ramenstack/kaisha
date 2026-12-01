import KaishaCore
import SpriteKit

/// Placeholder poses and final-art playback for each art-spec animation (PRD §9.5).
extension SalarymanNode {
    /// Placeholder poses standing in for each art-spec animation.
    func placeholderPose(_ name: String, reduceMotion: Bool) {
        if !standingPose(name, reduceMotion: reduceMotion) { seatedPose(name, reduceMotion: reduceMotion) }
    }

    /// Poses away from the desk (props, bucho, clock). Returns false if `name` isn't one.
    private func standingPose(_ name: String, reduceMotion: Bool) -> Bool {
        switch name {
        case "hankorequest":
            document.isHidden = false
        case "copier", "filing", "shred":
            arm.isHidden = false
            arm.zRotation = 0.9
            if !reduceMotion {
                arm.run(
                    .repeatForever(
                        .sequence([.rotate(toAngle: 0.5, duration: 0.4), .rotate(toAngle: 0.9, duration: 0.4)])))
            }
        case "stareclock":
            head.zRotation = 0.12
        default:
            return false
        }
        return true
    }

    private func seatedPose(_ name: String, reduceMotion: Bool) {
        switch name {
        case "typing", "walk":
            loop(bobHeight: 1, period: 0.3, reduceMotion: reduceMotion)
        case "thinking":
            loop(bobHeight: 1, period: 1.2, reduceMotion: reduceMotion)
        case "raisehand":
            arm.isHidden = false
            if !reduceMotion {
                arm.run(
                    .repeatForever(
                        .sequence([.rotate(toAngle: 0.15, duration: 0.4), .rotate(toAngle: -0.1, duration: 0.4)])))
            }
        case "waitpr":
            arm.isHidden = false
            arm.zRotation = 1.2
            if !reduceMotion {
                arm.run(
                    .repeatForever(
                        .sequence([
                            .wait(forDuration: 2), .rotate(toAngle: 1.9, duration: 0.3), .wait(forDuration: 1),
                            .rotate(toAngle: 1.2, duration: 0.3),
                        ])))
            }
        default:
            restPose(name, reduceMotion: reduceMotion)
        }
    }

    /// Idle, napping, bowing, sweating and the default slow breathing.
    private func restPose(_ name: String, reduceMotion: Bool) {
        switch name {
        case "siptea":
            cup.isHidden = false
            if !reduceMotion {
                cup.run(
                    .repeatForever(
                        .sequence([
                            .wait(forDuration: 2.5), .moveBy(x: 0, y: 6, duration: 0.5), .wait(forDuration: 0.8),
                            .moveBy(x: 0, y: -6, duration: 0.5),
                        ])))
            }
        case "nap":
            if !reduceMotion {
                head.run(
                    .repeatForever(
                        .sequence([.rotate(toAngle: -0.25, duration: 1.2), .rotate(toAngle: 0, duration: 1.2)])))
            }
        case "bow":
            if !reduceMotion {
                figure.run(
                    .sequence([
                        .rotate(toAngle: -0.35, duration: 0.25), .wait(forDuration: 0.4),
                        .rotate(toAngle: 0, duration: 0.25),
                    ]))
            }
        case "sweat":
            if !reduceMotion {
                figure.run(
                    .repeatForever(
                        .sequence([
                            .moveBy(x: 1, y: 0, duration: 0.08), .moveBy(x: -2, y: 0, duration: 0.16),
                            .moveBy(x: 1, y: 0, duration: 0.08),
                        ])))
            }
        default:
            loop(bobHeight: 0.5, period: 2.4, reduceMotion: reduceMotion)
        }
    }

    /// Final art: plays the clip's atlas frames (Reduce Motion shows the first frame only).
    func playSprite(_ frames: [SKTexture], clip: AnimationClip, reduceMotion: Bool) {
        figure.isHidden = true
        sprite.isHidden = false
        sprite.removeAllActions()
        sprite.texture = frames[0]
        sprite.size = frames[0].size()
        // Mirroring (SE, NW) comes from `setFacing`: the hanko request faces the bucho's desk (SE).
        sprite.xScale = facing.isMirrored ? -1 : 1
        guard !reduceMotion, frames.count > 1 else { return }
        let animate = SKAction.animate(with: frames, timePerFrame: 1 / clip.fps)
        sprite.run(clip.loops ? .repeatForever(animate) : animate)
    }
}
