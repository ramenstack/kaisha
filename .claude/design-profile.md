# Kaisha — Design Profile

Generated: 2026-11-16
Source: PRD.md §9.5 + `docs/art/prompt-guide.md` (locked art spec). The `/build` web-app design interview was skipped because Kaisha's visual direction was already decided during the PRD interview.
Regenerate: replace the token values with the design tokens exported from Claude Design (prompt guide §4.7) once the final UI is designed.

## Choices

| Preference | Selection |
|---|---|
| Aesthetic | Warm Japanese office ("Showa salaryman"), isometric pixel art office + calm native macOS chrome |
| Accent color | Hanko red `#C8372D` (needs-you / primary action) |
| Navigation | Menu bar extra + floating panel + settings window (no app navigation shell) |
| Reference feel | Cozy pixel office scene inside clean, native macOS UI (SF Pro for text, pixel font only for in-scene labels) |

## Design Tokens (provisional until Claude Design tokens land)

| Token | Light | Dark |
|---|---|---|
| Surface (panel chrome, cards) | `#F3EAD8` (washi paper) | `#2B2622` (night office) |
| Surface raised | `#FBF6EC` | `#3A332D` |
| Text primary | `#2B2622` | `#F3EAD8` |
| Text muted | `#6E6357` | `#B3A796` |
| Border | `#D8CBB3` | `#4A4139` |
| Accent / needs you | `#C8372D` | `#E0574C` |
| Waiting on PR / warning (glyphs, bars) | `#B07A12` | `#F0B848` |
| Done / CI passing (glyphs, bars) | `#3A9455` | `#62C47F` |
| Accent as text | `#B4322A` | `#F2867D` |
| Warning as text | `#8A5A00` | `#F0B848` |
| Done as text | `#2B7343` | `#62C47F` |
| Accent fill behind white text | `#C8372D` | `#C8372D` |
| Monitor glow / info | `#5FD0E0` | `#5FD0E0` |
| Sakura accent (decorative only) | `#F2A7B8` | `#F2A7B8` |

All text/background pairs must meet WCAG 2.2 AA (≥ 4.5:1), and state glyphs, fills and bars need 3:1 against their surface. Status colors used as text use the "as text" tokens. `scripts/a11y/contrast.py` checks every pairing (pre-commit and CI). Never use color alone for state: there is always a glyph or bubble too. The pixel-art scene keeps its own palette (`docs/art/kaisha-palette.gpl`).

## Typography
- Body/UI text: system font (SF Pro) via SwiftUI `.body`, `.callout`, `.caption`; respects Dynamic Type sizes where available.
- In-scene labels (desk name plates, bubbles, time-card digits): DotGothic16 (OFL) at integer pixel sizes; placeholder phase may use `.monospaced` system font.

## Status → color + glyph

| Activity | Color token | SF Symbol (menu/cards) | Scene bubble |
|---|---|---|---|
| needsPermission | Accent | `seal.fill` | red "!" |
| needsAnswer | Accent | `hand.raised.fill` | red "?" |
| error | Accent | `exclamationmark.triangle.fill` | red "!!" |
| rateLimited | Warning | `clock.badge.exclamationmark` | clock |
| waitingOnPR | Warning | `tray.full.fill` | CI badge |
| coding | Monitor glow | `keyboard` | — |
| running | Monitor glow | `printer.fill` | — |
| reading | Monitor glow | `books.vertical.fill` | — |
| delegating | Monitor glow | `person.2.fill` | "×N" (2 or more) |
| compacting | Monitor glow | `doc.badge.ellipsis` | — |
| thinking | Text muted | `ellipsis.bubble` | "…" |
| done | Done | `checkmark.circle.fill` | — |
| idle | Text muted | `cup.and.saucer.fill` | — |
| napping | Text muted | `zzz` | "Zzz" |
| arriving / leaving | Text muted | `figure.walk.arrival` / `figure.walk.departure` | — |
| unknown | Text muted | `questionmark.circle` | "?" |

## Component conventions
- Corner radius 6 pt on cards and panel chrome; 0 pt inside the pixel scene.
- Pixel art: nearest-neighbor filtering, integer scale only (1×/2×/3×), 30 fps cap.
- Hover card: ~280×160 pt, surface raised, 1 pt border, subtle shadow (`radius 8, y 2, 12% black`).
- Menu dropdown rows: glyph + name + project (muted) + time-in-state (monospaced digits), needs-you rows first.
- Empty state: dimmed office + "No one's at work yet" + muted hint.
- Motion: Reduce Motion → static poses; no flashing (> 3 Hz) effects.
