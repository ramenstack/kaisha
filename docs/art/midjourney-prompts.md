# Midjourney prompts for Kaisha's art

Copy-paste Midjourney prompts for every tile, prop, sprite and icon in the art spec, in a clean, minimal pixel-art style, for the current office (two desk islands in an L) and the 2F waiting room. File names, sizes, frame counts and the palette come from the [art prompt guide](prompt-guide.md) (§1.1, §3 and §8); the layouts come from the code (`App/Office/OfficeLayout.swift`, `App/WaitingRoom/WaitingRoomScene.swift`). Updated 2026-12-01.

## How to use

1. Work top to bottom: style lock, tiles, office props, the salaryman base, animations, UI pieces and icons, then the waiting room. Each step's images become references for the next.
2. Copy a whole prompt block with its copy button. The parameters at its end (`--ar`, `--no` and the rest) are part of the prompt. Replace its placeholders, add nothing else, and run it in Midjourney.
3. Keep the best image, clean it in Aseprite (see "After each job"), and export it under the file name shown above the prompt.
4. Tick it off in the progress checklist at the end.

| Placeholder | What it is | Made in |
|---|---|---|
| `<SCENE_URL>` | Your accepted office concept, uploaded to Midjourney | Style lock |
| `<BASE_URL>` | Your cleaned salaryman turnaround sheet, uploaded | The salaryman base |
| `<LOUNGE_URL>` | Your accepted 2F waiting-room concept, uploaded | Waiting room |
| `<READING_URL>` | Your accepted 3F reading-room concept, uploaded | Reading room (planned) |

Until you have an image, delete its parameter (`--sref <SCENE_URL> --sw 200`, for example) from the prompt.

> **Midjourney drafts; Aseprite finishes.** Midjourney can't produce a clean 1× pixel grid, exact sizes (64×32 tiles, 32×48 frames), transparent backgrounds or identical pixels across animation frames. Use it for design, palette, poses and mood. Then downscale with nearest-neighbor, index to `docs/art/kaisha-palette.gpl` and clean every sprite by hand. `scripts/check-sprites.sh` has the final word.

## Setup and parameters

- **Settings.** Choose Version 7 in Midjourney's settings, turn on Raw mode, keep Stylize low and turn personalization off, so your taste profile doesn't add detail. The prompts also carry these as parameters.
- **Privacy.** Kaisha is unreleased. If your plan includes Stealth mode, turn it on. Check Midjourney's current plans and terms for that, and for commercial-use rights, before you start.
- **Originality.** Never name a game, studio, film or artist in a prompt, and never write "in the style of …". The prompts describe qualities instead; the art guide's §7 applies.
- **Provenance.** Log every image you keep (prompt, job ID, seed, date) in `docs/art/references/README.md`.

### The look: clean and minimal

- Flat color areas: one base tone and one shade per surface, little or no dithering, no surface texture.
- Few, simple props. Plain walls. Generous empty floor.
- Soft, even light from the top-left; short shadows to the bottom-right.
- Clear silhouettes and a restrained palette: warm greige walls, grey-blue carpet, honey wood, navy suits, white shirts, cyan monitor glow.
- Red, amber and green are status colors only. Reject any draft that uses them as decoration.

Reject drafts with clutter: paper piles, extra plants, posters, signage, cables, busy carpet or noisy texture.

### Style words (already in the prompts: don't add them)

Every scene, prop, sprite and icon prompt already ends with these words. Don't paste them in front of a prompt. The floor textures leave them out on purpose: "isometric" turns a texture into a room.

> clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left

### Negative list (already in every `--no`)

> text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field

