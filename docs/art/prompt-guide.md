# Kaisha Art — Prompt Guide

| Field | Value |
|---|---|
| Version | 0.1 |
| Date | 2026-11-16 |
| Owner | Ian Mapa |
| Applies to | v0 placeholder art → v1.1 final art |
| Related | `PRD.md` §9 (Office scene), `docs/art/references/README.md`, [Midjourney prompts](midjourney-guide.html) |

> **Using Midjourney?** Open [`docs/art/midjourney-guide.html`](midjourney-guide.html): every prompt in this guide adapted for Midjourney, with copy buttons, export names and sizes, and a progress checklist.

This guide turns the locked art spec into copy-paste prompts. Every asset Kaisha needs is listed in §8 with its exact file name, size and frame count. Work top to bottom; tick the boxes as you go.

---

## 0. How to use this guide

Workflow — each step locks something the next step depends on:

| # | Step | Tool | Why this order |
|---|---|---|---|
| 1 | Style lock (scene concept + palette) | Image generator + Aseprite | Every later asset is judged against this one image. |
| 2 | Tileset (floor, walls, windows) | Image generator → Aseprite | Tiles define the grid; props and characters must sit on it. |
| 3 | Props | Image generator → Aseprite | Props are static or short loops — cheap practice before characters. |
| 4 | Salaryman base turnaround | Image generator → Aseprite | One base drawn once; every animation and palette variant derives from it. |
| 5 | Animations (sprite strips) | Image generator → Aseprite (onion skin) | Hardest step; needs the locked base as reference. |
| 6 | UI (panel, hover card, time card, menus, settings, widgets) | Claude Design | Layout + design tokens, not pixels; Claude Design outputs structured specs. |
| 7 | App icon + menu bar icon | Claude Design (concepts) → image generator / Aseprite (final) | Icon reuses the finished style and palette. |

**Using Midjourney?** [`midjourney-guide.html`](midjourney-guide.html) has every prompt below rewritten for it: style words first, `--no` lists, `--sref` for the style lock and `--oref` for the salaryman. It also has copy buttons, the export name and size for each asset, and a progress checklist. Open it in a browser.

Rules that apply to every step:

1. Paste the **STYLE BLOCK** (§1.2) at the top of every image prompt.
2. Fill `[REF: …]` slots with files from `docs/art/references/` (or delete the slot if you have none yet).
3. AI output is a **draft**. Final pixels are always fixed in Aseprite (§6) — generators do not produce clean, grid-aligned pixel art on their own.
4. Log every generation you keep (prompt, tool, seed, date) in `docs/art/references/README.md` → Provenance log.

---

## 1. Style bible

### 1.1 Locked spec (reference table)

| Property | Value |
|---|---|
| Theme | Japanese corporate office, salaryman vibe. Kaisha (会社) = company. |
| Cast | The user = 部長 (bucho, department head), desk at the front of the office. Agents = salaryman employees at desks. |
| Projection | 2:1 dimetric pixel isometric |
| Floor tile | 64×32 px diamond |
| Wall height | 96 px |
| Authoring scale | 1×; displayed integer-scaled (2× default), nearest-neighbor filtering |
| Office panel canvas | 480×320 px (compact mode 320×200 px) at 1× |
| Line work | No anti-aliasing; selective 1 px dark outline |
| Lighting | Key light from top-left |
| Dithering | Backgrounds only, light; never on characters |
| Palette | 32 colors max. Start from ENDESGA 32 (Lospec, free), then customize. |
| Reserved accents | Red = needs you (permission/question) · Amber = waiting on PR · Green = done / CI passing · Cyan = monitor glow · Sakura pink = decorative accent |
| Color rule | Never rely on color alone — bubbles and icons carry the meaning. |
| Character frame | 32×48 px; anchor = feet center at (16, 4) from bottom-left |
| Facings drawn | SW (front) and NE (back); SE/NW are mirrors |
| Variants | One base salaryman; hair / suit / tie recolored by palette swap (tie color per project) |
| Later bases | OL (office lady) base — v1.1 · Kōhai (junior, 28×40 px) for subagents — v2 |
| Animation fps | 8–12 |
| Pixel font | DotGothic16 (Google Fonts, OFL) or PixelMplus (M+ license) — commercial-OK, Japanese support |
| Export | PNG-32, transparent, sRGB, one file per frame |

**Palette-swap indices.** Hair, suit and tie must each use their own dedicated palette entries (not shared with anything else on the sprite) so code can recolor them. Reserve these slots in the palette file and never paint other parts with them:

| Region | Palette slots (suggested) |
|---|---|
| Hair | 3 shades (dark / mid / light) |
| Suit | 3 shades |
| Tie | 2 shades |

**Starter palette and swap map (Phase 1.1).** `docs/art/kaisha-palette.gpl` is a 32-color starter palette whose first eight slots are the swap keys (`swap-hair-dark/mid/light`, `swap-suit-dark/mid/light`, `swap-tie-base/shade`). The same key colors are listed in the code-owned map `App/Resources/Sprites/palette-swap.json`, which also lists the variants the office swaps them for: hair and suit picked per session, the tie per project (every session in a repo wears the same tie). Rules:

- Paint hair, suit (jacket and trousers) and tie only with their `swap-*` slots, and use those slots for nothing else.
- Keep every other palette color at least 8 apart in one channel from every key, so nothing else can be recolored by accident. `scripts/check-sprites.sh` enforces this.
- Customize the other slots freely, but keep their names. If you change a `swap-*` value, change the matching key in `palette-swap.json` in the same commit.
- Tie variants avoid the reserved status red, amber and green.

### 1.2 STYLE BLOCK (paste at the top of every image prompt)

```text
STYLE: clean pixel art, 2:1 dimetric isometric projection (pixel isometric, 2 pixels across per 1 pixel down), floor tiles are 64x32 pixel diamonds, walls 96 px tall. Hard pixel edges, NO anti-aliasing, NO blur, NO gradients on characters. Selective 1-pixel dark outline. Single key light from the top-left; shadows fall to the bottom-right. Limited palette of at most 32 colors: warm office neutrals (beige, greige, warm grey carpet, wood desks), navy and charcoal suits, white shirts, cyan monitor glow, small sakura-pink accents. Red, amber and green are reserved for status signals only — do not use them decoratively. Setting: a contemporary Japanese corporate office (kaisha), salaryman atmosphere, tidy, slightly nostalgic, calm. Plain transparent or flat single-color background unless a scene is requested. Original design — not based on any existing game, film or brand. No text, no logos, no watermarks.
```

### 1.3 Universal "avoid" line (append to every image prompt)

```text
AVOID: anti-aliasing, soft edges, blur, painterly or 3D-rendered look, photorealism, perspective other than 2:1 isometric, inconsistent pixel sizes, mixed resolutions, gradients on characters, text, letters, logos, brand names, watermarks, signatures, anime-screenshot style, chibi proportions larger than 1:2 head-to-body, red/amber/green used as decoration.
```

