# Art references

Drop reference images here for the prompts in `docs/art/prompt-guide.md`. Each `[REF: docs/art/references/<file>]` slot in a prompt points to a file in this folder.

**References are for mood, palette and proportion only.** Never copy characters, layouts, logos or recognizable assets from an existing game, film, anime or brand, and never name a specific game, studio or artist in a prompt.

## What to put here

- Palette / color mood images (e.g. warm fluorescent office light, dusk skyline colors)
- Proportion references for the salaryman (head-to-body ratio)
- Material references (carpet tiles, desk wood, steel cabinets)
- Your own photos or sketches of office details
- The accepted scene concept and base turnaround once locked (they become references for later prompts)

## Naming

`ref_<category>_<nn>_<short-desc>.png`

| Category | Use for |
|---|---|
| `scene` | whole-office mood, lighting, density |
| `floor2f` | the 2F waiting room (待合室): layout, benches, mood |
| `floor3f` | the planned 3F reading room (読書室) |
| `palette` | color only |
| `character` | proportions, silhouette |
| `prop` | individual objects |
| `material` | textures and surfaces |
| `ui` | UI layout or chrome inspiration |
| `icon` | app / menu bar icon inspiration |

Examples: `ref_palette_01_warm-office.png`, `ref_character_02_proportions.png`, `ref_scene_01_dusk-floor.png`.

## Provenance log

Add a row for every reference you add **and** every generated image you keep. Kaisha's art ships under CC BY 4.0 (ADR-0006), so usage rights must allow open licensing before an asset ships.

| Date | File | Source (URL / tool / "own photo") | License / usage rights | Reference for (what to borrow) | Prompt ID (§ in guide) | Tool + plan | Seed |
|---|---|---|---|---|---|---|---|
| 2026-11-16 | _example:_ `ref_palette_01_warm-office.png` | own photo | own work | palette + light warmth only | — | — | — |