Props and scenery add `brand, label, red, orange, green`, except where an asset needs one of those colors (the hanko, the copier's scan light, the sage carpet and the plant). Floor textures swap `texture` for `noise, busy pattern`, because the texture is what you want there. They also add what would turn them into a room: `room, wall, furniture, isometric, perspective, sky, stars` and the like. The UI pieces and icons use a shorter list, since their status colors and glyphs are the point.

### Parameters used here

| Parameter | Why |
|---|---|
| `--v 7` | The prompts are written for V7 and use V7's `--oref`. |
| `--style raw` | Raw mode: less of Midjourney's house look, follows the prompt more literally. Keep it on. |
| `--stylize 25` | Range 0–1000, default 100. Low keeps the art flat, literal and uncluttered. Try 0–50. |
| `--ar W:H` | Aspect ratio, whole numbers. 1:1 for one asset, 3:2 for scenes and sheets, 2:1 or 3:1 for pose rows, 4:3 for the turnaround. |
| `--sref URL --sw 200` | Style reference: your locked concept. `--sw` (0–1000, default 100) sets how strongly it applies. The floor textures use `--sw 50`, so they take the concept's colors without its room. |
| `--oref URL --ow 250` | Omni reference (V7 only): keeps your clean salaryman. `--ow` runs 1–1000 (default 100); raise it if the outfit drifts. |
| `--no a, b, c` | Negative prompt. Used instead of an "avoid" sentence, which Midjourney would read as things to include. Put it last. |
| `--tile` | Seamless repeating texture. Only on the four floor textures (two carpets, wood, tatami). |
| `--seed N` | Repeatable variations. Log it with the job ID. |
| `--chaos 0–100` | Variety across a grid. Keep it at 0–10 for assets. |

**Not used.** `--cref` (character reference) is a V6 parameter; V7 replaced it with `--oref`. Parameters change between versions: if you use a newer model, check Midjourney's parameter list for it before a big batch, and keep the character jobs on `--v 7` if `--oref` isn't supported there.

## Style lock: the office

One master image fixes the palette, mood and proportions. It's never shipped: it becomes `--sref <SCENE_URL>` for everything after it. Run it with no `--sref`, pick the best of a few grids, upscale it (Subtle) and upload it.

### The office layout (what the code draws)

The office is a 7 × 5 tile room on a 480×320 canvas. The back corner is at the top center; the back-right wall is 7 tiles long, the back-left wall 5. The two desk islands make an L along the walls.

| Where | What |
|---|---|
| Back-right wall (the window wall, it faces left) | Three windows onto the city. Near the back corner, against the wall: the filing cabinet, the copier and the shredder, in that order. Then the window island: six desks as three back-to-back pairs; the back row sits under the windows facing you, the front row faces the windows. |
| Back-left wall (it faces right) | The elevator in the back corner, where everyone arrives and leaves. The wall clock with the time-card machine under it. Then the wall island: six turned desks as three back-to-back pairs; the back row sits against the wall facing into the room (mirrored art), the front row faces the wall. |
| Middle | Open carpet: the aisles people walk along. |
| Front corner | The bucho's desk, turned to face the room. Kaisha writes 部長 on its name plate and "YOU" beside it. |
| Bottom edge | Flat dark background. Kaisha writes "+N in the break room" (left) and "待合室 · N waiting" (right) there. |

### Office concept

**Export:** reference only → `docs/art/references/ref_scene_01_<desc>.png` · 480×320 at 1× (downscale from the upscale)

```text
isometric view of a small Japanese office room from above, back corner at the top center, two walls and open front edges. Back-right wall: three wide windows onto a plain city skyline; near the back corner, a grey filing cabinet, a copier and a small shredder side by side against the wall; under the other windows, six desks in two back-to-back rows of three. Back-left wall: closed steel elevator doors in the back corner, a round white wall clock above a small time-card machine, then six desks in two back-to-back rows of three along the wall. The two desk groups form an L around open grey-blue carpet. Front corner: one larger dark-wood desk turned to face the room, with a small red hanko stamp. Four salarymen in navy suits at desks, monitors glowing cyan. Plain flat dark charcoal background outside the room, empty. calm tidy Japanese office, few objects, plain walls, generous empty floor, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 3:2 --v 7 --style raw --stylize 25 --no text, letters, numbers, logo, watermark, clutter, stars, outer space, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, ceiling, plants, posters, shelves, partitions, paper piles
```

Accept when:

- The L reads at a glance: wall island on the left, window island on the right, filing cabinet, copier and shredder in the back corner, the bucho's desk at the front.
- Most of the middle is open carpet; the walls carry only the windows, the elevator and the clock.
- The floor reads as 64×32 diamonds under an Aseprite grid, and the palette reduces to 32 colors or fewer.
- No decorative red, amber or green: the hanko is the only red.

Then fold its palette into `docs/art/kaisha-palette.gpl`, keeping the eight `swap-*` slots and every slot name.

## Tiles: floor, walls, windows

Tiles define the grid; everything else sits on them.

**Floors are flat textures, not rooms.** The four floor prompts (the office carpet here, then the lounge carpet, wood and tatami) ask for a flat swatch seen from straight above. They leave out the isometric style words on purpose. Copy each block whole, parameters included, and add nothing in front of it. With "isometric", "dimetric" or "office" added, Midjourney draws a room instead of a floor.

Make the 64×32 diamonds from the swatch in Aseprite:

1. Downscale the swatch with nearest-neighbor and index it to `docs/art/kaisha-palette.gpl`.
2. Crop an area: a plain one for variant A, one across a single seam for B. Scale it to 45×45.
3. Rotate it 45°, then halve its height. That gives a 64×32 diamond with the seam running along the tile edge. Clean the seam into even 2:1 steps.

The office carpet is nearly one color, so painting the diamonds straight in Aseprite (the base color plus a faint seam) works just as well.

### Office carpet

**Export:** `tile_floor_carpet_a.png`, `tile_floor_carpet_b.png`, `tile_floor_carpet_c.png` · 64×32 each · cut three diamonds; paint B's faint seam and C's faint wear by hand

```text
top-down flat texture of plain grey-blue carpet tiles, square tiles in a straight grid with faint thin seams, almost one flat color, fills the whole image edge to edge, seen from straight above, simple pixel art, crisp square pixels, flat colors, restrained palette --tile --ar 1:1 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 50 --no text, letters, numbers, logo, watermark, room, wall, floor plan, furniture, desk, chair, door, window, plant, person, isometric, perspective, shadow, sky, stars, border, frame, noise, busy pattern, dithering, gradient, blur, 3d render, photo, painterly, depth of field
```

### Wall segments

**Export:** `tile_wall_left_plain.png`, `tile_wall_right_plain.png`, `tile_wall_left_corner.png`, `tile_wall_right_corner.png` · one tile wide × 96 px tall

```text
isometric office wall pieces on one sheet: a plain wall facing right, a plain wall facing left and two corner pieces, warm greige paint, thin darker skirting board, nothing hanging on the walls, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 3:2 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field
```

### Office window: day, dusk, night

**Export:** `tile_window_left_day.png`, `tile_window_left_dusk.png`, `tile_window_left_night.png` · same footprint as a wall segment · for the back-right wall, which faces left

```text
one isometric office window for a wall facing left, shown three times side by side: day with a pale blue sky and plain light grey block towers, dusk with a soft orange-pink sky and dark towers with a few lit windows, night with a deep navy sky and small warm lit windows, thin metal frame, plain glass, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 3:2 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, landmark, signage, blinds, curtains
```

Accept when:

- The carpet draft is a flat texture that fills the frame: no room, walls, furniture, sky or stars. If you get a room, check that you copied the whole block and added nothing in front of it. If it still happens, delete `--sref <SCENE_URL> --sw 50`.
- Carpet tiles repeat seamlessly in a 6×6 test grid.
- Walls meet the floor on the 2:1 line with no gaps.
- Day, dusk and night share every frame pixel; only the glass changes (paste the frame in Aseprite).

## Office props

One prop per job. Frames and states (the copier's scan light, the shredder's strips, the elevator opening, the monitor glow) are easiest to make by editing the cleaned 1× sprite in Aseprite.

The current layout places eight props: the employee desks, the bucho's desk, the filing cabinet, the copier, the shredder, the wall clock, the time-card machine and the elevator. The rest are optional extras. Their names stay in the spec, but add one or two at most, if any.

Accept when (every prop):

- The footprint matches the grid on the tile test scene, and the contact shadow falls bottom-right.
- Nothing extra on or around the prop: no papers, mugs, cables or stickers.
- Multi-frame props share every non-moving pixel.
- No readable text, logos or status colors, except the hanko's red and the copier's green scan light.

### Employee desk and monitor

**Export:** `prop_desk_off_01.png`, `prop_desk_on_01.png`, `prop_desk_glow_01.png` · 2×1 tiles in the spec (the current placeholder desks are about 1 × ½ tile; see the art guide §3.3) · monitor off, on and cyan glow · 12 desks in two islands; the wall island uses it mirrored

```text
a single small isometric wooden office desk with one flat monitor and a keyboard, nothing else on it, one object only, small contact shadow to the bottom-right, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, papers, mug, cables, red, orange, green
```

### Bucho's desk

**Export:** `prop_buchodesk_static_01.png` · 3×1 tiles in the spec (the placeholder is about ¾ × 1¼ tiles, turned) · static · front corner, turned to face the room

```text
a single isometric dark-wood desk for a department head, a little larger than a staff desk, with a blank name plate, a small red hanko stamp and an ink pad, nothing else on it, one object only, small contact shadow to the bottom-right, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, papers, figurine, orange, green
```

### Filing cabinet

**Export:** `prop_filing_static_01.png` · 1 tile · static · window wall, nearest the back corner

```text
a single isometric four-drawer grey steel filing cabinet, drawers closed, plain handles, one object only, small contact shadow to the bottom-right, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, papers, red, orange, green
```

### Photocopier

**Export:** `prop_copier_idle_01.png`, `prop_copier_run_01..03.png` · 1×1 tile, tall · idle 1 frame + run 3 frames (a green scan light sweeps left to right; paint it in Aseprite) · window wall, between the filing cabinet and the shredder

```text
a single isometric office photocopier, plain light grey body, flat lid, small control panel, one paper tray, one object only, small contact shadow to the bottom-right, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, papers, red, orange
```

### Shredder

**Export:** `prop_shredder_idle_01.png`, `prop_shredder_run_01..04.png` · 1 tile · idle 1 frame + run 4 frames (paper strips fall; paint them in Aseprite) · window wall, third in the row, beside the window island

```text
a single small isometric office paper shredder on a plain charcoal bin, no paper, one object only, small contact shadow to the bottom-right, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, red, orange, green
```

### Wall clock

**Export:** `prop_clock_static_01.png` · wall-mounted · static · left wall, above the time-card machine (the rate-limit clock)

```text
a single round white analog wall clock on a wall facing right, isometric angle, plain face without numbers, thin dark rim, two simple hands, one object only, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, red, orange, green
```

### Time-card machine

**Export:** `prop_timecard_static_01.png` · wall / 1 tile · static · left wall, under the wall clock, between the elevator and the wall island

```text
a single small isometric beige time-clock machine with a card slot, and a slim wall rack of three blank cards beside it, one object only, small contact shadow to the bottom-right, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, red, orange, green
```

### Elevator door

**Export:** `prop_elevator_closed_01.png`, `prop_elevator_open_01..03.png` · wall, 1 tile · closed 1 frame + open 3 frames · left wall, in the back corner; the same door on 2F

```text
closed brushed-steel elevator double doors set in a wall facing right, isometric view, plain steel frame, one small call button, one object only, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, sign, red, orange, green
```

### Optional: office chair

**Export:** `prop_chair_sw_01.png`, `prop_chair_ne_01.png` · 1 tile · static · not placed: the current layout draws no chairs, and the seated poses don't include one

```text
a single simple black office chair shown twice, facing front-left and facing back-right, isometric view, small contact shadow to the bottom-right, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 3:2 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, red, orange, green
```

### Optional: low partition

**Export:** `prop_partition_static_01.png` · 1 tile · static · not placed: the islands are open back-to-back pairs

```text
a single plain grey isometric office partition panel, chest height, one object only, small contact shadow to the bottom-right, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, pins, papers, red, orange, green
```

### Optional: tea station

**Export:** `prop_teastation_static_01.png`, `prop_teastation_steam_01..02.png` · 1 tile · static (+ 2 steam frames) · not placed

```text
a single small isometric counter with an electric hot-water pot and two plain cups, nothing else, one object only, small contact shadow to the bottom-right, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, red, orange, green
```

### Optional: circulation tray

**Export:** `prop_tray_empty_01.png`, `prop_tray_one_01.png`, `prop_tray_many_01.png` · 1 tile · empty, one, many · not placed

```text
a single isometric wire document tray on a small plain side table, a few flat sheets in the tray, one object only, small contact shadow to the bottom-right, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, red, orange, green
```

### Optional: whiteboard

**Export:** `prop_whiteboard_static_01.png` · wall / 1 tile · static · not placed

```text
a single isometric blank whiteboard on a simple stand, clean white surface, one object only, small contact shadow to the bottom-right, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, scribbles, red, orange, green
```

### Optional: ceiling light

**Export:** `prop_ceilinglight_static_01.png` · overlay · static · not placed

```text
a soft rectangular pool of light on an office floor from a ceiling panel above, isometric view, one flat pale tone with a crisp edge, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, restrained palette of warm greige, grey-blue, honey wood, navy and white --ar 1:1 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, lamp, fixture, red, orange, green
```

### Optional: wall calendar

**Export:** `prop_calendar_static_01.png` · wall-mounted · static · not placed

```text
a single plain paper wall calendar on a wall facing right, isometric angle, empty grid with one row softly tinted, one object only, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, red, orange, green
```

### Optional: daruma

**Export:** `prop_daruma_static_01.png` · shelf item · static · not placed. Its red competes with the status red; skip it unless the room feels empty.

```text
a single small round red daruma doll with a plain white face and one painted eye, simple shapes, one object only, small contact shadow to the bottom-right, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, pattern, orange, green
```

### Optional: sakura vase

**Export:** `prop_sakuravase_static_01.png` · shelf item · static · not placed

```text
a single slim plain white vase with one cherry-blossom branch and a few pale pink blossoms, one object only, small contact shadow to the bottom-right, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, red, orange, green
```

The potted plant (`prop_plant_static_01.png`) is optional in the office and placed on 2F; its prompt is in the waiting-room section.

## The salaryman base

Every animation and every palette variant comes from this one character. Generate until one design is right, clean it in Aseprite to two 32×48 cells, then upload the clean sheet: its URL is `<BASE_URL>`, the `--oref` for every animation.

### Turnaround: front-left and back-right

**Export:** `salaryman_base_sw_01.png`, `salaryman_base_ne_01.png` · two 32×48 cells (64×48 at 1×) · reference only, not loaded by the app

```text
character turnaround sheet of one original adult Japanese office worker, shown twice side by side: front-left three-quarter view and back-right three-quarter view, standing, head-to-body ratio about 1:2.5, slightly stylized, not chibi, short neat black hair, plain navy two-piece suit, white shirt, solid-color tie, black shoes, simple dot eyes, calm neutral expression, full body, simple clean shapes, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 4:3 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, anime eyes, hat, accessories, badge, pocket square, pattern, celebrity
```

Accept when:

- Feet centered at (16, 4) from the bottom-left of each cell.
- Hair, suit and tie painted only with their `swap-*` palette slots (test by swapping them in Aseprite).
- Flat color with one shade per area: no folds, patterns or accessories.
- Mirrors cleanly: nothing one-sided, such as a badge or a pocket square.

## Animations

Midjourney gives you key poses, not finished strips: it won't keep 32×48 cells, a fixed feet anchor or identical pixels between frames. Use each sheet as reference and draw the frames on the base in Aseprite with onion skinning. `--oref <BASE_URL>` keeps the character; raise `--ow` if the outfit drifts. Mirrors (front-right from front-left, back-left from back-right) are done in code; don't export them.

Accept when (every strip):

- Exactly the frame count, 32×48 each, after cleanup.
- Feet stay at (16, 4), except in the walk stride.
- Loops with no pop from the last frame to the first.
- The palette-swap test passes in every frame, and the pose reads as a silhouette at 1×.

### sitidle: 2 frames, front-left

**Export:** `salaryman_sitidle_sw_01..02.png` · Kaisha state: idle (short)

```text
pose sheet of the same office worker, 2 poses in one row, left to right: seated on an unseen chair, relaxed, shoulders rising slightly with each breath, facing front-left three-quarter view, same outfit, hair and proportions in every pose, full body, no furniture, isolated on a plain flat light grey background, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 2:1 --v 7 --style raw --stylize 25 --oref <BASE_URL> --ow 250 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, furniture, chair, desk, machine, motion blur, extra characters
```

### typing: 4 frames, front-left

**Export:** `salaryman_typing_sw_01..04.png` · Kaisha state: coding

```text
pose sheet of the same office worker, 4 poses in one row, left to right: seated, both hands typing on an unseen keyboard, head bobbing slightly, facing front-left three-quarter view, same outfit, hair and proportions in every pose, full body, no furniture, isolated on a plain flat light grey background, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 3:1 --v 7 --style raw --stylize 25 --oref <BASE_URL> --ow 250 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, furniture, chair, desk, machine, motion blur, extra characters
```

### thinking: 4 frames, front-left

**Export:** `salaryman_thinking_sw_01..04.png` · Kaisha state: thinking

```text
pose sheet of the same office worker, 4 poses in one row, left to right: seated, hand on chin, eyes looking up, head tilting slowly, facing front-left three-quarter view, same outfit, hair and proportions in every pose, full body, no furniture, isolated on a plain flat light grey background, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 3:1 --v 7 --style raw --stylize 25 --oref <BASE_URL> --ow 250 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, furniture, chair, desk, machine, motion blur, extra characters
```

### copier: 4 frames, back-right

**Export:** `salaryman_copier_ne_01..04.png` · Kaisha state: running a command

```text
pose sheet of the same office worker, 4 poses in one row, left to right: standing at an unseen machine, pressing a button, then waiting, shifting his weight, facing back-right three-quarter view, same outfit, hair and proportions in every pose, full body, no furniture, isolated on a plain flat light grey background, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 3:1 --v 7 --style raw --stylize 25 --oref <BASE_URL> --ow 250 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, furniture, chair, desk, machine, motion blur, extra characters
```

### filing: 4 frames, back-right

**Export:** `salaryman_filing_ne_01..04.png` · Kaisha state: reading or searching

```text
pose sheet of the same office worker, 4 poses in one row, left to right: standing, pulling a plain folder from an unseen drawer, flipping its pages, facing back-right three-quarter view, same outfit, hair and proportions in every pose, full body, no furniture, isolated on a plain flat light grey background, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 3:1 --v 7 --style raw --stylize 25 --oref <BASE_URL> --ow 250 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, furniture, chair, desk, machine, motion blur, extra characters
```

### walk: 6 frames, front-left

**Export:** `salaryman_walk_sw_01..06.png` · Kaisha state: arriving from the elevator, walking along the aisles

```text
pose sheet of the same office worker, 6 poses in one row, left to right: walk cycle, arms swinging opposite to the legs, empty hands, facing front-left three-quarter view, same outfit, hair and proportions in every pose, full body, no furniture, isolated on a plain flat light grey background, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 3:1 --v 7 --style raw --stylize 25 --oref <BASE_URL> --ow 250 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, furniture, chair, desk, machine, briefcase, motion blur, extra characters
```

### walk: 6 frames, back-right

**Export:** `salaryman_walk_ne_01..06.png` · Kaisha state: leaving for the elevator, walking along the aisles

```text
pose sheet of the same office worker, 6 poses in one row, left to right: walk cycle seen from behind, arms swinging opposite to the legs, empty hands, facing back-right three-quarter view, same outfit, hair and proportions in every pose, full body, no furniture, isolated on a plain flat light grey background, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 3:1 --v 7 --style raw --stylize 25 --oref <BASE_URL> --ow 250 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, furniture, chair, desk, machine, briefcase, motion blur, extra characters
```

### hankorequest: 2 frames, front-left

**Export:** `salaryman_hankorequest_sw_01..02.png` · Kaisha state: needs your permission (code mirrors it to face the bucho's desk)

```text
pose sheet of the same office worker, 2 poses in one row, left to right: standing upright holding a plain document out with both hands, then a small polite bow, facing front-left three-quarter view, same outfit, hair and proportions in every pose, full body, no furniture, isolated on a plain flat light grey background, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 2:1 --v 7 --style raw --stylize 25 --oref <BASE_URL> --ow 250 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, furniture, chair, desk, machine, motion blur, extra characters
```

### raisehand: 2 frames, front-left

**Export:** `salaryman_raisehand_sw_01..02.png` · Kaisha state: has a question

```text
pose sheet of the same office worker, 2 poses in one row, left to right: seated, one hand raised high, then waving slightly, facing front-left three-quarter view, same outfit, hair and proportions in every pose, full body, no furniture, isolated on a plain flat light grey background, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 2:1 --v 7 --style raw --stylize 25 --oref <BASE_URL> --ow 250 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, furniture, chair, desk, machine, motion blur, extra characters
```

### waitpr: 2 frames, front-left

**Export:** `salaryman_waitpr_sw_01..02.png` · Kaisha state: waiting on a PR

```text
pose sheet of the same office worker, 2 poses in one row, left to right: seated, glancing at his wristwatch, then lowering the arm with a sigh, facing front-left three-quarter view, same outfit, hair and proportions in every pose, full body, no furniture, isolated on a plain flat light grey background, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 2:1 --v 7 --style raw --stylize 25 --oref <BASE_URL> --ow 250 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, furniture, chair, desk, machine, motion blur, extra characters
```

### siptea: 6 frames, front-left

**Export:** `salaryman_siptea_sw_01..06.png` · Kaisha state: idle

```text
pose sheet of the same office worker, 6 poses in one row, left to right: seated, lifting a small plain teacup, sipping, lowering it, facing front-left three-quarter view, same outfit, hair and proportions in every pose, full body, no furniture, isolated on a plain flat light grey background, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 3:1 --v 7 --style raw --stylize 25 --oref <BASE_URL> --ow 250 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, furniture, chair, desk, machine, motion blur, extra characters
```

### nap: 4 frames, front-left

**Export:** `salaryman_nap_sw_01..04.png` · Kaisha state: napping (idle over 15 minutes, and every sleeper in the waiting room)

```text
pose sheet of the same office worker, 4 poses in one row, left to right: seated upright, dozing, head nodding slowly forward, facing front-left three-quarter view, same outfit, hair and proportions in every pose, full body, no furniture, isolated on a plain flat light grey background, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 3:1 --v 7 --style raw --stylize 25 --oref <BASE_URL> --ow 250 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, furniture, chair, desk, machine, motion blur, extra characters
```

### bow: 6 frames, front-left

**Export:** `salaryman_bow_sw_01..06.png` · Kaisha state: turn done

```text
pose sheet of the same office worker, 6 poses in one row, left to right: standing, a formal 30-degree bow: upright, bowing, holding, returning upright, facing front-left three-quarter view, same outfit, hair and proportions in every pose, full body, no furniture, isolated on a plain flat light grey background, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 3:1 --v 7 --style raw --stylize 25 --oref <BASE_URL> --ow 250 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, furniture, chair, desk, machine, motion blur, extra characters
```

### sweat: 4 frames, front-left

**Export:** `salaryman_sweat_sw_01..04.png` · Kaisha state: error

```text
pose sheet of the same office worker, 4 poses in one row, left to right: seated, both hands on his head, panicked, shaking slightly, facing front-left three-quarter view, same outfit, hair and proportions in every pose, full body, no furniture, isolated on a plain flat light grey background, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 3:1 --v 7 --style raw --stylize 25 --oref <BASE_URL> --ow 250 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, furniture, chair, desk, machine, motion blur, extra characters
```

### shred: 4 frames, back-right

**Export:** `salaryman_shred_ne_01..04.png` · Kaisha state: compacting context

```text
pose sheet of the same office worker, 4 poses in one row, left to right: standing, feeding plain sheets of paper into an unseen machine in front of him, facing back-right three-quarter view, same outfit, hair and proportions in every pose, full body, no furniture, isolated on a plain flat light grey background, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 3:1 --v 7 --style raw --stylize 25 --oref <BASE_URL> --ow 250 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, furniture, chair, desk, machine, motion blur, extra characters
```

### stareclock: 2 frames, back-right

**Export:** `salaryman_stareclock_ne_01..02.png` · Kaisha state: rate-limited (at the time-card machine; code mirrors it to face the left wall)

```text
pose sheet of the same office worker, 2 poses in one row, left to right: standing, looking up at an unseen wall clock, then slumping, facing back-right three-quarter view, same outfit, hair and proportions in every pose, full body, no furniture, isolated on a plain flat light grey background, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 2:1 --v 7 --style raw --stylize 25 --oref <BASE_URL> --ow 250 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, furniture, chair, desk, machine, motion blur, extra characters
```

## Bubbles, badges, seal and time-card pieces

Small UI sprites. Text and numbers are drawn in code, so ask for empty shapes. Here red, amber and green are the point, so they're not in `--no`.

### Bubbles and badges

**Export:** `ui_bubble_alert.png`, `ui_bubble_question.png`, `ui_bubble_thinking.png`, `ui_zzz.png`, `ui_sweat.png`, `ui_badge_ci_pending.png`, `ui_badge_ci_pass.png`, `ui_badge_ci_fail.png`, `ui_nameplate.png` · 16×16 bubbles, 16×12 Zzz, 6×8 sweat drop, 12×12 badges, 24×8 name plate

```text
pixel art UI icon sheet, flat simple shapes, each item separate with even gaps: a speech bubble with a bold exclamation mark on red, a speech bubble with a bold question mark on red-orange, a speech bubble with three dots on white, a floating Zzz, one light-blue sweat drop, three small square badges with an hourglass on amber, a check mark on green and a cross on red, a blank wooden desk name plate, clean minimal pixel art, crisp square pixels, flat colors, no shading, selective 1-pixel dark outline, isolated on a plain flat light grey background --ar 3:2 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 100 --no blur, gradient, 3d render, photo, watermark, texture, extra icons
```

Accept when each bubble reads without color (shape alone) and the badges are distinguishable in grayscale.

### Approval seal (承認)

**Export:** `ui_seal_shonin.png` · 16×16

```text
round red Japanese seal stamp impression with the two kanji 承認 in the center, simple bold pixel glyphs, flat red, clean minimal pixel art, crisp square pixels, isolated on a plain flat light grey background, centered --ar 1:1 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 100 --no blur, gradient, 3d render, photo, watermark, texture, extra characters
```

Accept when the glyphs are legible at 2×. Redraw them by hand in Aseprite if Midjourney mangles them (likely).

### Time card, shift bar, calendar strip, expense slip

**Export:** `ui_timecard.png`, `ui_shiftbar_frame.png`, `ui_calendar_week.png`, `ui_expense_slip.png` · 64×96 card, 96×10 bar, 112×20 strip, 48×64 slip

```text
pixel art UI pieces on one sheet, separate with even gaps: a beige paper time card with an empty ruled grid and a punch-hole column, an empty metal progress-bar frame, a paper strip of seven empty boxes, a small paper receipt with a torn bottom edge and empty lines, clean minimal pixel art, crisp square pixels, flat colors, selective 1-pixel dark outline, isolated on a plain flat light grey background --ar 3:2 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field
```

Accept when every interior is empty: fills and text come from code.

## App icon and menu bar icon

Use the finished palette. The app icon can be richer than the 1× sprites, but it must read at 16 px.

### App icon A: hanko seal 会

**Export:** `AppIcon.appiconset` in `App/Resources/Assets.xcassets` · 1024×1024 master, sizes 16–1024 @1x/@2x

```text
macOS app icon, rounded-square squircle on the macOS icon grid, a large round red hanko seal impression with the single kanji 会 in the center on plain warm cream, crisp pixel art scaled up, flat colors, one strong simple silhouette --ar 1:1 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 100 --no blur, gradient, 3d render, photo, watermark, texture, extra text
```

### App icon B: salaryman at his desk

**Export:** `AppIcon.appiconset` in `App/Resources/Assets.xcassets` · 1024×1024 master, sizes 16–1024 @1x/@2x

```text
macOS app icon, rounded-square squircle on the macOS icon grid, a tiny salaryman in a navy suit at an isometric desk with a cyan-glowing monitor, centered on plain warm beige, crisp pixel art scaled up, flat colors, one strong simple silhouette --ar 1:1 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 100 --no blur, gradient, 3d render, photo, watermark, texture, text
```

Accept when the icon is recognizable at 16, 32, 128 and 1024 px and carries no Anthropic or Claude marks or look-alike shapes.

### Menu bar icon (template image)

**Export:** `MenuBarIcon.png`, `MenuBarIcon@2x.png` in `App/Resources/Assets.xcassets` · 18×18 and 36×36, black on transparent, template rendering

```text
minimal black pictogram of a small office building, flat solid shapes, no shading, on pure white, simple enough to read at 16 pixels --ar 1:1 --v 7 --style raw --stylize 0 --no color, gradient, text, 3d, shading
```

Use it as a concept only: redraw it on an exact 18×18 grid in Aseprite, and leave the top-right 6×6 px clear for the badge count, which code draws.

## Waiting room (2F 待合室)

Sessions quiet for 12 hours take the elevator up to the waiting room (PRD FR-32). It's its own 480×320 room on the office's 7 × 5 grid, with the same camera and wall height, so office tiles and props can be reused. Make its concept first with `--sref <SCENE_URL>` so it matches the office, upload it as `<LOUNGE_URL>`, then make its tiles and props. Signs stay blank in the art: Kaisha draws "2F", 受付 and every count. Asset names and sizes: the art guide's §3.9.

### The waiting-room layout (what the code draws)

| Where | What |
|---|---|
| Back-right wall (the window wall, it faces left) | Two tall windows. Two long benches end to end beneath them, backrests against the wall; their sleepers face you. |
| Back-left wall (it faces right) | The elevator in the back corner, with the floor sign above it. A third bench along the wall (the same art mirrored; its sleepers face into the room). Then the water cooler, and the vending machine near the front. |
| Right side | The reception counter, turned to face the room; Kaisha writes 受付 above it. The magazine rack stands further back along the right edge. |
| Front | One potted plant. |
| Middle | Open sage-green carpet. |
| Bottom edge | Flat dark background. Kaisha writes "2F 待合室 · N waiting" (left) and "Leaves after N h here" (right), and "+N more" on the floor when more than nine wait. |

Each bench is 2½ tiles long and seats three, one tile apart, on its front edge: nine seats in all. Sleepers use the existing nap pose (`salaryman_nap_sw_01..04.png`); there are no new character animations.

### 2F concept

**Export:** reference only → `docs/art/references/ref_floor2f_01_<desc>.png` · same 480×320 framing and 7 × 5 room as the office · upload it as `<LOUNGE_URL>`

```text
isometric view of a small, quiet waiting room on the second floor of the same office, same room shape and camera: back corner at the top center, two walls and open front edges. Back-right wall: two tall windows onto a plain city skyline, two long wooden benches end to end beneath them, low backrests against the wall. Back-left wall: closed steel elevator doors in the back corner with a small blank plate above, a third long bench along the wall, then a slim water cooler and a navy drink vending machine near the front. Right side: a small wooden reception counter turned to face the room, and a low magazine rack further back along the right edge. Front: one potted plant. Open sage-green carpet in the middle. Three salarymen in navy suits dozing upright on the benches. Plain flat dark charcoal background outside the room, empty. calm quiet room, few objects, plain warm walls, generous empty floor, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 3:2 --v 7 --style raw --stylize 25 --sref <SCENE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, stars, outer space, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, ceiling, posters, television, shelves, red, orange
```

Accept when:

- Same camera, room size and wall height as the office concept.
- Calmer and greener than the office: benches along the walls, the middle open.
- A dozing salaryman (32×48) reads clearly on every bench.
- Signs, tickets and boards carry no text.

### Lounge carpet

**Export:** `tile_floor_lounge_a.png`, `tile_floor_lounge_b.png` · 64×32 each · cut two diamonds as for the office carpet; paint B's faint seam by hand

```text
top-down flat texture of plain muted sage-green carpet tiles, square tiles in a straight grid with faint thin seams, almost one flat color, fills the whole image edge to edge, seen from straight above, simple pixel art, crisp square pixels, flat colors, restrained palette --tile --ar 1:1 --v 7 --style raw --stylize 25 --sref <LOUNGE_URL> --sw 50 --no text, letters, numbers, logo, watermark, room, wall, floor plan, furniture, bench, chair, door, window, plant, person, isometric, perspective, shadow, sky, stars, border, frame, noise, busy pattern, dithering, gradient, blur, 3d render, photo, painterly, depth of field, red, orange
```

### Tall lounge window: day, dusk, night

**Export:** `tile_window_lounge_day.png`, `tile_window_lounge_dusk.png`, `tile_window_lounge_night.png` · 2 tiles × 96 px · back-right wall, which faces left · the three share the frame

```text
one tall isometric window for a wall facing left, two floor tiles wide, shown three times side by side: day with a pale blue sky and plain light grey block towers, dusk with a soft orange-pink sky and dark towers with a few lit windows, night with a deep navy sky and small warm lit windows, thin metal frame, plain glass, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 3:2 --v 7 --style raw --stylize 25 --sref <LOUNGE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, landmark, signage, blinds, curtains
```

### Bench

**Export:** `prop_lounge_bench_01.png` · 3×1 tiles in the spec (the placeholder is 2½ tiles long, under ½ tile deep) · static · two under the windows, one along the left wall (mirrored)

```text
a single long isometric wooden waiting-room bench, three seats wide, low plain backrest, simple steel legs, seat facing the viewer, one object only, small contact shadow to the bottom-right, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 3:2 --v 7 --style raw --stylize 25 --sref <LOUNGE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, cushions, red, orange, green
```

### Drink vending machine

**Export:** `prop_lounge_vending_01.png`, `prop_lounge_vending_glow_01..02.png` · 1×1 tile, tall · idle 1 frame + glow 2 frames (the panel brightens) · left wall, near the front · navy, not red

```text
a single isometric drink vending machine with a navy body, rows of plain unlabeled cans behind glass, a softly lit panel, a coin slot and a pickup flap, one object only, small contact shadow to the bottom-right, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <LOUNGE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, red, orange, green
```

### Water cooler

**Export:** `prop_lounge_watercooler_01.png` · 1 tile, slim · static · left wall, between the bench and the vending machine

```text
a single slim isometric office water cooler, plain white body, pale blue water bottle on top, one object only, small contact shadow to the bottom-right, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <LOUNGE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, cups, red, orange, green
```

### Reception counter

**Export:** `prop_lounge_reception_01.png` · 1×2 tiles · static · right side, turned to face the room; Kaisha writes 受付 above it

```text
a single small isometric plain wooden reception counter, long side facing the viewer, a small ticket dispenser on top with one blank ticket, nothing else, one object only, small contact shadow to the bottom-right, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <LOUNGE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, bell, sign, red, orange, green
```

### Magazine rack

**Export:** `prop_lounge_magazinerack_01.png` · 1 tile · static · right edge, further back than the reception counter

```text
a single low isometric wooden magazine rack holding a few magazines with plain blank covers, one object only, small contact shadow to the bottom-right, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <LOUNGE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, red, orange, green
```

### Potted plant

**Export:** `prop_plant_static_01.png` (shared with the office) · 1 tile · static · 2F: at the front of the room; office: optional

```text
a single potted office plant, a few large simple leaves in muted dark green, plain white pot, one object only, small contact shadow to the bottom-right, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <LOUNGE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, flowers, red, orange
```

### Elevator floor indicator

**Export:** `prop_floor_indicator_off_01.png`, `prop_floor_indicator_on_01.png` · wall, above the elevator · off and on (blank; Kaisha writes "2F") · the elevator door itself reuses the office's `prop_elevator_*` frames

```text
a small brushed-steel floor-indicator plate for above an elevator door, on a wall facing right, isometric angle, one blank dark display window, one object only, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <LOUNGE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, arrow, red, orange, green
```

### Optional: now-serving board

**Export:** `prop_lounge_numberboard_01..02.png` · wall-mounted · unlit and lit (no digits) · not placed: Kaisha draws no now-serving number today

```text
a single wall-mounted isometric number board, dark grey frame, one blank dark segment panel, one object only, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <LOUNGE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, digits, red, orange, green
```

### Optional: wall TV

**Export:** `prop_lounge_tv_01..02.png` · wall-mounted · 2 frames (the screen shimmers) · not placed

```text
a single wall-mounted isometric flat TV, thin dark bezel, the screen showing a plain soft landscape of flat color bands, one object only, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <LOUNGE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, red, orange
```

### Optional: umbrella stand

**Export:** `prop_lounge_umbrellastand_01.png` · ½ tile · static · not placed (it would go beside the elevator)

```text
a single small isometric metal umbrella stand with two folded plain navy umbrellas, one object only, small contact shadow to the bottom-right, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <LOUNGE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, red, orange, green
```

## Reading room (3F 読書室, planned)

Not built: there is no 3F in the code yet. It would open when the 2F benches (nine seats) are full; today the extra sessions show as "+N more" on 2F. Make it only once the waiting room is done, with `--sref <LOUNGE_URL>`, and upload its concept as `<READING_URL>`.

### 3F concept

**Export:** reference only → `docs/art/references/ref_floor3f_01_<desc>.png` · same 480×320 framing and 7 × 5 room · upload it as `<READING_URL>`

```text
isometric view of a small, quiet reading room on the third floor of the same office, same room shape and camera: back corner at the top center, two walls and open front edges. Honey-wood floor. Back-right wall: two tall windows. Back-left wall: closed steel elevator doors in the back corner, then two tall plain bookshelves. Three deep navy armchairs, each with a small low table, along the walls. A raised tatami platform with three flat cushions at the back right. Two salarymen napping in armchairs. Soft evening light, open floor in the middle. Plain flat dark charcoal background outside the room, empty. calm quiet room, few objects, plain warm walls, generous empty floor, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 3:2 --v 7 --style raw --stylize 25 --sref <LOUNGE_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, stars, outer space, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, ceiling, posters, lamps, plants, red, orange, green
```

Accept when it has the same camera and room size as 2F and the office, and reads warmer and dimmer than 2F while staying clear.

### Wood floor

**Export:** `tile_floor_wood_a.png` · 64×32

```text
top-down flat texture of plain honey-wood floorboards, wide boards in straight parallel rows with faint thin seams, almost one flat color, fills the whole image edge to edge, seen from straight above, simple pixel art, crisp square pixels, flat colors, restrained palette --tile --ar 1:1 --v 7 --style raw --stylize 25 --sref <READING_URL> --sw 50 --no text, letters, numbers, logo, watermark, room, wall, floor plan, furniture, armchair, table, door, window, plant, person, isometric, perspective, shadow, sky, stars, border, frame, noise, busy pattern, wood grain, knots, dithering, gradient, blur, 3d render, photo, painterly, depth of field, red, orange, green
```

### Tatami floor

**Export:** `tile_floor_tatami_a.png` · 64×32 · the border must line up across neighboring tiles

```text
top-down flat texture of tatami mats, plain pale straw-colored mats with a thin dark cloth border, laid in a straight grid, almost flat, fills the whole image edge to edge, seen from straight above, simple pixel art, crisp square pixels, flat colors, restrained palette --tile --ar 1:1 --v 7 --style raw --stylize 25 --sref <READING_URL> --sw 50 --no text, letters, numbers, logo, watermark, room, wall, floor plan, furniture, cushion, table, door, window, plant, person, isometric, perspective, shadow, sky, stars, noise, busy pattern, dithering, gradient, blur, 3d render, photo, painterly, depth of field, red, orange, green
```

### Armchair and low table

**Export:** `prop_reading_armchair_01.png` · 1 tile (chair) + ½ tile (table) · static

```text
a single deep isometric fabric armchair in muted navy beside a small low wooden table with one closed book, one object only, small contact shadow to the bottom-right, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <READING_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, cushions, red, orange, green
```

### Bookshelf

**Export:** `prop_reading_bookshelf_01.png` · 1 tile, tall · static · against the left wall

```text
a single tall isometric plain wooden bookshelf against a wall facing right, books with plain blank spines in a few muted colors, one object only, small contact shadow to the bottom-right, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 1:1 --v 7 --style raw --stylize 25 --sref <READING_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, titles, ornaments, red, orange, green
```

### Tatami nap corner

**Export:** `prop_reading_zabuton_01.png` · 2×1 tiles · static

```text
a single isometric raised tatami platform two tiles wide with three flat square floor cushions, nothing else, one object only, small contact shadow to the bottom-right, isolated on a plain flat light grey background, centered, game asset, clean minimal isometric pixel art, 2:1 dimetric projection, crisp square pixels, flat colors, simple shapes, clear silhouettes, selective 1-pixel dark outline, restrained palette of warm greige, grey-blue, honey wood, navy and white, soft even light from the top-left --ar 3:2 --v 7 --style raw --stylize 25 --sref <READING_URL> --sw 200 --no text, letters, numbers, logo, watermark, clutter, texture, dithering, gradient, blur, 3d render, photo, painterly, depth of field, brand, label, screen, red, orange, green
```

## After each job

1. Upscale the best image (Subtle). Find its true pixel size, then downscale to 1× with nearest-neighbor in Aseprite.
2. Sprite → Color Mode → Indexed with `docs/art/kaisha-palette.gpl`. Paint hair, suit and tie only with the `swap-*` slots.
3. Flatten what Midjourney added: merge near-identical shades, remove stray dithering and texture, keep one tone and one shade per surface.
4. Remove the background so alpha is 0 or 255 only. Fix stray pixels, add the selective 1 px outline, and check the canvas size and, for characters, the feet anchor at (16, 4).
5. Export PNG-32 with the exact file name above into `App/Resources/Sprites/Characters.atlas/`, `Office.atlas/` or `UI.atlas/`. Final character frames replace the generated placeholders of the same name.
6. Run `scripts/check-sprites.sh` until it prints "Sprites match the art spec."
7. Log the prompt, job ID, seed and date in `docs/art/references/README.md`.

## Progress checklist

Style lock and tiles:

- [ ] Office concept (`ref_scene_01_<desc>.png`)
- [ ] Palette folded into `kaisha-palette.gpl`
- [ ] Office carpet A, B, C
- [ ] Wall segments (4)
- [ ] Office window: day, dusk, night

Office props:

- [ ] Employee desk: off, on, glow
- [ ] Bucho's desk
- [ ] Filing cabinet
- [ ] Photocopier: idle + 3 run frames
- [ ] Shredder: idle + 4 run frames
- [ ] Wall clock
- [ ] Time-card machine
- [ ] Elevator door: closed + 3 open frames
- [ ] Optional: office chair (SW, NE)
- [ ] Optional: low partition
- [ ] Optional: tea station (+ 2 steam frames)
- [ ] Optional: circulation tray (empty, one, many)
- [ ] Optional: whiteboard
- [ ] Optional: ceiling light
- [ ] Optional: wall calendar
- [ ] Optional: daruma
- [ ] Optional: sakura vase

The salaryman:

- [ ] Base turnaround (SW, NE)
- [ ] sitidle (2)
- [ ] typing (4)
- [ ] thinking (4)
- [ ] copier (4)
- [ ] filing (4)
- [ ] walk, front-left (6)
- [ ] walk, back-right (6)
- [ ] hankorequest (2)
- [ ] raisehand (2)
- [ ] waitpr (2)
- [ ] siptea (6)
- [ ] nap (4)
- [ ] bow (6)
- [ ] sweat (4)
- [ ] shred (4)
- [ ] stareclock (2)

UI and icons:

- [ ] Bubbles, badges and name plate
- [ ] Approval seal 承認
- [ ] Time card, shift bar, calendar strip, expense slip
- [ ] App icon (concept A or B, then the final set)
- [ ] Menu bar icon (18×18 and 36×36)

Waiting room (2F):

- [ ] 2F concept (`ref_floor2f_01_<desc>.png`)
- [ ] Lounge carpet A, B
- [ ] Tall lounge window: day, dusk, night
- [ ] Bench
- [ ] Vending machine: idle + 2 glow frames
- [ ] Water cooler
- [ ] Reception counter
- [ ] Magazine rack
- [ ] Potted plant (shared with the office)
- [ ] Floor indicator: off, on
- [ ] Optional: now-serving board (unlit, lit)
- [ ] Optional: wall TV (2 frames)
- [ ] Optional: umbrella stand

Reading room (3F, planned):

- [ ] 3F concept (`ref_floor3f_01_<desc>.png`)
- [ ] Wood floor
- [ ] Tatami floor
- [ ] Armchair and low table
- [ ] Bookshelf
- [ ] Tatami nap corner
