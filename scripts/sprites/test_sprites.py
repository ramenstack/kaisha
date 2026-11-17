"""Tests for the sprite tools: python3 -I -B scripts/sprites/test_sprites.py"""

import json
import os
import random
import shutil
import struct
import sys
import tempfile
import unittest
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import check_sprites  # noqa: E402
import generate_placeholders as generator  # noqa: E402
import pngio  # noqa: E402
import spec  # noqa: E402


def read_bytes(path):
    with open(path, "rb") as handle:
        return handle.read()


class SpriteFixture(unittest.TestCase):
    """A temp Sprites folder with the real swap map and freshly generated placeholder frames."""

    @classmethod
    def setUpClass(cls):
        cls.clips, _ = spec.load_guide()
        cls.frames = generator.build(cls.clips, spec.load_palette())

    def setUp(self):
        self.temp = tempfile.mkdtemp(prefix="kaisha-sprites-")
        self.addCleanup(shutil.rmtree, self.temp)
        self.sprites = os.path.join(self.temp, "Sprites")
        self.atlas = os.path.join(self.sprites, "Characters.atlas")
        os.makedirs(self.atlas)
        shutil.copy(spec.SWAP_MAP, self.sprites)
        generator.write_frames(self.frames, self.atlas)

    def problems(self, palette=spec.PALETTE):
        return check_sprites.check(self.sprites, palette, spec.GUIDE).problems

    def frame(self, name):
        return [row[:] for row in self.frames[name]]

    def assertProblem(self, fragment):
        problems = self.problems()
        self.assertTrue(any(fragment in p for p in problems), f"expected {fragment!r} in {problems}")


