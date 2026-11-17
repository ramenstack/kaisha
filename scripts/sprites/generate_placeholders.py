"""Generates placeholder salaryman frames that follow the art spec exactly.

    python3 -I -B scripts/sprites/generate_placeholders.py [--out DIR] [--preview FILE]

Script-drawn, clearly placeholder pixel art (every file carries a "kaisha-placeholder-generator"
PNG text chunk), so the atlas, the palette-swap shader and scripts/check-sprites.sh are exercised
end to end before Ian's final art exists. Frame names come from the art guide, colors from
docs/art/kaisha-palette.gpl by name. Final art is never overwritten: a frame is only (re)written
when it is missing or is itself a generated placeholder.
"""

import argparse
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pngio  # noqa: E402
import spec  # noqa: E402

W, H = spec.FRAME_SIZE
CX = spec.ANCHOR[0]
FLOOR = H - spec.ANCHOR[1] - 2  # lowest filled row; the outline pass adds the feet row below it
STAND = {"top": 9, "shoulders": 20, "hem": 31}
SIT = {"top": 15, "shoulders": 26, "hem": 33}
COLORS = {
    "hair0": "swap-hair-dark", "hair1": "swap-hair-mid", "hair2": "swap-hair-light",
    "suit0": "swap-suit-dark", "suit1": "swap-suit-mid", "suit2": "swap-suit-light",
    "tie": "swap-tie-base", "tie0": "swap-tie-shade",
    "ink": "outline", "skin": "skin", "skin0": "skin-shade", "shirt": "shirt", "shirt0": "shirt-shade",
    "white": "white", "folder": "wood-top", "shine": "screen-off",
}


