---
description: Run the Kaisha office simulator with a scripted timeline
argument-hint: "[timeline name, default: all-states]"
---

Run the office simulator so every activity/animation can be previewed without real sessions.

1. Timeline: `Simulator/$ARGUMENTS.json` (default `Simulator/all-states.json`). If it doesn't exist, list the available timelines and stop.
2. Build: `xcodegen generate && xcodebuild -project Kaisha.xcodeproj -scheme Kaisha -destination 'platform=macOS' -quiet build`.
3. Launch the built app with `KAISHA_SIMULATOR_TIMELINE=<absolute path to the timeline>` set (Debug builds read it at launch and replay it instead of live sources).
4. Report which states rendered and anything that looked wrong; quit the app when done.

(The simulator is a Phase 1 step — FR-30. Until it exists, say so and stop.)
