import AppKit
import KaishaCore

/// Plays the office sounds bundled from `scripts/sounds/synthesize.py` (off by default).
@MainActor
enum SoundPlayer {
    private static let sounds: [SoundCue: NSSound] = Dictionary(
        uniqueKeysWithValues: SoundCue.allCases.compactMap { cue in
            guard let url = Bundle.main.url(forResource: cue.rawValue, withExtension: "wav"),
                let sound = NSSound(contentsOf: url, byReference: true)
            else {
                Log.ui.error("Missing sound \(cue.rawValue, privacy: .public).wav")
                return nil
            }
            return (cue, sound)
        })

    static func play(_ cue: SoundCue) {
        guard let sound = sounds[cue] else { return }
        sound.stop()
        sound.play()
    }
}