class Frame:
    def __init__(self):
        self.px = [[None] * W for _ in range(H)]

    def put(self, x, y, color):
        if 0 <= x < W and 0 <= y < H:
            self.px[y][x] = color

    def rect(self, x0, y0, x1, y1, color):
        for y in range(min(y0, y1), max(y0, y1) + 1):
            for x in range(min(x0, x1), max(x0, x1) + 1):
                self.put(x, y, color)

    def stroke(self, points, color):
        """A 2x2 brush along a polyline (sleeves)."""
        for (x0, y0), (x1, y1) in zip(points, points[1:]):
            steps = max(abs(x1 - x0), abs(y1 - y0), 1)
            for step in range(steps + 1):
                x = x0 + round((x1 - x0) * step / steps)
                y = y0 + round((y1 - y0) * step / steps)
                self.rect(x, y, x + 1, y + 1, color)

    def outlined(self):
        """Selective 1 px dark outline around every filled area (art spec 1.1)."""
        filled = {(x, y) for y in range(H) for x in range(W) if self.px[y][x] is not None}
        out = [row[:] for row in self.px]
        for y in range(H):
            for x in range(W):
                if out[y][x] is None and any((x + dx, y + dy) in filled for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                    out[y][x] = "ink"
        return out


# ----- body parts ---------------------------------------------------------------------------------

def head_front(f, top, dx=0, eyes="open"):
    x0, x1 = CX - 5 + dx, CX + 4 + dx
    f.rect(x0 + 1, top, x1 - 1, top, "hair1")
    f.rect(x0, top + 1, x1, top + 3, "hair1")
    f.rect(x0 + 2, top, x0 + 4, top, "hair2")
    f.put(x0 + 1, top + 1, "hair2")
    f.rect(x1, top + 1, x1, top + 3, "hair0")
    f.rect(x0, top + 4, x1, top + 9, "skin")
    f.rect(x0 + 1, top + 10, x1 - 1, top + 10, "skin")
    f.rect(x1, top + 4, x1, top + 9, "skin0")
    f.put(x1 - 1, top + 10, "skin0")
    f.rect(x0, top + 4, x0 + 4, top + 4, "hair1")  # fringe swept to the left
    f.put(x0, top + 5, "hair1")
    f.rect(x1, top + 4, x1, top + 5, "hair0")
    if eyes == "closed":
        f.rect(x0 + 2, top + 7, x0 + 3, top + 7, "ink")
        f.rect(x1 - 3, top + 7, x1 - 2, top + 7, "ink")
    else:
        y = top + {"open": 7, "up": 6, "down": 8}[eyes]
        f.put(x0 + 2, y, "ink")
        f.put(x1 - 2, y, "ink")
    f.rect(CX - 1 + dx, top + 9, CX + dx, top + 9, "skin0")


def head_back(f, top, dx=0, nape=2):
    x0, x1 = CX - 5 + dx, CX + 4 + dx
    f.rect(x0 + 1, top, x1 - 1, top, "hair1")
    f.rect(x0, top + 1, x1, top + 7, "hair1")
    f.rect(x0 + 1, top + 8, x1 - 1, top + 8, "hair1")
    f.rect(x0 + 2, top + 1, x0 + 4, top + 1, "hair2")
    f.put(x0 + 1, top + 2, "hair2")
    f.rect(x1, top + 2, x1, top + 7, "hair0")
    f.rect(x0 + 4, top + 8, x1 - 1, top + 8, "hair0")
    f.put(x0 - 1, top + 5, "skin")
    f.put(x1 + 1, top + 5, "skin0")
    f.rect(CX - 2 + dx, top + 9, CX + 1 + dx, top + 8 + nape, "skin0")


def torso(f, view, shoulders, hem, dx=0):
    s, b = shoulders, hem
    f.rect(CX - 5 + dx, s, CX + 4 + dx, s, "suit1")
    f.rect(CX - 6 + dx, s + 1, CX + 5 + dx, b, "suit1")
    f.rect(CX - 6 + dx, s + 1, CX - 6 + dx, b, "suit2")
    f.rect(CX + 5 + dx, s + 1, CX + 5 + dx, b, "suit0")
    f.rect(CX - 5 + dx, b, CX + 4 + dx, b, "suit0")
    if view == "front":
        f.rect(CX - 2 + dx, s, CX + 1 + dx, s + 6, "shirt")
        f.rect(CX + 1 + dx, s + 1, CX + 1 + dx, s + 6, "shirt0")
        f.rect(CX - 1 + dx, s + 1, CX + dx, s + 1, "tie0")
        f.rect(CX - 1 + dx, s + 2, CX + dx, s + 6, "tie")
        f.rect(CX - 1 + dx, s + 7, CX + dx, s + 7, "tie0")
    else:
        f.rect(CX - 2 + dx, s, CX + 1 + dx, s, "shirt")
        f.rect(CX + dx, b - 3, CX + dx, b, "suit0")  # back vent


def legs(f, posture, hip, lift=(0, 0)):
    if posture == "stand":
        f.rect(CX - 5, hip, CX + 4, hip + 1, "suit1")
        shin_top = hip + 2
    else:  # seated: thighs point at the viewer, knees catch the light
        f.rect(CX - 6, hip, CX + 5, hip + 2, "suit1")
        f.rect(CX - 6, hip, CX + 5, hip, "suit2")
        f.rect(CX + 5, hip, CX + 5, hip + 2, "suit0")
        shin_top = hip + 3
    for (x0, x1), up, shoe in (((CX - 5, CX - 2), lift[0], (CX - 6, CX - 2)),
                               ((CX + 1, CX + 4), lift[1], (CX + 1, CX + 5))):
        f.rect(x0, shin_top, x1, FLOOR - 2 - up, "suit1")
        f.rect(shoe[0], FLOOR - 1 - up, shoe[1], FLOOR - up, "ink")
        f.put(shoe[0] + 1, FLOOR - 1 - up, "shine")
    f.rect(CX + 4, shin_top, CX + 4, FLOOR - 2 - lift[1], "suit0")


def arm(f, points, hand=None, color="suit2"):
    f.stroke(points, color)
    if hand:
        f.rect(hand[0], hand[1], hand[0] + 1, hand[1] + 1, "skin")


def side_arms(f, s, b, dx=0, swing=(0, 0)):
    """Arms hanging at the sides; `swing` shortens an arm swinging toward the viewer."""
    arm(f, [(CX - 9 + dx, s + 1), (CX - 9 + dx, b - 2 - swing[0])], (CX - 9 + dx, b - swing[0]), "suit2")
    arm(f, [(CX + 7 + dx, s + 1), (CX + 7 + dx, b - 2 - swing[1])], (CX + 7 + dx, b - swing[1]), "suit0")


def figure(view, posture, *, upper_dy=0, upper_dx=0, head_dy=0, head_dx=0, eyes="open", nape=2,
           lift=(0, 0), arms=None, behind=None, front=None, swing=(0, 0)):
    """One frame. `arms`/`behind`/`front` are callables (frame, top, shoulders, hem) for the pose."""
    base = STAND if posture == "stand" else SIT
    s = base["shoulders"] + upper_dy
    b = base["hem"]
    t = base["top"] + upper_dy + head_dy
    f = Frame()
    if behind:
        behind(f, t, s, b)
    legs(f, posture, base["hem"] + 1, lift)
    torso(f, view, s, b, upper_dx)
    if view == "front":
        head_front(f, t, head_dx + upper_dx, eyes)
    else:
        head_back(f, t, head_dx + upper_dx, nape)
    if front:
        front(f, t, s, b)
    if arms is None:
        side_arms(f, s, b, upper_dx, swing)
    else:
        arms(f, t, s, b)
    return f


# ----- animations (docs/art/prompt-guide.md 3.5) --------------------------------------------------

def sit_side(f, t, s, b):
    side_arms(f, s, b)


def anim_sitidle():
    return [figure("front", "sit"), figure("front", "sit", upper_dy=-1)]


def anim_typing():
    frames = []
    for left_up, right_up, bob in ((1, 0, 0), (0, 1, 0), (1, 0, 1), (0, 1, 1)):
        def arms(f, t, s, b, left_up=left_up, right_up=right_up):
            arm(f, [(CX - 9, s + 1), (CX - 9, s + 4), (CX - 6, b - 2)], (CX - 5, b - 1 - left_up), "suit2")
            arm(f, [(CX + 7, s + 1), (CX + 7, s + 4), (CX + 4, b - 2)], (CX + 3, b - 1 - right_up), "suit0")
        frames.append(figure("front", "sit", head_dy=bob, arms=arms))
    return frames


def anim_thinking():
    frames = []
    for tilt in (0, 1, 0, -1):
        def arms(f, t, s, b, tilt=tilt):
            arm(f, [(CX - 9, s + 1), (CX - 9, s + 5), (CX - 6, s + 3), (CX - 4 + tilt, t + 11)],
                (CX - 4 + tilt, t + 9), "suit2")
            arm(f, [(CX + 7, s + 1), (CX + 7, b - 2)], (CX + 7, b), "suit0")
        frames.append(figure("front", "sit", head_dx=tilt, eyes="up", arms=arms))
    return frames


def anim_copier():
    def pressing(elbow):
        def behind(f, t, s, b):
            arm(f, [(CX + 7, s + 1), (CX + 9, s + elbow), (CX + 5, s + elbow + 2)], None, "suit0")

        def arms(f, t, s, b):
            arm(f, [(CX - 9, s + 1), (CX - 9, b - 2)], (CX - 9, b), "suit2")
        return behind, arms

    frames = []
    for elbow in (4, 2):
        behind, arms = pressing(elbow)
        frames.append(figure("back", "stand", behind=behind, arms=arms))
    frames.append(figure("back", "stand", upper_dx=1))
    frames.append(figure("back", "stand"))
    return frames


def anim_filing():
    def reach(f, t, s, b):
        arm(f, [(CX + 7, s + 1), (CX + 9, s + 6), (CX + 6, b)], None, "suit0")

    def left(f, t, s, b):
        arm(f, [(CX - 9, s + 1), (CX - 9, b - 2)], (CX - 9, b), "suit2")

    def holding(y, flip):
        def arms(f, t, s, b):
            left(f, t, s, b)
            f.rect(CX + 9, s + y, CX + 12, s + y + 5, "folder")
            f.rect(CX + 10 + flip, s + y - 1, CX + 11 + flip, s + y - 1, "white")
            arm(f, [(CX + 7, s + 1), (CX + 8, s + y + 1)], (CX + 8, s + y + 2), "suit0")
        return arms

    return [
        figure("back", "stand", head_dy=1, behind=reach, arms=left),
        figure("back", "stand", head_dy=1, arms=holding(7, 0)),
        figure("back", "stand", arms=holding(3, 0)),
        figure("back", "stand", arms=holding(3, 1)),
    ]


def anim_walk(view):
    frames = []
    for lift, bob in (((2, 0), 0), ((1, 0), 0), ((0, 0), -1), ((0, 2), 0), ((0, 1), 0), ((0, 0), -1)):
        frames.append(figure(view, "stand", upper_dy=bob, lift=lift, swing=(lift[1], lift[0])))
    return frames


def anim_hankorequest():
    frames = []
    for bow in (0, 1):
        def front(f, t, s, b):
            f.rect(CX - 4, s + 5, CX + 3, s + 10, "white")

        def arms(f, t, s, b):
            arm(f, [(CX - 9, s + 1), (CX - 9, s + 5), (CX - 6, s + 8)], (CX - 5, s + 7), "suit2")
            arm(f, [(CX + 7, s + 1), (CX + 7, s + 5), (CX + 4, s + 8)], (CX + 3, s + 7), "suit0")
        frames.append(figure("front", "stand", upper_dy=bow, head_dy=bow, eyes="down" if bow else "open",
                             front=front, arms=arms))
    return frames


def anim_raisehand():
    frames = []
    for wave in (0, 1):
        def arms(f, t, s, b, wave=wave):
            arm(f, [(CX - 9, s + 1), (CX - 9, b - 2)], (CX - 9, b), "suit2")
            arm(f, [(CX + 7, s + 1), (CX + 8, s - 4), (CX + 8 + wave, t + 1)], (CX + 8 + wave, t - 1), "suit0")
        frames.append(figure("front", "sit", arms=arms))
    return frames


def anim_waitpr():
    def watch(f, t, s, b):
        arm(f, [(CX - 9, s + 1), (CX - 9, s + 5), (CX - 4, s + 4)], (CX - 3, s + 3), "suit2")
        f.put(CX - 4, s + 4, "white")
        arm(f, [(CX + 7, s + 1), (CX + 7, b - 2)], (CX + 7, b), "suit0")
    return [figure("front", "sit", eyes="down", arms=watch),
            figure("front", "sit", head_dy=1, eyes="closed", arms=sit_side)]


def anim_siptea():
    spots = {"lap": (CX + 3, SIT["hem"] - 2), "mid": (CX + 2, SIT["shoulders"] + 3), "mouth": (CX, SIT["top"] + 8)}
    frames = []
    for spot in ("lap", "mid", "mouth", "mouth", "mid", "lap"):
        x, y = spots[spot]

        def front(f, t, s, b, x=x, y=y):
            arm(f, [(CX - 9, s + 1), (CX - 9, b - 2)], (CX - 9, b), "suit2")
            arm(f, [(CX + 7, s + 1), (CX + 7, s + 5), (x + 3, y + 2)], None, "suit0")
            f.rect(x, y, x + 2, y + 2, "white")
            f.rect(x, y, x + 2, y, "shirt0")
            f.rect(x + 3, y + 1, x + 4, y + 2, "skin")
        frames.append(figure("front", "sit", eyes="closed" if spot == "mouth" else "open",
                             arms=lambda f, t, s, b: None, front=front))
    return frames


def anim_nap():
    return [figure("front", "sit", head_dy=dy, upper_dy=1 if dy == 3 else 0, eyes="closed")
            for dy in (1, 2, 3, 2)]


def anim_bow():
    steps = ((0, 0, "open"), (2, 1, "down"), (4, 2, "closed"), (4, 2, "closed"), (2, 1, "down"), (0, 0, "open"))
    return [figure("front", "stand", head_dy=head, upper_dy=lean, eyes=eyes) for head, lean, eyes in steps]


def anim_sweat():
    frames = []
    for shake in (-1, 0, 1, 0):
        def arms(f, t, s, b, shake=shake):
            arm(f, [(CX - 9 + shake, s + 1), (CX - 10 + shake, s - 3), (CX - 8 + shake, t + 5)],
                (CX - 7 + shake, t + 3), "suit2")
            arm(f, [(CX + 7 + shake, s + 1), (CX + 8 + shake, s - 3), (CX + 6 + shake, t + 5)],
                (CX + 5 + shake, t + 3), "suit0")
        frames.append(figure("front", "sit", upper_dx=shake, arms=arms))
    return frames


def anim_shred():
    def behind(f, t, s, b):
        arm(f, [(CX - 9, s + 1), (CX - 10, s + 4), (CX - 7, s + 7)], None, "suit2")
        arm(f, [(CX + 7, s + 1), (CX + 8, s + 4), (CX + 5, s + 7)], None, "suit0")

    frames = []
    for paper in ((2, 7), (4, 9), (6, 10), None):
        def front(f, t, s, b, paper=paper):
            if paper:
                f.rect(CX + 9, s + paper[0], CX + 11, s + paper[1], "white")
        frames.append(figure("back", "stand", behind=behind, arms=lambda f, t, s, b: None, front=front))
    return frames


def anim_stareclock():
    return [figure("back", "stand", head_dy=-1, nape=3),
            figure("back", "stand", head_dy=1, upper_dy=1, nape=1)]


ANIMATIONS = {
    ("sitidle", "sw"): anim_sitidle, ("typing", "sw"): anim_typing, ("thinking", "sw"): anim_thinking,
    ("copier", "ne"): anim_copier, ("filing", "ne"): anim_filing,
    ("walk", "sw"): lambda: anim_walk("front"), ("walk", "ne"): lambda: anim_walk("back"),
    ("hankorequest", "sw"): anim_hankorequest, ("raisehand", "sw"): anim_raisehand,
    ("waitpr", "sw"): anim_waitpr, ("siptea", "sw"): anim_siptea, ("nap", "sw"): anim_nap,
    ("bow", "sw"): anim_bow, ("sweat", "sw"): anim_sweat, ("shred", "ne"): anim_shred,
    ("stareclock", "ne"): anim_stareclock,
}


# ----- output -------------------------------------------------------------------------------------

def palette_rgba(palette):
    by_name = dict(palette)
    missing = sorted(name for name in COLORS.values() if name not in by_name)
    if missing:
        raise spec.SpecError(f"kaisha-palette.gpl is missing color(s) the generator draws with: {', '.join(missing)}")
    return {alias: by_name[name] + (255,) for alias, name in COLORS.items()}


def render(frame, colors):
    return [[colors[c] if c else None for c in row] for row in frame.outlined()]


def build(clips, palette):
    """{frame name: pixels} for every salaryman frame the guide lists."""
    colors = palette_rgba(palette)
    frames = {}
    for key, count in sorted(clips.items()):
        if key not in ANIMATIONS:
            raise spec.SpecError(f"no placeholder drawing for salaryman_{key[0]}_{key[1]} — add one to ANIMATIONS")
        drawn = ANIMATIONS[key]()
        if len(drawn) != count:
            raise spec.SpecError(f"salaryman_{key[0]}_{key[1]}: drew {len(drawn)} frames, the guide lists {count}")
        for index, frame in enumerate(drawn, start=1):
            frames[spec.frame_name("salaryman", key[0], key[1], index)] = render(frame, colors)
    return frames


def write_frames(frames, out_dir):
    """Writes placeholders, never replacing final art. Returns (written, kept)."""
    os.makedirs(out_dir, exist_ok=True)
    written, kept = [], []
    for name, pixels in sorted(frames.items()):
        path = os.path.join(out_dir, name + ".png")
        if os.path.exists(path):
            try:
                existing = pngio.read(path)
            except (OSError, pngio.PNGError, ValueError):
                existing = None
            if existing is None or not existing.placeholder:
                kept.append(name)
                continue
        data = pngio.encode(pixels, placeholder=True)
        if os.path.exists(path):
            with open(path, "rb") as handle:
                if handle.read() == data:
                    continue
        with open(path, "wb") as handle:
            handle.write(data)
        written.append(name)
    return written, kept


def preview(frames, clips, path, scale=3, gap=4):
    """A contact sheet (one clip per row) for eyeballing the placeholders."""
    keys = sorted(clips)
    columns = max(clips.values())
    cell_w, cell_h = W * scale + gap, H * scale + gap
    background, cell = (232, 221, 198, 255), (245, 241, 232, 255)
    sheet = [[background] * (columns * cell_w + gap) for _ in range(len(keys) * cell_h + gap)]
    for row, key in enumerate(keys):
        for index in range(clips[key]):
            pixels = frames[spec.frame_name("salaryman", key[0], key[1], index + 1)]
            ox, oy = gap + index * cell_w, gap + row * cell_h
            for y in range(H * scale):
                for x in range(W * scale):
                    pixel = pixels[y // scale][x // scale]
                    sheet[oy + y][ox + x] = pixel or cell
    pngio.write(path, sheet)


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--out", default=os.path.join(spec.SPRITES, "Characters.atlas"))
    parser.add_argument("--preview", help="also write a contact sheet PNG here")
    args = parser.parse_args(argv)
    clips, _optional = spec.load_guide()
    frames = build(clips, spec.load_palette())
    written, kept = write_frames(frames, args.out)
    if args.preview:
        preview(frames, clips, args.preview)
    print(f"{len(frames)} placeholder frames: {len(written)} written, {len(kept)} kept as final art, "
          f"{len(frames) - len(written) - len(kept)} unchanged.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
