"""Validates Kaisha's sprites against the art spec (docs/art/prompt-guide.md).

    python3 -I -B scripts/sprites/check_sprites.py [--sprites DIR] [--palette FILE] [--guide FILE]

Checks the palette and the palette-swap map, then every atlas under App/Resources/Sprites:
names (and complete clips) from the guide, PNG-32, 32x48 character frames, alpha 0 or 255 only,
feet anchor at (16, 4), every pixel color in the palette (or at most 32 colors without one).
Exits 1 and lists every problem when anything is off.
"""

import argparse
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pngio  # noqa: E402
import spec  # noqa: E402

OFFICE_NAME = re.compile(r"^(tile_[a-z0-9]+_[a-z0-9]+|prop_[a-z0-9]+_[a-z0-9]+_\d\d)$")
UI_NAME = re.compile(r"^ui_[a-z0-9_]+$")
ATLASES = {"Characters.atlas", "Office.atlas", "UI.atlas"}


class Report:
    def __init__(self):
        self.problems = []
        self.notes = []

    def problem(self, text):
        self.problems.append(text)

    def note(self, text):
        self.notes.append(text)


def png_files(folder, report, atlas):
    names = []
    for entry in sorted(os.listdir(folder)):
        if entry.startswith("."):
            continue
        if not entry.endswith(".png") or not os.path.isfile(os.path.join(folder, entry)):
            report.problem(f"{atlas}/{entry}: only PNG frames belong in an atlas folder")
            continue
        names.append(entry[:-4])
    return names


def check_pixels(label, image, report, palette_colors, seen_colors):
    if not image.is_rgba8:
        report.problem(f"{label}: must be PNG-32 (8-bit RGBA, not interlaced), found {image.describe()}")
        return False
    bad_alpha = 0
    off_palette = set()
    for row in image.pixels:
        for r, g, b, a in row:
            if a not in (0, 255):
                bad_alpha += 1
            if a == 0:
                continue
            seen_colors.add((r, g, b))
            if palette_colors is not None and (r, g, b) not in palette_colors:
                off_palette.add((r, g, b))
    if bad_alpha:
        report.problem(f"{label}: {bad_alpha} semi-transparent pixel(s); alpha must be 0 or 255")
    if off_palette:
        sample = ", ".join(spec.rgb_hex(c) for c in sorted(off_palette)[:5])
        more = f" (+{len(off_palette) - 5} more)" if len(off_palette) > 5 else ""
        report.problem(f"{label}: {len(off_palette)} color(s) not in kaisha-palette.gpl: {sample}{more}")
    return True


def check_anchor(label, image, animation, report):
    width, height = spec.FRAME_SIZE
    ground = height - spec.ANCHOR[1] - 1  # lowest row the feet may touch (row 43 from the top)
    opaque_rows = [y for y, row in enumerate(image.pixels) if any(p[3] for p in row)]
    if not opaque_rows:
        report.problem(f"{label}: the frame is empty")
        return
    lowest = opaque_rows[-1]
    if lowest != ground:
        report.problem(
            f"{label}: feet must rest on row {ground} from the top (anchor y = {spec.ANCHOR[1]}), "
            f"lowest opaque row is {lowest}")
        return
    if animation in spec.MOVING_ANIMATIONS:
        return
    xs = [x for x, pixel in enumerate(image.pixels[ground]) if pixel[3]]
    center = (xs[0] + xs[-1] + 1) / 2
    if abs(center - spec.ANCHOR[0]) > 1.5:
        report.problem(f"{label}: feet are centered at x = {center:g}, the anchor is x = {spec.ANCHOR[0]}")