class CheckerTests(SpriteFixture):
    def test_generated_placeholders_pass(self):
        self.assertEqual(self.problems(), [])

    def test_every_catalog_clip_is_generated(self):
        self.assertEqual(len(self.frames), sum(self.clips.values()))
        self.assertIn("salaryman_hankorequest_sw_02", self.frames)
        self.assertIn("salaryman_walk_ne_06", self.frames)

    def test_wrong_size(self):
        pngio.write(os.path.join(self.atlas, "salaryman_bow_sw_01.png"), [[None] * 32 for _ in range(40)])
        self.assertProblem("must be 32x48")

    def test_semi_transparent_pixel(self):
        pixels = self.frame("salaryman_bow_sw_01")
        pixels[20][16] = (46, 58, 89, 128)
        pngio.write(os.path.join(self.atlas, "salaryman_bow_sw_01.png"), pixels)
        self.assertProblem("semi-transparent")

    def test_color_outside_palette(self):
        pixels = self.frame("salaryman_bow_sw_01")
        pixels[20][16] = (1, 2, 3, 255)
        pngio.write(os.path.join(self.atlas, "salaryman_bow_sw_01.png"), pixels)
        self.assertProblem("not in kaisha-palette.gpl: #010203")

    def test_feet_off_the_ground_line(self):
        pixels = self.frame("salaryman_typing_sw_01")
        shifted = [[None] * 32] + pixels[:-1]  # one row lower: feet on row 44
        pngio.write(os.path.join(self.atlas, "salaryman_typing_sw_01.png"), shifted)
        self.assertProblem("feet must rest on row 43")

    def test_feet_off_center(self):
        pixels = self.frame("salaryman_typing_sw_01")
        shifted = [[None] * 3 + row[:-3] for row in pixels]
        pngio.write(os.path.join(self.atlas, "salaryman_typing_sw_01.png"), shifted)
        self.assertProblem("feet are centered at x = 19")

    def test_walk_may_move_its_feet_sideways(self):
        pixels = self.frame("salaryman_walk_sw_01")
        shifted = [[None] * 3 + row[:-3] for row in pixels]
        pngio.write(os.path.join(self.atlas, "salaryman_walk_sw_01.png"), shifted)
        self.assertEqual(self.problems(), [])

    def test_missing_frame(self):
        os.remove(os.path.join(self.atlas, "salaryman_nap_sw_03.png"))
        self.assertProblem("salaryman is missing 1 frame(s): salaryman_nap_sw_03.png")

    def test_unknown_names_and_files(self):
        pngio.write(os.path.join(self.atlas, "salaryman_dance_sw_01.png"), self.frame("salaryman_bow_sw_01"))
        with open(os.path.join(self.atlas, "notes.txt"), "w", encoding="utf-8") as handle:
            handle.write("x")
        problems = self.problems()
        self.assertTrue(any("salaryman_dance_sw_01.png: not a frame name" in p for p in problems), problems)
        self.assertTrue(any("notes.txt: only PNG frames" in p for p in problems), problems)

    def test_optional_base_must_be_complete(self):
        pngio.write(os.path.join(self.atlas, "ol_bow_sw_01.png"), self.frame("salaryman_bow_sw_01"))
        self.assertProblem("ol is missing")

    def test_not_png32(self):
        raw = b"".join(b"\x00" + b"\x00" * 32 for _ in range(48))
        data = (pngio.SIGNATURE + pngio._chunk(b"IHDR", struct.pack(">IIBBBBB", 32, 48, 8, 0, 0, 0, 0))
                + pngio._chunk(b"IDAT", zlib.compress(raw)) + pngio._chunk(b"IEND", b""))
        with open(os.path.join(self.atlas, "salaryman_bow_sw_01.png"), "wb") as handle:
            handle.write(data)
        self.assertProblem("must be PNG-32")

    def test_without_a_palette_32_colors_max(self):
        pixels = self.frame("salaryman_bow_sw_01")
        for index in range(40):
            pixels[47 - index // 32][index % 32] = (index, 0, 200, 255)
        pngio.write(os.path.join(self.atlas, "salaryman_bow_sw_01.png"), pixels)
        problems = self.problems(palette=os.path.join(self.temp, "missing.gpl"))
        self.assertTrue(any("colors; the spec allows 32" in p for p in problems), problems)

    def test_unknown_atlas_folder(self):
        os.makedirs(os.path.join(self.sprites, "Extras.atlas"))
        self.assertProblem("Extras.atlas: unknown sprite folder")


class SwapMapTests(unittest.TestCase):
    def setUp(self):
        self.swap = spec.load_swap_map()
        self.palette = spec.load_palette()

    def test_repository_map_is_valid(self):
        self.assertEqual(spec.swap_problems(self.swap, self.palette), [])

    def test_wrong_key_count(self):
        self.swap["regions"]["tie"]["keys"].append("#010101")
        self.assertIn("palette-swap.json: tie needs exactly 2 keys", spec.swap_problems(self.swap, self.palette))

    def test_key_must_be_in_palette(self):
        self.swap["regions"]["tie"]["keys"][0] = "#010101"
        problems = spec.swap_problems(self.swap, self.palette)
        self.assertTrue(any("#010101 is not in kaisha-palette.gpl" in p for p in problems), problems)

    def test_palette_color_too_close_to_a_key(self):
        palette = self.palette + [("near-suit", (32, 40, 66))]
        problems = spec.swap_problems(self.swap, palette)
        self.assertTrue(any("near-suit #202842 is too close to the suit swap key" in p for p in problems), problems)

    def test_variant_shade_count(self):
        self.swap["regions"]["hair"]["variants"][1]["colors"].pop()
        problems = spec.swap_problems(self.swap, self.palette)
        self.assertIn("palette-swap.json: every hair variant needs a name and 3 colors", problems)

    def test_shared_key(self):
        self.swap["regions"]["tie"]["keys"][1] = self.swap["regions"]["suit"]["keys"][0]
        problems = spec.swap_problems(self.swap, self.palette)
        self.assertTrue(any("is used by both suit and tie" in p for p in problems), problems)

    def test_bad_hex_and_basis(self):
        self.swap["regions"]["hair"]["keys"][0] = "brown"
        self.swap["regions"]["hair"]["choose"] = "random"
        problems = spec.swap_problems(self.swap, self.palette)
        self.assertTrue(any("'brown' is not a #RRGGBB color" in p for p in problems), problems)
        self.assertTrue(any("hair.choose" in p for p in problems), problems)

    def test_ties_avoid_reserved_status_colors(self):
        reserved = {rgb for name, rgb in self.palette if name.startswith("status-")}
        for variant in self.swap["regions"]["tie"]["variants"]:
            for color in variant["colors"]:
                self.assertNotIn(spec.hex_rgb(color), reserved, variant["name"])


class GeneratorTests(SpriteFixture):
    def test_never_overwrites_final_art(self):
        path = os.path.join(self.atlas, "salaryman_bow_sw_01.png")
        final = self.frame("salaryman_bow_sw_01")
        final[10][10] = (245, 241, 232, 255)
        pngio.write(path, final)  # no placeholder mark = Ian's art
        before = read_bytes(path)
        written, kept = generator.write_frames(self.frames, self.atlas)
        self.assertEqual(kept, ["salaryman_bow_sw_01"])
        self.assertEqual(written, [])
        self.assertEqual(read_bytes(path), before)

    def test_regenerates_placeholders_deterministically(self):
        path = os.path.join(self.atlas, "salaryman_nap_sw_01.png")
        before = read_bytes(path)
        os.remove(path)
        written, _ = generator.write_frames(self.frames, self.atlas)
        self.assertEqual(written, ["salaryman_nap_sw_01"])
        self.assertEqual(read_bytes(path), before)
        self.assertTrue(pngio.read(path).placeholder)

    def test_draws_hair_suit_and_tie_with_swap_keys_only(self):
        keys = {spec.hex_rgb(k) for region in spec.load_swap_map()["regions"].values() for k in region["keys"]}
        used = {p[:3] for pixels in self.frames.values() for row in pixels for p in row if p}
        self.assertTrue(keys <= used, "every swap key should appear in the placeholders")


class PNGTests(unittest.TestCase):
    def test_decodes_every_filter_type(self):
        rng = random.Random(7)
        width, height = 5, 6
        rows = [[tuple(rng.randrange(256) for _ in range(4)) for _ in range(width)] for _ in range(height)]
        raw = bytearray()
        previous = bytes(width * 4)
        for y, row in enumerate(rows):
            line = bytes(v for pixel in row for v in pixel)
            kind = y % 5
            raw.append(kind)
            for i, value in enumerate(line):
                left = line[i - 4] if i >= 4 else 0
                up = previous[i]
                corner = previous[i - 4] if i >= 4 else 0
                predictor = [0, left, up, (left + up) // 2, pngio._paeth(left, up, corner)][kind]
                raw.append((value - predictor) & 0xFF)
            previous = line
        data = (pngio.SIGNATURE + pngio._chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
                + pngio._chunk(b"IDAT", zlib.compress(bytes(raw))) + pngio._chunk(b"IEND", b""))
        self.assertEqual(pngio.decode(data).pixels, rows)

    def test_round_trip_and_placeholder_mark(self):
        pixels = [[(1, 2, 3, 255), None], [None, (4, 5, 6, 255)]]
        image = pngio.decode(pngio.encode(pixels, placeholder=True))
        self.assertTrue(image.placeholder)
        self.assertEqual(image.pixels, [[(1, 2, 3, 255), (0, 0, 0, 0)], [(0, 0, 0, 0), (4, 5, 6, 255)]])
        self.assertFalse(pngio.decode(pngio.encode(pixels)).placeholder)

    def test_rejects_non_png(self):
        with self.assertRaises(pngio.PNGError):
            pngio.decode(b"GIF89a")


class GuideTests(unittest.TestCase):
    def test_parses_ranges_and_optional_singles(self):
        clips, optional = spec.character_clips(
            "`salaryman_typing_sw_01..04.png` and `salaryman_base_sw_01.png`, `salaryman_walk_ne_01..06.png`")
        self.assertEqual(clips, {("typing", "sw"): 4, ("walk", "ne"): 6})
        self.assertEqual(optional, {"base_sw_01"})

    def test_repository_guide_matches_the_catalog_shape(self):
        clips, _ = spec.load_guide()
        self.assertEqual(clips[("bow", "sw")], 6)
        self.assertEqual(clips[("hankorequest", "sw")], 2)
        self.assertEqual(len(clips), 16)

    def test_rejects_frames_not_starting_at_01(self):
        with self.assertRaises(spec.SpecError):
            spec.character_clips("salaryman_bow_sw_02..06.png")


if __name__ == "__main__":
    unittest.main(verbosity=1)
