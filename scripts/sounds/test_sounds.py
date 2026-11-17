"""Tests for the office sounds: python3 -I -B scripts/sounds/test_sounds.py"""

import os
import shutil
import struct
import sys
import tempfile
import unittest
import wave

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import synthesize  # noqa: E402

LIMITS = {"hanko": (0.15, 0.4, 0.55), "chime": (0.5, 1.5, 0.4)}  # min s, max s, max peak


def load(path):
    with wave.open(path, "rb") as handle:
        params = handle.getparams()
        frames = handle.readframes(params.nframes)
    samples = [value / 32767 for (value,) in struct.iter_unpack("<h", frames)]
    return params, samples


class SoundTests(unittest.TestCase):
    def check(self, path, name):
        params, samples = load(path)
        self.assertEqual((params.nchannels, params.sampwidth, params.framerate), (1, 2, 44_100), name)
        shortest, longest, loudest = LIMITS[name]
        self.assertTrue(shortest <= len(samples) / 44_100 <= longest, f"{name}: {len(samples) / 44_100:.2f} s")
        self.assertLessEqual(max(abs(v) for v in samples), loudest, f"{name} is too loud")
        self.assertEqual(samples[0], 0.0, f"{name} must start at silence (no click)")
        self.assertEqual(samples[-1], 0.0, f"{name} must end at silence (no click)")
        self.assertLess(abs(sum(samples) / len(samples)), 0.02, f"{name} has a DC offset")

    def test_fresh_synthesis(self):
        out = tempfile.mkdtemp(prefix="kaisha-sounds-")
        self.addCleanup(shutil.rmtree, out)
        self.assertEqual(synthesize.main(["--out", out]), 0)
        for name in synthesize.SOUNDS:
            self.check(os.path.join(out, f"{name}.wav"), name)

    def test_bundled_sounds(self):
        for name in synthesize.SOUNDS:
            self.check(os.path.join(synthesize.OUT, f"{name}.wav"), name)

    def test_every_cue_has_a_sound(self):
        # SoundCue in KaishaCore (OfficeSounds.swift) plays <cue>.wav from the app bundle.
        cues = os.path.join(synthesize.ROOT, "Packages", "KaishaCore", "Sources", "KaishaCore", "Presentation",
                            "OfficeSounds.swift")
        with open(cues, encoding="utf-8") as handle:
            text = handle.read()
        for name in synthesize.SOUNDS:
            self.assertIn(f"case {name}", text)


if __name__ == "__main__":
    unittest.main(verbosity=1)