def check_characters(folder, report, clips, optional, palette_colors, seen_colors):
    atlas = "Characters.atlas"
    names = set(png_files(folder, report, atlas))
    expected = {}
    for entity in spec.ENTITIES:
        for (animation, facing), count in clips.items():
            for index in range(1, count + 1):
                expected[spec.frame_name(entity, animation, facing, index)] = (entity, animation)
    allowed_singles = {f"{entity}_{name}" for entity in spec.ENTITIES for name in optional}
    for name in sorted(names - expected.keys() - allowed_singles):
        report.problem(f"{atlas}/{name}.png: not a frame name in the art guide (§3.5 / §8.4)")
    for entity, required in spec.ENTITIES.items():
        frames = [name for name, (owner, _) in expected.items() if owner == entity]
        present = [name for name in frames if name in names]
        if not present and not required:
            continue
        missing = sorted(set(frames) - names)
        if missing:
            shown = ", ".join(f"{name}.png" for name in missing[:6])
            more = f" (+{len(missing) - 6} more)" if len(missing) > 6 else ""
            report.problem(f"{atlas}: {entity} is missing {len(missing)} frame(s): {shown}{more}")
    placeholders = 0
    checked = 0
    for name in sorted(names & (expected.keys() | allowed_singles)):
        label = f"{atlas}/{name}.png"
        try:
            image = pngio.read(os.path.join(folder, name + ".png"))
        except (OSError, pngio.PNGError, ValueError) as error:
            report.problem(f"{label}: unreadable PNG ({error})")
            continue
        checked += 1
        placeholders += image.placeholder
        if (image.width, image.height) != spec.FRAME_SIZE:
            report.problem(f"{label}: must be {spec.FRAME_SIZE[0]}x{spec.FRAME_SIZE[1]}, is {image.width}x{image.height}")
            continue
        if check_pixels(label, image, report, palette_colors, seen_colors):
            animation = expected.get(name, (None, name.split("_")[1]))[1]
            check_anchor(label, image, animation, report)
    final = checked - placeholders
    report.note(f"{atlas}: {checked} frame(s) checked — {final} final art, {placeholders} generated placeholder(s)")


def check_other(folder, atlas, pattern, report, palette_colors, seen_colors):
    names = png_files(folder, report, atlas)
    for name in names:
        label = f"{atlas}/{name}.png"
        if not pattern.match(name):
            report.problem(f"{label}: name doesn't follow the art guide's export pattern (§6)")
            continue
        try:
            image = pngio.read(os.path.join(folder, name + ".png"))
        except (OSError, pngio.PNGError, ValueError) as error:
            report.problem(f"{label}: unreadable PNG ({error})")
            continue
        check_pixels(label, image, report, palette_colors, seen_colors)
    report.note(f"{atlas}: {len(names)} image(s) checked")


def check(sprites=spec.SPRITES, palette_path=spec.PALETTE, guide_path=spec.GUIDE):
    report = Report()
    palette = None
    if os.path.exists(palette_path):
        try:
            palette = spec.load_palette(palette_path)
        except (OSError, spec.SpecError) as error:
            report.problem(str(error))
        if palette is not None:
            if len(palette) > spec.MAX_COLORS:
                report.problem(f"kaisha-palette.gpl: {len(palette)} colors, the spec allows {spec.MAX_COLORS}")
            if len({rgb for _, rgb in palette}) != len(palette):
                report.problem("kaisha-palette.gpl: a color is listed twice")
    palette_colors = {rgb for _, rgb in palette} if palette else None

    swap_path = os.path.join(sprites, "palette-swap.json")
    if os.path.exists(swap_path):
        try:
            for problem in spec.swap_problems(spec.load_swap_map(swap_path), palette):
                report.problem(problem)
        except (OSError, ValueError) as error:
            report.problem(f"palette-swap.json: unreadable ({error})")
    else:
        report.problem("palette-swap.json is missing from App/Resources/Sprites")

    try:
        clips, optional = spec.load_guide(guide_path)
    except (OSError, spec.SpecError) as error:
        report.problem(f"art guide: {error}")
        return report

    seen_colors = set()
    entries = sorted(os.listdir(sprites)) if os.path.isdir(sprites) else []
    for entry in entries:
        folder = os.path.join(sprites, entry)
        if not os.path.isdir(folder):
            continue
        if entry not in ATLASES:
            report.problem(f"{entry}: unknown sprite folder (expected one of {', '.join(sorted(ATLASES))})")
        elif entry == "Characters.atlas":
            check_characters(folder, report, clips, optional, palette_colors, seen_colors)
        else:
            pattern = UI_NAME if entry == "UI.atlas" else OFFICE_NAME
            check_other(folder, entry, pattern, report, palette_colors, seen_colors)
    if "Characters.atlas" not in entries:
        report.problem("Characters.atlas is missing (run scripts/sprites/generate_placeholders.py)")
    if palette_colors is None and len(seen_colors) > spec.MAX_COLORS:
        report.problem(f"sprites use {len(seen_colors)} colors; the spec allows {spec.MAX_COLORS}")
    return report


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--sprites", default=spec.SPRITES)
    parser.add_argument("--palette", default=spec.PALETTE)
    parser.add_argument("--guide", default=spec.GUIDE)
    args = parser.parse_args(argv)
    report = check(args.sprites, args.palette, args.guide)
    for note in report.notes:
        print(note)
    if report.problems:
        print(f"\n{len(report.problems)} sprite problem(s):", file=sys.stderr)
        for problem in report.problems:
            print(f"  - {problem}", file=sys.stderr)
        return 1
    print("Sprites match the art spec.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
