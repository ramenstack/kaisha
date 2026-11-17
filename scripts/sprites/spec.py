"""The art spec as data: frame names from the art guide, the palette, and the palette-swap map.

Everything here is read from the repository (docs/art/prompt-guide.md, docs/art/kaisha-palette.gpl,
App/Resources/Sprites/palette-swap.json), so the checker, the placeholder generator and the app
can never disagree about names, sizes or colors.
"""

import json
import os
import re

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
GUIDE = os.path.join(ROOT, "docs", "art", "prompt-guide.md")
PALETTE = os.path.join(ROOT, "docs", "art", "kaisha-palette.gpl")
SPRITES = os.path.join(ROOT, "App", "Resources", "Sprites")
SWAP_MAP = os.path.join(SPRITES, "palette-swap.json")

FRAME_SIZE = (32, 48)
ANCHOR = (16, 4)  # feet center, from the bottom-left corner
MAX_COLORS = 32
SWAP_SHADES = {"hair": 3, "suit": 3, "tie": 2}
# Swap keys must stay this far (max channel difference) from every other palette color, so a
# near-miss color can never be recolored by accident.
MIN_KEY_DISTANCE = 8
# Character bases: the salaryman is required; later bases are optional but must be complete.
ENTITIES = {"salaryman": True, "ol": False}
# Clips whose feet move (the stride) are exempt from the fixed-anchor check.
MOVING_ANIMATIONS = {"walk"}

RANGE = re.compile(r"salaryman_([a-z]+)_(sw|ne)_(\d\d)\.\.(\d\d)\.png")
SINGLE = re.compile(r"salaryman_([a-z]+)_(sw|ne)_(\d\d)\.png")
HEX = re.compile(r"^#[0-9A-Fa-f]{6}$")


class SpecError(ValueError):
    pass


def hex_rgb(text):
    if not isinstance(text, str) or not HEX.match(text):
        raise SpecError(f"{text!r} is not a #RRGGBB color")
    return tuple(int(text[i:i + 2], 16) for i in (1, 3, 5))


def rgb_hex(rgb):
    return "#%02X%02X%02X" % tuple(rgb[:3])


def character_clips(guide_text):
    """({(animation, facing): frame count}, {optional single frame names}) for the salaryman."""
    clips = {}
    for match in RANGE.finditer(guide_text):
        first, last = int(match.group(3)), int(match.group(4))
        if first != 1 or last < first:
            raise SpecError(f"{match.group(0)}: frames must run 01..NN")
        clips[(match.group(1), match.group(2))] = last
    optional = set()
    for match in SINGLE.finditer(guide_text):
        if (match.group(1), match.group(2)) not in clips:
            optional.add(f"{match.group(1)}_{match.group(2)}_{match.group(3)}")
    if not clips:
        raise SpecError("no salaryman_<name>_<dir>_01..NN.png frames found in the art guide")
    return clips, optional


def frame_name(entity, animation, facing, index):
    return f"{entity}_{animation}_{facing}_{index:02d}"


def load_guide(path=GUIDE):
    with open(path, encoding="utf-8") as handle:
        return character_clips(handle.read())


def load_palette(path=PALETTE):
    """[(name, (r, g, b))] in file order (GIMP .gpl)."""
    entries = []
    with open(path, encoding="utf-8") as handle:
        lines = handle.read().splitlines()
    if not lines or lines[0].strip() != "GIMP Palette":
        raise SpecError(f"{os.path.basename(path)}: not a GIMP palette")
    for number, line in enumerate(lines[1:], start=2):
        text = line.strip()
        if not text or text.startswith("#") or re.match(r"^(Name|Columns):", text):
            continue
        parts = text.split(None, 3)
        try:
            rgb = tuple(int(part) for part in parts[:3])
        except ValueError:
            raise SpecError(f"{os.path.basename(path)}:{number}: expected 'R G B name'") from None
        if len(rgb) != 3 or not all(0 <= value <= 255 for value in rgb):
            raise SpecError(f"{os.path.basename(path)}:{number}: expected 'R G B name'")
        name = parts[3].strip() if len(parts) > 3 else f"color-{len(entries) + 1}"
        entries.append((name, rgb))
    return entries


def load_swap_map(path=SWAP_MAP):
    with open(path, encoding="utf-8") as handle:
        return json.load(handle)


def swap_problems(swap, palette=None):
    """Every way the palette-swap map breaks the spec (empty when it's valid)."""
    problems = []
    regions = swap.get("regions") if isinstance(swap, dict) else None
    if not isinstance(regions, dict):
        return ["palette-swap.json: missing \"regions\""]
    all_keys = {}
    for region, shades in SWAP_SHADES.items():
        entry = regions.get(region)
        if not isinstance(entry, dict):
            problems.append(f"palette-swap.json: missing region {region!r}")
            continue
        keys = entry.get("keys")
        if not isinstance(keys, list) or len(keys) != shades:
            problems.append(f"palette-swap.json: {region} needs exactly {shades} keys")
            keys = []
        for key in keys:
            try:
                rgb = hex_rgb(key)
            except SpecError as error:
                problems.append(f"palette-swap.json: {region} key {error}")
                continue
            if rgb in all_keys:
                problems.append(f"palette-swap.json: key {key} is used by both {all_keys[rgb]} and {region}")
            all_keys[rgb] = region
        if entry.get("choose") not in ("session", "project"):
            problems.append(f"palette-swap.json: {region}.choose must be \"session\" or \"project\"")
        variants = entry.get("variants")
        if not isinstance(variants, list) or not variants:
            problems.append(f"palette-swap.json: {region} needs at least one variant")
            continue
        for variant in variants:
            name = variant.get("name") if isinstance(variant, dict) else None
            colors = variant.get("colors") if isinstance(variant, dict) else None
            if not isinstance(name, str) or not name or not isinstance(colors, list) or len(colors) != shades:
                problems.append(f"palette-swap.json: every {region} variant needs a name and {shades} colors")
                continue
            for color in colors:
                try:
                    hex_rgb(color)
                except SpecError as error:
                    problems.append(f"palette-swap.json: {region} variant {name!r}: {error}")
    if palette is not None and all_keys:
        colors = {rgb: name for name, rgb in palette}
        for rgb, region in all_keys.items():
            if rgb not in colors:
                problems.append(f"palette-swap.json: {region} key {rgb_hex(rgb)} is not in kaisha-palette.gpl")
        for name, rgb in palette:
            if rgb in all_keys:
                continue
            for key, region in all_keys.items():
                if max(abs(a - b) for a, b in zip(rgb, key)) < MIN_KEY_DISTANCE:
                    problems.append(
                        f"kaisha-palette.gpl: {name} {rgb_hex(rgb)} is too close to the {region} swap key "
                        f"{rgb_hex(key)} (make one channel differ by {MIN_KEY_DISTANCE} or more)")
    return problems