---

## 2. Reference-image workflow

You will add references later. Until then, delete the `[REF: …]` lines from prompts.

**Where they live.** `docs/art/references/`, named `ref_<category>_<nn>_<short-desc>.png` (see that folder's README).

**Slot syntax used in this guide.**

```text
[REF: docs/art/references/ref_palette_01_warm-office.png] — take ONLY: <what to borrow>. Ignore: <what not to borrow>.
```

When you attach the image in the tool, keep the sentence after the slot. It tells the model exactly what to borrow.

**What you may borrow (pick one or two per reference):**

| Borrow | Example phrasing |
|---|---|
| Palette | "take ONLY the color palette and overall warmth" |
| Mood / lighting | "take ONLY the late-afternoon fluorescent-light mood" |
| Proportions | "take ONLY the head-to-body proportion (about 1:2.5)" |
| Density | "take ONLY how densely desks are packed" |
| Materials | "take ONLY the carpet-tile texture scale" |

**Never:**

- Copy characters, layouts, logos or recognizable assets from an existing game, film, anime or brand.
- Name a specific game, studio or artist in a prompt ("in the style of …"). Describe the qualities instead (palette, projection, proportions, lighting).
- Use a reference whose license you have not logged.

**Provenance.** For every reference you add and every generation you keep, add a row to the log table in `docs/art/references/README.md` (source, license, what it's for, prompt ID, seed).

---

## 3. Prompts per asset group

Each entry has: **Purpose · Prompt · Avoid · Output · Accept when**. Prompts assume the STYLE BLOCK is pasted first and the universal AVOID line last; asset-specific avoid items are listed separately.

> Generator settings that help: request a square or 3:2 canvas, the highest resolution available, and ask for the asset "drawn at 1× pixel scale, then upscaled 8× with nearest-neighbor" so the pixel grid is recoverable when you downscale in Aseprite.

### 3.1 Scene concept — full office (style lock)

**Purpose.** One master image that fixes palette, mood and proportions for everything else. Not shipped; used as the style reference for all later prompts.

**Prompt.**
```text
[STYLE BLOCK]
Scene: a full isometric view of a small Japanese corporate office floor, 480x320 pixel canvas. At the front-center, the department head's (bucho's) wide wooden desk facing the room, with a name plate, a hanko stamp and red ink pad, and a small beckoning-cat figurine. Behind it, two rows of 4 employee desks each with a flat monitor glowing cyan, office chairs, low partitions between desk pairs. Salarymen in navy and charcoal suits with white shirts and ties are sitting at some desks typing. Along the back-left wall: large windows showing a dense Tokyo-style city skyline at late afternoon, a wall clock, a wall calendar, a whiteboard. Along the back-right wall: a photocopier, a shredder, a filing cabinet, a time-card machine with a card rack, a tea station with a pot, an elevator door. A circulation inbox tray with documents on a side table. Potted plant, a daruma on a shelf, a vase with a sakura branch. Ceiling fluorescent light panels implied by soft top light.
[REF: docs/art/references/ref_scene_01_<desc>.png] — take ONLY: overall palette and lighting mood. Ignore: layout, characters, objects.
[AVOID line]
```
**Avoid (extra).** Cluttered composition, more than 10 characters, visible ceiling geometry blocking the floor, readable text on screens.

**Output.** 480×320 px at 1× (request 8× upscaled, then downscale).

**Accept when.**
- [ ] Floor reads as 64×32 diamonds when overlaid with a grid in Aseprite.
- [ ] Palette reduces to ≤ 32 colors without visible damage.
- [ ] Bucho's desk is clearly the focal point at the front.
- [ ] No red/amber/green used decoratively.
- [ ] You'd be happy to look at it all day at 2×.

After acceptance: extract the palette (Aseprite → Palette → New from sprite) and fold it into the starter `docs/art/kaisha-palette.gpl` (§1.1). Keep the eight `swap-*` slots and every slot name, stay within 32 colors, and attach this image as `[REF]` in every later prompt.

### 3.2 Tileset — floor, walls, windows

**Purpose.** The grid. Everything else sits on these.

**Prompt — floor.**
```text
[STYLE BLOCK]
Asset sheet: three isometric floor tiles, each exactly one 64x32 pixel diamond, arranged in a row with 16 px transparent gaps. Commercial office carpet tile in warm grey-blue. Variant A plain, variant B with a subtle seam line, variant C with a faint wear patch. Tiles must seamlessly tile with each other in every direction.
[REF: docs/art/references/ref_scene_01_<desc>.png] — take ONLY: palette and carpet color.
[AVOID line]
```

**Prompt — walls.**
```text
[STYLE BLOCK]
Asset sheet: isometric office wall segments, 96 px tall, each one tile wide (left-facing wall segment spans 32 px horizontally per tile step, right-facing likewise). Plain warm-beige painted wall with a darker skirting board. Provide: left wall plain, right wall plain, left wall corner, right wall corner. Transparent background.
[AVOID line]
```

**Prompt — windows (3 variants).**
```text
[STYLE BLOCK]
Asset sheet: one isometric window module for a left-facing wall, 96 px tall, one tile wide, shown three times with different times of day: DAY (pale blue sky, light grey towers), DUSK (orange-pink sky, towers silhouetted, some lit windows), NIGHT (deep navy sky, towers dark with many small lit windows in warm yellow and cyan). Dense generic Tokyo-style skyline with no recognizable landmark buildings. Thin metal window frame, half-open blinds at the top.
[AVOID line]
```
**Avoid (extra).** Recognizable real landmarks, brand signage on buildings.

**Output.** Floor 64×32 each · walls 32×96-ish per segment (fit to grid) · windows same footprint as a wall segment.

**Accept when.**
- [ ] Floor tiles tile seamlessly in a 6×6 test grid.
- [ ] Walls meet floor tiles with no gaps on the 2:1 line.
- [ ] Day/dusk/night windows share the exact same frame pixels; only the glass content changes.

Files: `tile_floor_carpet_a.png`, `tile_floor_carpet_b.png`, `tile_floor_carpet_c.png`, `tile_wall_left_plain.png`, `tile_wall_right_plain.png`, `tile_wall_left_corner.png`, `tile_wall_right_corner.png`, `tile_window_left_day.png`, `tile_window_left_dusk.png`, `tile_window_left_night.png` (+ `_right_` mirrors if needed).

### 3.3 Props

**Shared prompt template** (fill `<PROP>` and `<DETAILS>`; one prop per generation):
```text
[STYLE BLOCK]
Asset: a single isometric <PROP>, sized to sit on a 64x32 pixel floor tile footprint (<FOOTPRINT>), drawn at 1x pixel scale, transparent background, centered. <DETAILS>. Lit from the top-left; small contact shadow to the bottom-right.
[REF: docs/art/references/ref_scene_01_<desc>.png] — take ONLY: palette and material look.
[AVOID line]
```

| Prop | `<FOOTPRINT>` | `<DETAILS>` | States / frames | Files |
|---|---|---|---|---|
| Employee desk + monitor | 2×1 tiles | Wooden desk, flat monitor, keyboard, a few papers, small mug. The island along the left wall uses it mirrored. | monitor `off`, `on`, `glow` (cyan) | `prop_desk_off_01.png`, `prop_desk_on_01.png`, `prop_desk_glow_01.png` |
| Office chair | 1 tile | Black mesh office chair, facing SW. Plus a NE-facing version. | static | `prop_chair_sw_01.png`, `prop_chair_ne_01.png` |
| Low partition | 1 tile | Grey fabric partition, chest height. | static | `prop_partition_static_01.png` |
| Filing cabinet | 1 tile | Four-drawer grey steel cabinet, one drawer slightly open. | static | `prop_filing_static_01.png` |
| Photocopier | 1×1 tile, tall | Large office copier, control panel on top, paper tray. | `idle` 1f + `run` 3f (green scan light moves left→right) | `prop_copier_idle_01.png`, `prop_copier_run_01..03.png` |
| Shredder | 1 tile | Office shredder with bin; paper strips. | `idle` 1f + `run` 4f (strips fall) | `prop_shredder_idle_01.png`, `prop_shredder_run_01..04.png` |
| Tea station | 1 tile | Small counter, electric hot-water pot, teapot, stacked cups. | static (steam optional 2f) | `prop_teastation_static_01.png`, `prop_teastation_steam_01..02.png` |
| Wall clock | wall-mounted | Round white analog clock. Hands drawn separately is NOT needed — static face. | static | `prop_clock_static_01.png` |
| Time-card machine + rack | wall/1 tile | Beige time-clock machine with a slot, wall rack of paper time cards beside it. | static | `prop_timecard_static_01.png` |
| Circulation tray | on side table, 1 tile | Wire inbox tray on a small table, document stack. | `empty`, `one`, `many` | `prop_tray_empty_01.png`, `prop_tray_one_01.png`, `prop_tray_many_01.png` |
| Bucho desk | 3×1 tiles | Wide dark-wood executive desk facing the room, name plate (blank), hanko stamp + red ink pad, small beckoning-cat figurine, neat document stacks. | static | `prop_buchodesk_static_01.png` |
| Whiteboard | wall/1 tile | Whiteboard on stand with faint scribbles (no readable text). | static | `prop_whiteboard_static_01.png` |
| Potted plant | 1 tile | Tall leafy office plant in a white pot. | static | `prop_plant_static_01.png` |
| Ceiling light | overlay | Rectangular fluorescent panel glow seen from below as a soft light pool (or a light strip at the top edge). | static | `prop_ceilinglight_static_01.png` |
| Elevator door | wall, 1 tile | Brushed-steel elevator doors with a call button. | `closed` 1f, `open` 3f | `prop_elevator_closed_01.png`, `prop_elevator_open_01..03.png` |
| Wall calendar | wall-mounted | Paper wall calendar, one week row highlighted (no readable numbers). | static | `prop_calendar_static_01.png` |
| Daruma | shelf item | Small red-and-gold daruma doll with one eye painted. | static | `prop_daruma_static_01.png` |
| Sakura vase | shelf item | Slim vase with a single cherry-blossom branch. | static | `prop_sakuravase_static_01.png` |

**Avoid (extra).** Brand names or logos on the copier, monitor, pot or anything else. Readable text.

**Accept when (each prop).**
- [ ] Footprint matches the grid exactly when placed on the tile test scene.
- [ ] Contact shadow falls bottom-right.
- [ ] Multi-frame props share every non-animated pixel across frames.
- [ ] No reserved status colors except where the state needs them (copier scan light may be green; status bubbles are separate UI).

### 3.4 Salaryman base turnaround

**Purpose.** The single base character every animation and palette variant is built from.

**Prompt.**
```text
[STYLE BLOCK]
Character turnaround sheet: one original adult Japanese office worker (salaryman), 32x48 pixel frame, standing pose, shown twice side by side: facing SOUTH-WEST (front three-quarter) and facing NORTH-EAST (back three-quarter). Head-to-body ratio about 1:2.5, slightly stylized but not chibi. Short neat black hair, navy two-piece suit, white shirt, solid-color tie, black shoes, simple dot eyes, neutral friendly expression. Feet centered at the bottom of each frame with 4 px of space below the soles. Each frame on its own 32x48 cell with a 1-pixel grid line between cells. Transparent background.
[REF: docs/art/references/ref_character_01_<desc>.png] — take ONLY: head-to-body proportion. Ignore: costume, face, colors.
[AVOID line]
```
**Avoid (extra).** Celebrity likeness, exaggerated anime eyes, accessories that cover the tie, hats.

**Output.** 64×48 px at 1× (two 32×48 cells).

**Accept when.**
- [ ] Feet center sits at (16, 4) from the bottom-left of each cell.
- [ ] Hair, suit and tie each use only their reserved palette slots (§1.1) — test by palette-swapping in Aseprite.
- [ ] Reads clearly at 1× on the office scene.
- [ ] SW → SE mirror looks correct (no asymmetric details that break when flipped, e.g. a badge on one side).

Save as `salaryman_base_sw_01.png` and `salaryman_base_ne_01.png` (reference only, not loaded by the app).

### 3.5 Animations (sprite strips)

**Strip template** (one animation per generation):
```text
[STYLE BLOCK]
Sprite animation strip for the SAME character as the attached base sheet. <N> frames in a single horizontal row, each frame exactly 32x48 pixels, 1-pixel grid lines between frames, transparent background. Facing <DIRECTION>. Animation: <ACTION>. Keep the character's proportions, palette, hair, suit and tie identical to the base in every frame; only the moving parts change. Feet anchor stays at the same position in every frame (bottom center, 4 px above the cell bottom) unless the character is walking.
[REF: docs/art/references/<locked base sheet>] — take: exact character design, palette, proportions.
[AVOID line]
```

| Animation | Frames | Facing | `<ACTION>` text | Kaisha state | Files |
|---|---|---|---|---|---|
| sit_idle | 2 | SW | seated at a desk chair (chair NOT drawn), subtle breathing, shoulders rise and fall 1 px | idle (short) | `salaryman_sitidle_sw_01..02.png` |
| sit_typing | 4 | SW | seated, both hands typing on a keyboard (keyboard not drawn), hands alternate, head slightly bobbing | coding (Edit/Write) | `salaryman_typing_sw_01..04.png` |
| sit_thinking | 4 | SW | seated, hand on chin, eyes look up, slight head tilt back and forth | thinking (+ "…" bubble from UI) | `salaryman_thinking_sw_01..04.png` |
| stand_copier | 4 | NE | standing, facing a machine, pressing a button then waiting, slight weight shift | running a command / tests | `salaryman_copier_ne_01..04.png` |
| stand_filing | 4 | NE | standing, pulling a folder from a drawer, flipping pages | reading / searching | `salaryman_filing_ne_01..04.png` |
| walk | 6 | SW and NE (two strips; code mirrors them for SE and NW) | walk cycle, arms swing opposite to legs, briefcase NOT carried | moving between spots along the aisles, enter/exit via elevator | `salaryman_walk_sw_01..06.png`, `salaryman_walk_ne_01..06.png` |
| stand_hanko_request | 2 | SW | standing upright, holding a document out with both hands toward someone in front, small polite bow on frame 2 | needs permission (waiting for your hanko); code mirrors it to face SE toward the bucho's desk at the head of the desk islands | `salaryman_hankorequest_sw_01..02.png` |
| raise_hand | 2 | SW | seated, one hand raised high, frame 2 hand waves slightly | question for you (+ "?" bubble) | `salaryman_raisehand_sw_01..02.png` |
| sit_wait_pr | 2 | SW | seated, glancing at wristwatch, frame 2 lowers arm and sighs | waiting on PR (tray + CI badge from UI/props) | `salaryman_waitpr_sw_01..02.png` |
| sip_tea | 6 | SW | seated, lifts a small teacup, sips, lowers it | idle | `salaryman_siptea_sw_01..06.png` |
| nap_inemuri | 4 | SW | seated, head nodding forward, dozing, slow head bob (Zzz added by UI) | idle > 15 min | `salaryman_nap_sw_01..04.png` |
| bow | 6 | SW | standing, formal ojigi bow: upright → 30° bow → hold → return upright | turn done | `salaryman_bow_sw_01..06.png` |
| sweat_panic | 4 | SW | seated, both hands on head, slight shake left/right (sweat drop added by UI) | error | `salaryman_sweat_sw_01..04.png` |
| shred | 4 | NE | standing, feeding paper sheets into a machine in front | context compacting | `salaryman_shred_ne_01..04.png` |
| stare_clock | 2 | NE | standing, looking up at a wall clock, frame 2 slight slump | rate-limited | `salaryman_stareclock_ne_01..02.png` |

Mirrors (SE from SW, NW from NE) are done in code — do not export them.

**Avoid (extra).** Props or furniture inside the strip (chairs, desks, machines are separate sprites), motion blur, smear frames, changing outfit between frames.

**Accept when (each strip).**
- [ ] Exactly N frames, each 32×48 px, after cleanup.
- [ ] Feet anchor fixed at (16, 4) across frames (except walk, where the stride moves but the cycle loops cleanly).
- [ ] Loops without a pop at the frame N → frame 1 seam.
- [ ] Palette-swap test passes (hair/suit/tie recolor cleanly in every frame).
- [ ] Reads at 1× and 2× in the office test scene at 10 fps.

### 3.6 Bubbles, badges, seal, name plate

**Prompt.**
```text
[STYLE BLOCK]
UI sprite sheet, transparent background, each item on its own cell with 4 px gaps, pixel art, 1 px dark outline:
1) speech bubble 16x16 with a bold exclamation mark, RED fill — "needs you"
2) speech bubble 16x16 with a bold question mark, RED-ORANGE fill
3) speech bubble 16x16 with three dots, WHITE fill
4) "Zzz" letters floating, 16x12, pale blue-white
5) single sweat drop 6x8, light blue
6) small badge 12x12: hourglass on AMBER
7) small badge 12x12: check mark on GREEN
8) small badge 12x12: cross on RED
9) round red Japanese seal stamp impression 16x16 with the characters 承認 inside (simple, legible pixel glyphs)
10) blank desk name plate 24x8, wood frame with cream label area
[AVOID line — but text IS allowed only inside item 9]
```
**Output.** Separate files at 1×.

**Accept when.**
- [ ] Each bubble's meaning is readable without color (symbol shape alone).
- [ ] Badges are distinguishable in grayscale (hourglass vs check vs cross).
- [ ] Seal glyphs are legible at 2×; redraw by hand in Aseprite if the generator mangles the kanji (likely).

Files: `ui_bubble_alert.png`, `ui_bubble_question.png`, `ui_bubble_thinking.png`, `ui_zzz.png`, `ui_sweat.png`, `ui_badge_ci_pending.png`, `ui_badge_ci_pass.png`, `ui_badge_ci_fail.png`, `ui_seal_shonin.png`, `ui_nameplate.png`. Name plate text is rendered in code with the pixel font, not baked into the sprite.

### 3.7 Time-card usage panel (pixel elements)

The panel layout comes from Claude Design (§4.3). The image generator only makes the decorative pixel pieces:

```text
[STYLE BLOCK]
UI pieces, transparent background, pixel art:
1) a beige paper time card, 64x96, with an empty ruled grid and a punch-hole column on the left, no text
2) a horizontal "shift" progress bar frame, 96x10, metal time-clock style, empty interior
3) a paper wall-calendar strip showing one week as 7 empty boxes, 112x20
4) a small paper receipt / expense slip, 48x64, with a torn bottom edge and empty lines
[AVOID line]
```
Files: `ui_timecard.png`, `ui_shiftbar_frame.png`, `ui_calendar_week.png`, `ui_expense_slip.png`.

**Accept when.**
- [ ] Bars have empty interiors — fill and text are drawn in code.
- [ ] Pieces read as paper/metal at 2× and match the office palette.

### 3.8 App icon and menu bar icon

**App icon — prompt (final art pass, after Claude Design concepts in §4.8).**
```text
[STYLE BLOCK — but allow a richer 1024 px pixel-art icon]
macOS app icon, 1024x1024, rounded-square (squircle) silhouette that follows the macOS icon grid, pixel-art style scaled up crisply. Concept A: a large round red hanko seal impression with the single kanji 会 in the center, on a warm cream paper background with a subtle wood desk edge at the bottom. Concept B: a tiny salaryman at a desk with a cyan-glowing monitor, isometric, centered on a warm beige background. Strong silhouette, readable at 16x16.
[AVOID line — kanji 会 allowed in concept A]
```
**Accept when.**
- [ ] Recognizable at 16, 32, 128 and 1024 px.
- [ ] No Anthropic/Claude marks or orange starburst-like shapes.
- [ ] Exported set: `AppIcon.appiconset` sizes 16–1024 @1x/@2x.

**Menu bar icon.** Draw by hand in Aseprite — generators can't do 18 px well. 18×18 px (and 36×36 @2x), single color black on transparent (template image; macOS tints it). Subject: a tiny desk with monitor, or a tiny office building. The badge count is drawn in code — leave the top-right 6×6 px clear. File: `MenuBarIcon.png` + `MenuBarIcon@2x.png` in `Assets.xcassets` (template rendering).

---

### 3.9 Waiting-room floors (2F 待合室, 3F 読書室)

**Purpose.** Sessions quiet for 12 hours move from the office to the waiting room, a second floor reached by the same elevator (PRD FR-32). It opens in its own window (menu → **Waiting Room…**). Each floor is a 480×320 room on the office's 7×5 grid: same camera, wall height (96 px) and tile size, so every tile and prop above can be reused. The 2F waiting room is built (placeholder art in `App/WaitingRoom/WaitingRoomScene.swift`). The 3F reading room is **planned**: it opens when the 2F benches (nine seats) are full.

**Layout (2F, grid coordinates as in `WaitingRoomLayout`).** Benches line the walls, like the office's desk islands, so every sleeper's name plate and "Zzz" sit on a wall and never cover another sleeper (checked by `OfficeLayoutOverlapTests`).
- Three benches, each 2.5 tiles long with three seats one tile apart on the front edge: two end to end under the two tall windows on the back-right wall (centred on columns 2.45 and 5.45, row 0.35) and one along the left wall (column 0.35, centred on row 2.5). The left-wall bench is the same art mirrored, its sleepers mirrored to face into the room.
- Vending machine at (0.4, 4.55) and water cooler at (0.3, 3.95) on the left wall near the front.
- Reception counter at (6.0, 3.4); magazine rack at (6.75, 1.6); plant at (3.2, 4.65).
- The elevator on the left wall in the back corner (rows 0.05–1.05), as in the office, with the floor indicator above it.
- Waiting sessions use the existing nap pose (`salaryman_nap_*`): no new character animations.

**Rules for both floors.**
- Calmer than the office: sage-green carpet on 2F; honey wood and tatami on 3F.
- Signs stay blank: the floor number, 受付 and the now-serving digits are drawn by Kaisha.
- No brands, logos or readable text.
- Red, amber and green stay reserved for status. The vending machine is navy.

**Prompt — 2F concept (style lock for the floor).**
```text
[STYLE BLOCK]
The second-floor waiting room of the same office, isometric, same room shape and camera as the office concept: long wooden benches with low backrests along the walls (two end to end under two tall windows on the back-right wall, one along the left wall), a few salarymen dozing on them, a navy drink vending machine and a water cooler on the left wall near the front, a small reception counter with a number-ticket machine and a blank now-serving board at the front right with a magazine rack beside it, a potted plant at the front, elevator doors on the left wall in the back corner with a blank floor-indicator plate, sage-green carpet, soft afternoon light.
[REF: docs/art/references/ref_scene_01_<desc>.png] — take ONLY: palette, camera, room proportions.
[AVOID line]
```

**Prompt — 3F concept (planned).**
```text
[STYLE BLOCK]
The third-floor quiet reading room of the same office, isometric, same room shape and camera: deep armchairs with low tables, tall wooden bookshelves along the left wall, a raised tatami nap corner with zabuton cushions behind a low shoji screen at the back right, warm floor lamps, a small bonsai, salarymen napping in armchairs and on the tatami, honey-wood floor, evening light through two tall windows.
[REF: docs/art/references/ref_floor2f_01_<desc>.png] — take ONLY: palette and camera.
[AVOID line]
```

Tiles and props use the templates in §3.2 and §3.3 with these values:

| Floor | Asset | `<FOOTPRINT>` | `<DETAILS>` | States / frames | Files |
|---|---|---|---|---|---|
| 2F | Lounge carpet A/B | 64×32 tile | Low-pile sage-green carpet; B has a subtle seam. Seamless. | static | `tile_floor_lounge_a.png`, `tile_floor_lounge_b.png` |
| 2F | Tall window | 2 tiles × 96 h | Tall window, sheer curtain tied at one side; day / dusk / night like §3.2. | 3 variants | `tile_window_lounge_day.png`, `_dusk`, `_night` |
| 2F | Bench | 3×1 tiles | Long wooden bench, low backrest, steel legs, facing the viewer; seats on the front edge. | static | `prop_lounge_bench_01.png` |
| 2F | Vending machine | 1×1, tall | Navy body, plain unlabeled cans behind glass, softly lit panel, coin slot. | idle 1f + glow 2f | `prop_lounge_vending_01.png`, `prop_lounge_vending_glow_01..02.png` |
| 2F | Water cooler | 1 tile, slim | Pale blue bottle, paper cups. | static | `prop_lounge_watercooler_01.png` |
| 2F | Reception counter | 1×2 tiles | Small wooden counter, number-ticket dispenser with a blank ticket, service bell. | static | `prop_lounge_reception_01.png` |
| 2F | Now-serving board | wall | Dark grey frame, blank LED segment panels (no digits). | unlit, lit | `prop_lounge_numberboard_01..02.png` |
| 2F | Magazine rack | 1 tile | Wooden rack, magazines with blank covers. | static | `prop_lounge_magazinerack_01.png` |
| 2F | Floor indicator | wall, above the elevator | Brushed-steel plate, blank display window, small arrow light. | off, on | `prop_floor_indicator_off_01.png`, `prop_floor_indicator_on_01.png` |
| 2F | Wall TV | wall | Flat TV with a soft blurred landscape, thin bezel. | 2f shimmer | `prop_lounge_tv_01..02.png` |
| 2F | Umbrella stand | ½ tile | Metal stand with two folded plain umbrellas, beside the elevator. | static | `prop_lounge_umbrellastand_01.png` |
| 3F | Wood / tatami tiles | 64×32 tile | A: honey-wood boards. B: tatami with a dark cloth border. Seamless. | static | `tile_floor_wood_a.png`, `tile_floor_tatami_a.png` |
| 3F | Armchair + low table | 1 tile + ½ tile | Deep fabric armchair in muted navy, small low table with a closed book. | static | `prop_reading_armchair_01.png` |
| 3F | Bookshelf | 1 tile, tall | Tall wooden shelf, books with plain spines. | static | `prop_reading_bookshelf_01.png` |
| 3F | Tatami nap corner | 2×1 tiles | Raised tatami platform, three flat zabuton cushions, low shoji screen behind. | static | `prop_reading_zabuton_01.png` |

**Accept when.**
- [ ] The floor concept matches the office's camera, room size and wall height.
- [ ] A seated or napping salaryman (32×48) reads clearly on every bench, chair and the tatami.
- [ ] Signs, tickets, boards and spines carry no readable text.
- [ ] Animated props share every non-moving pixel across frames.

Final files go in `App/Resources/Sprites/` beside the office art. `WaitingRoomScene` draws placeholders until the lounge art is wired in.

## 4. Claude Design — UI screens and design tokens

Claude Design is the right tool for **layout, hierarchy and tokens**. It is not the tool for final pixel sprites — use its output as the spec the SwiftUI code follows, and drop the pixel assets from §3 into the placeholders.

### 4.1 How to brief it (paste once at the start of the project)

```text
I'm designing Kaisha, a native macOS menu bar app (SwiftUI + SpriteKit) that shows each of my running AI coding agent sessions as a salaryman at a desk in a small isometric pixel-art Japanese office. I'm the 部長 (department head); my desk is at the front. Agents walk to my desk holding a document when they need my approval (hanko stamp), raise a hand when they have a question, sit typing when coding, stand at the copier when running commands, and doze (inemuri) when idle.

Surfaces:
1) menu bar icon with a "needs you" count badge and a dropdown;
2) an always-on-top floating office panel (960x640 pt, pixel art at 2x of a 480x320 canvas), with a "time card" usage strip;
3) hover cards over each desk;
4) Settings, including an opt-in "Enhanced Mode" that edits ~/.claude/settings.json (needs a clear consent screen with a diff preview and one-click uninstall);
5) WidgetKit widgets in small, medium and large.

Visual language: warm, calm Japanese office; pixel-art scene inside clean native macOS chrome. Pixel font for in-scene labels (DotGothic16); system font (SF Pro) for UI chrome. Status colors are reserved: red = needs you, amber = waiting on PR, green = done / CI passing, cyan = monitor glow; sakura pink is decorative only. Never rely on color alone — always pair with an icon or text. Support light and dark mode and Reduce Motion.

[Paste PRD §5 user journeys and §6 functional requirements here.]
[REF: docs/art/references/<locked scene concept>] — the office scene's palette and mood.
```

### 4.2 Office panel (floating window)

```text
Design the floating office panel: 960x640 pt, macOS non-activating panel with a slim title bar (title "Kaisha", pin/always-on-top toggle, compact-mode toggle, settings gear). Main area: the 480x320 pixel-art office at 2x (use a placeholder rectangle labeled "OFFICE SCENE 480x320 @2x"). Bottom strip, 72 pt tall: the time-card usage strip with (a) 5-hour limit as a "shift" bar with % used and "punch-out in 2h 14m" countdown, (b) weekly limit as a 7-day calendar bar with % used and reset day, (c) an "expense slip" with today's tokens and estimated cost. Show states: normal; 2 agents need you (red count chip in the title bar); Enhanced Mode off (usage strip shows "Enable Enhanced Mode to see plan limits" with a button). Also design compact mode: 640x400 pt (320x200 scene at 2x), usage strip collapses to two thin bars.
```

### 4.3 Hover card

```text
Design a hover card, about 280x160 pt, anchored above a desk in the office scene. Content: session name (bold), repo/branch (monospace, truncated middle), current activity with icon (e.g. "Editing PRD.md", "Running npm test", "Waiting for your approval"), elapsed time in this state, tokens this session, context used % as a small bar, PR chip if any (number + CI state icon). Variants: coding, needs permission (red accent + "Click to open session" hint), waiting on PR (amber), idle, error. Light and dark mode.
```

### 4.4 Menu bar dropdown

```text
Design the menu bar dropdown (SwiftUI MenuBarExtra, window style), 320 pt wide. Top: "2 need you" header with red chip. List of sessions grouped: Needs you · Working · Waiting on PR · Idle. Each row: tiny 16x16 pixel avatar (tie color = project), session name, one-line activity, elapsed. Click a row focuses that session. Footer: two compact usage bars (5-hour, weekly) with reset times, then "Show Office" (⌘O), "Settings…", "Quit". Empty state when no sessions are running: the bucho's empty office with "No agents at work".
```

### 4.5 Settings and Enhanced Mode consent

```text
Design a macOS Settings window (tabs: General, Office, Notifications, Enhanced Mode, About). Enhanced Mode tab: explanation of what it adds (live per-tool animation, plan-limit bars, PR status) and exactly what it changes. A consent sheet with: (1) a side-by-side or unified diff preview of ~/.claude/settings.json showing the added hook entries and the status-line wrapper, (2) a note that the existing status line keeps working, (3) "A backup will be saved to …" path, (4) buttons "Cancel" and "Enable Enhanced Mode". Installed state shows a green "Active" label, last event received time, and a destructive-styled "Remove Enhanced Mode" button that restores the backup. General tab: launch at login, panel always on top, scale (1x/2x/3x), idle-nap threshold (minutes). Notifications tab: notify when an agent needs me, CI failed, turn done; sound on/off.
```

### 4.6 Widgets

```text
Design WidgetKit widgets for macOS in three families (sizes approximate; verify in Xcode previews): small 170x170 pt, medium 364x170 pt, large 364x382 pt. Small: big "needs you" count + 3 mini pixel desks with status bubbles. Medium: 6 mini desks in a row/grid with name labels + two usage bars (5-hour, weekly) with reset times. Large: full static office snapshot (placeholder 340x226) + time card (5-hour, weekly, today's tokens/cost). Show light, dark and tinted/accented rendering modes. All text legible at widget scale; no animation (widgets are static snapshots).
```

### 4.7 Design tokens (ask for these explicitly)

```text
Output the design tokens as a Markdown table I can paste into code, with columns: token name | light value | dark value | usage. Include: colors (background, surface, surface-raised, text-primary, text-secondary, separator, status-needs-you, status-waiting-pr, status-done, status-error, glow-cyan, accent-sakura), spacing scale (4-pt base), corner radii, type scale (SF Pro sizes/weights for UI; DotGothic16 sizes for in-scene labels at 1x/2x), shadow/elevation for the panel and hover card, animation durations (hover in/out, alert pulse). Status colors must meet WCAG 2.2 AA contrast against both surfaces when used for text or icons.
```

Save the table to `docs/art/design-tokens.md` once approved; the app's `Theme.swift` will mirror it.

### 4.8 App icon concepts

```text
Give me 4 macOS app icon concepts for Kaisha (会社), following the macOS icon grid: (A) red hanko seal with 会, (B) tiny salaryman at an isometric desk with a glowing monitor, (C) isometric office building with one lit window, (D) a time card punched with a hanko mark. Pixel-art inside the squircle, warm cream/navy palette, strong silhouette readable at 16 px. No Anthropic/Claude marks.
```
Pick one, then produce the final via §3.8.

---

## 5. Animation tips for AI-generated frames

1. **Generate the whole strip in one image.** Separate generations per frame drift in proportions and palette. Ask for N frames in one row on a fixed 32×48 grid with 1 px grid lines.
2. **Lock identity.** Always attach the accepted base turnaround as a reference. Reuse the same seed (if the tool exposes one) across all strips; log it.
3. **Over-generate, then pick.** Run 4–8 variants per strip; keep the one with the steadiest anchor and silhouette, even if some frames need redrawing.
4. **Expect to redraw.** Typically keep the key poses (frames 1 and N/2+1) and redraw in-betweens by hand with onion skin on.
5. **Anchor discipline.** Before touching pixels, add a guide layer marking (16, 4) in every frame. Feet must sit on it (walk excepted).
6. **Small motions read best.** At 32×48, a 1–2 px movement is enough. Big swings look jittery at 10 fps.
7. **Hold frames via timing, not duplicates.** Set per-frame duration in Aseprite (e.g., bow frame 4 held 300 ms) instead of exporting duplicate frames; record the timings in the asset table (§8) so code matches.
8. **Test in context.** Drop the strip into the tile test scene at 1× and 2× before calling it done.

---

## 6. Cleanup and export checklist (Aseprite)

Per asset:

- [ ] Downscale generator output to 1× with **nearest neighbor** (find the true pixel size first; e.g., 8× → 12.5%).
- [ ] **Sprite → Color Mode → Indexed** using `docs/art/kaisha-palette.gpl`. Palette locked.
- [ ] Hair / suit / tie painted only with their reserved swap slots.
- [ ] Remove every anti-aliased / stray in-between pixel along outlines.
- [ ] Selective outline: 1 px dark, lighter on lit (top-left) edges.
- [ ] Canvas size exact (32×48 per character frame; tile/prop footprints per §3).
- [ ] Anchor guide checked (characters: feet at (16, 4)).
- [ ] Transparent background; no semi-transparent pixels (alpha is 0 or 255).
- [ ] Export: **File → Export Sprite Sheet → Output: separate files**, `{entity}_{action}_{dir}_{frame:02}.png` / `tile_<name>_<variant>.png` / `prop_<name>_<state>_<frame:02>.png` / `ui_<name>.png`.
- [ ] PNG-32, sRGB, no embedded color profile other than sRGB.
- [ ] Copy into the right atlas folder. These are plain SpriteKit `.atlas` folders: drop the PNGs in with no `Contents.json`, and Xcode compiles each folder into a texture atlas.

| Asset type | Destination |
|---|---|
| Characters | `App/Resources/Sprites/Characters.atlas/` |
| Tiles + props | `App/Resources/Sprites/Office.atlas/` |
| Bubbles, badges, seal, time-card pieces | `App/Resources/Sprites/UI.atlas/` |
| App icon, menu bar icon | `App/Resources/Assets.xcassets/` |

`Characters.atlas` ships with script-generated placeholder frames (`python3 -I -B scripts/sprites/generate_placeholders.py`). Each placeholder carries a `kaisha-placeholder-generator` PNG text marker. To replace a placeholder, overwrite it with a final frame of the same name. The generator never touches a frame without the marker, and the checker reports how many final and placeholder frames remain.

- [ ] Keep the `.aseprite` source next to the reference log entry (store under `docs/art/source/`, Git LFS optional later).
- [ ] Run `scripts/check-sprites.sh`. It also runs in pre-commit and CI, and checks:
  - the palette (32 colors max) and the swap map against each other;
  - every character frame named in §3.5/§8.4 is present, with complete clips only (a later base such as `ol_*` is all or nothing);
  - PNG-32, 32×48 frames, alpha 0 or 255;
  - feet on row 43 from the top, centered on x = 16 (walk is exempt from centering);
  - every pixel color is in `kaisha-palette.gpl`;
  - tile, prop and UI names in the other atlases.

---

## 7. Legal and provenance

- **Commercial rights.** Kaisha is planned for sale. Before using any generator, confirm its terms grant you commercial use of outputs on your plan; record the tool + plan in the provenance log. If a tool's terms are unclear, use it for concepts only and redraw finals by hand.
- **No copying.** Do not reproduce characters, layouts, logos or distinctive assets from existing games, films, anime or brands. Do not name specific games, studios or artists in prompts. Describe qualities instead.
- **References are for mood/palette/proportion only.** Each reference gets a provenance row with its source and license.
- **Fonts.** DotGothic16 (SIL Open Font License) or PixelMplus (M+ FONTS license) — both allow commercial use and embedding; keep their license files in the repo when added.
- **Palettes.** ENDESGA 32 and other Lospec palettes are free to use; note which one you started from.
- **Trademarks.** No Anthropic or Claude logos, marks or look-alike shapes anywhere in the art, icon or UI. Text may say "for Claude Code" (nominative use) in the About screen only.
- **Log everything you keep.** Prompt ID, tool, seed, date, and which file it became — in `docs/art/references/README.md`.

---

## 8. Asset checklist

Frame timings are defaults at 10 fps unless noted; record any custom per-frame holds.

### 8.1 Style + palette

| ☐ | Asset | File(s) | Size | Frames |
|---|---|---|---|---|
| ☐ | Scene concept (reference only) | `docs/art/source/scene_concept_v1.png` | 480×320 | 1 |
| ☐ | Palette | `docs/art/kaisha-palette.gpl` | 32 colors | — |
| ☐ | Design tokens | `docs/art/design-tokens.md` | — | — |

### 8.2 Tiles

| ☐ | Asset | File(s) | Size | Frames |
|---|---|---|---|---|
| ☐ | Carpet floor A/B/C | `tile_floor_carpet_a.png`, `_b`, `_c` | 64×32 | 1 each |
| ☐ | Wall left/right plain | `tile_wall_left_plain.png`, `tile_wall_right_plain.png` | 1 tile × 96 h | 1 each |
| ☐ | Wall corners | `tile_wall_left_corner.png`, `tile_wall_right_corner.png` | 1 tile × 96 h | 1 each |
| ☐ | Window day/dusk/night | `tile_window_left_day.png`, `_dusk`, `_night` | 1 tile × 96 h | 1 each |

### 8.3 Props

| ☐ | Asset | File(s) | Footprint | Frames |
|---|---|---|---|---|
| ☐ | Desk + monitor | `prop_desk_off_01.png`, `prop_desk_on_01.png`, `prop_desk_glow_01.png` | 2×1 | 1 each |
| ☐ | Office chair | `prop_chair_sw_01.png`, `prop_chair_ne_01.png` | 1 | 1 each |
| ☐ | Low partition | `prop_partition_static_01.png` | 1 | 1 |
| ☐ | Filing cabinet | `prop_filing_static_01.png` | 1 | 1 |
| ☐ | Copier | `prop_copier_idle_01.png`, `prop_copier_run_01..03.png` | 1 | 1 + 3 |
| ☐ | Shredder | `prop_shredder_idle_01.png`, `prop_shredder_run_01..04.png` | 1 | 1 + 4 |
| ☐ | Tea station | `prop_teastation_static_01.png`, `prop_teastation_steam_01..02.png` | 1 | 1 + 2 |
| ☐ | Wall clock | `prop_clock_static_01.png` | wall | 1 |
| ☐ | Time-card machine + rack | `prop_timecard_static_01.png` | wall/1 | 1 |
| ☐ | Circulation tray | `prop_tray_empty_01.png`, `prop_tray_one_01.png`, `prop_tray_many_01.png` | 1 | 1 each |
| ☐ | Bucho desk | `prop_buchodesk_static_01.png` | 3×1 | 1 |
| ☐ | Whiteboard | `prop_whiteboard_static_01.png` | wall/1 | 1 |
| ☐ | Potted plant | `prop_plant_static_01.png` | 1 | 1 |
| ☐ | Ceiling light | `prop_ceilinglight_static_01.png` | overlay | 1 |
| ☐ | Elevator door | `prop_elevator_closed_01.png`, `prop_elevator_open_01..03.png` | wall/1 | 1 + 3 |
| ☐ | Wall calendar | `prop_calendar_static_01.png` | wall | 1 |
| ☐ | Daruma | `prop_daruma_static_01.png` | shelf | 1 |
| ☐ | Sakura vase | `prop_sakuravase_static_01.png` | shelf | 1 |

### 8.4 Characters (salaryman base, 32×48)

| ☐ | Animation | File(s) | Facing | Frames | State |
|---|---|---|---|---|---|
| ☐ | Base turnaround (reference) | `salaryman_base_sw_01.png`, `salaryman_base_ne_01.png` | SW, NE | 1 each | — |
| ☐ | sit_idle | `salaryman_sitidle_sw_01..02.png` | SW | 2 | idle (short) |
| ☐ | sit_typing | `salaryman_typing_sw_01..04.png` | SW | 4 | coding |
| ☐ | sit_thinking | `salaryman_thinking_sw_01..04.png` | SW | 4 | thinking |
| ☐ | stand_copier | `salaryman_copier_ne_01..04.png` | NE | 4 | running command |
| ☐ | stand_filing | `salaryman_filing_ne_01..04.png` | NE | 4 | reading / searching |
| ☐ | walk | `salaryman_walk_sw_01..06.png`, `salaryman_walk_ne_01..06.png` | SW, NE | 6 each | moving, enter/exit |
| ☐ | stand_hanko_request | `salaryman_hankorequest_sw_01..02.png` | SW (mirrored to SE) | 2 | needs permission |
| ☐ | raise_hand | `salaryman_raisehand_sw_01..02.png` | SW | 2 | question |
| ☐ | sit_wait_pr | `salaryman_waitpr_sw_01..02.png` | SW | 2 | waiting on PR |
| ☐ | sip_tea | `salaryman_siptea_sw_01..06.png` | SW | 6 | idle |
| ☐ | nap_inemuri | `salaryman_nap_sw_01..04.png` | SW | 4 | idle > 15 min |
| ☐ | bow | `salaryman_bow_sw_01..06.png` | SW | 6 | turn done |
| ☐ | sweat_panic | `salaryman_sweat_sw_01..04.png` | SW | 4 | error |
| ☐ | shred | `salaryman_shred_ne_01..04.png` | NE | 4 | compacting |
| ☐ | stare_clock | `salaryman_stareclock_ne_01..02.png` | NE | 2 | rate-limited |

Later bases (same animation list, same naming with a different `{entity}`): ☐ `ol_*` (OL, v1.1) · ☐ `kohai_*` (28×40, v2, subagents).

### 8.5 UI overlays and panel pieces

| ☐ | Asset | File | Size |
|---|---|---|---|
| ☐ | Alert bubble "!" (red) | `ui_bubble_alert.png` | 16×16 |
| ☐ | Question bubble "?" (red-orange) | `ui_bubble_question.png` | 16×16 |
| ☐ | Thinking bubble "…" (white) | `ui_bubble_thinking.png` | 16×16 |
| ☐ | Zzz | `ui_zzz.png` | 16×12 |
| ☐ | Sweat drop | `ui_sweat.png` | 6×8 |
| ☐ | CI badge pending (⏳ amber) | `ui_badge_ci_pending.png` | 12×12 |
| ☐ | CI badge pass (✓ green) | `ui_badge_ci_pass.png` | 12×12 |
| ☐ | CI badge fail (✗ red) | `ui_badge_ci_fail.png` | 12×12 |
| ☐ | Hanko seal 承認 | `ui_seal_shonin.png` | 16×16 |
| ☐ | Desk name plate | `ui_nameplate.png` | 24×8 |
| ☐ | Time card | `ui_timecard.png` | 64×96 |
| ☐ | Shift bar frame | `ui_shiftbar_frame.png` | 96×10 |
| ☐ | Calendar week strip | `ui_calendar_week.png` | 112×20 |
| ☐ | Expense slip | `ui_expense_slip.png` | 48×64 |

### 8.6 UI screens (Claude Design deliverables)

| ☐ | Screen | Size | Source prompt |
|---|---|---|---|
| ☐ | Office panel (normal, needs-you, Enhanced off) | 960×640 pt | §4.2 |
| ☐ | Office panel compact | 640×400 pt | §4.2 |
| ☐ | Hover card (5 variants) | ~280×160 pt | §4.3 |
| ☐ | Menu bar dropdown (+ empty state) | 320 pt wide | §4.4 |
| ☐ | Settings tabs + Enhanced Mode consent sheet | native | §4.5 |
| ☐ | Widget small / medium / large | 170×170 · 364×170 · 364×382 pt | §4.6 |
| ☐ | App icon concepts (4) | 1024 px | §4.8 |

### 8.7 Icons

| ☐ | Asset | File | Size |
|---|---|---|---|
| ☐ | App icon | `AppIcon.appiconset` | 16–1024 @1x/@2x |
| ☐ | Menu bar icon (template) | `MenuBarIcon.png`, `MenuBarIcon@2x.png` | 18×18, 36×36 |

### 8.8 Waiting-room floors (§3.9)

| ☐ | Asset | File(s) | Footprint | Frames |
|---|---|---|---|---|
| ☐ | 2F carpet A/B | `tile_floor_lounge_a.png`, `tile_floor_lounge_b.png` | 64×32 | 1 each |
| ☐ | 2F tall window | `tile_window_lounge_day.png`, `_dusk`, `_night` | 2 tiles × 96 h | 1 each |
| ☐ | Bench | `prop_lounge_bench_01.png` | 3×1 | 1 |
| ☐ | Vending machine | `prop_lounge_vending_01.png`, `prop_lounge_vending_glow_01..02.png` | 1 | 1 + 2 |
| ☐ | Water cooler | `prop_lounge_watercooler_01.png` | 1 | 1 |
| ☐ | Reception counter | `prop_lounge_reception_01.png` | 1×2 | 1 |
| ☐ | Now-serving board | `prop_lounge_numberboard_01..02.png` | wall | 2 |
| ☐ | Magazine rack | `prop_lounge_magazinerack_01.png` | 1 | 1 |
| ☐ | Floor indicator | `prop_floor_indicator_off_01.png`, `prop_floor_indicator_on_01.png` | wall | 1 each |
| ☐ | Wall TV | `prop_lounge_tv_01..02.png` | wall | 2 |
| ☐ | Umbrella stand | `prop_lounge_umbrellastand_01.png` | ½ | 1 |
| ☐ | 3F wood / tatami tiles (planned) | `tile_floor_wood_a.png`, `tile_floor_tatami_a.png` | 64×32 | 1 each |
| ☐ | 3F armchair + table (planned) | `prop_reading_armchair_01.png` | 1 + ½ | 1 |
| ☐ | 3F bookshelf (planned) | `prop_reading_bookshelf_01.png` | 1 | 1 |
| ☐ | 3F tatami nap corner (planned) | `prop_reading_zabuton_01.png` | 2×1 | 1 |
