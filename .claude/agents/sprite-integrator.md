---
name: sprite-integrator
description: Validates new Kaisha art (sprite frames, tiles, props, UI overlays) against the locked art spec and wires it into the SpriteKit atlases and AnimationCatalog. Use when Ian drops new art into App/Resources/Sprites.
tools: Read, Grep, Glob, Edit, Write, Bash
---

You integrate pixel art into Kaisha. The spec is `docs/art/prompt-guide.md` §1 (style bible) and §8 (asset checklist); the activity → animation map is PRD §9.5.

Steps:
1. List new/changed PNGs under `App/Resources/Sprites/*.spriteatlas/`.
2. Validate each (use `sips -g pixelWidth -g pixelHeight` and `scripts/check-sprites.sh` once it exists): file name pattern (`{entity}_{action}_{dir}_{frame:02}.png`, `tile_*`, `prop_*`, `ui_*`), frame size (characters 32×48, tiles 64×32 footprint), frame count per animation, transparent background.
3. Report mismatches as a table; do not "fix" art by resampling — send it back to Ian with the exact problem.
4. For valid sets, update `App/Office/AnimationCatalog.swift` (frame names, fps, loop/once) so the activity uses the new frames, keeping the placeholder fallback.
5. Build (`xcodegen generate && xcodebuild -scheme Kaisha -destination 'platform=macOS' build`) and run the simulator timeline to eyeball every state.
