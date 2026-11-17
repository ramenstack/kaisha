"""Synthesizes Kaisha's office sounds (original, script-generated; no downloaded assets).

    python3 -I -B scripts/sounds/synthesize.py [--out DIR]

Writes 16-bit mono 44.1 kHz WAV files into App/Resources/Sounds/:
  hanko.wav  a soft, low stamp thump — a permission request was answered
  chime.wav  a gentle two-note chime — a session needs you
Both are short, quiet (peaks well under full scale) and start and end at silence, so they never
click. Sounds are off by default (Settings → General → Alerts).
"""

import argparse
import math
import os
import struct
import sys
import wave

RATE = 44_100
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "App", "Resources", "Sounds")


def silence(seconds):
    return [0.0] * int(RATE * seconds)


def mix(into, samples, start_seconds=0.0):
    offset = int(RATE * start_seconds)
    if len(into) < offset + len(samples):
        into.extend([0.0] * (offset + len(samples) - len(into)))
    for index, value in enumerate(samples):
        into[offset + index] += value
    return into


def noise(count, seed=0x4B41):
    """Deterministic white noise in [-1, 1] (a small LCG, so output is identical everywhere)."""
    state = seed
    out = []
    for _ in range(count):
        state = (state * 1_103_515_245 + 12_345) & 0x7FFFFFFF
        out.append(state / 0x3FFFFFFF - 1.0)
    return out


def smooth(samples, width):
    """Moving average: a crude low-pass that keeps the noise burst soft (paper, not hiss)."""
    out, total = [], 0.0
    for index, value in enumerate(samples):
        total += value
        if index >= width:
            total -= samples[index - width]
        out.append(total / width)
    return out


def hanko():
    """A low thump whose pitch drops (the stamp hitting the desk) plus a short papery slap."""
    length = int(RATE * 0.22)
    thump, phase = [], 0.0
    for index in range(length):
        t = index / RATE
        frequency = 62 + 58 * math.exp(-t / 0.025)  # 120 Hz falling to ~62 Hz
        phase += 2 * math.pi * frequency / RATE
        envelope = (1 - math.exp(-t / 0.002)) * math.exp(-t / 0.045)
        thump.append(0.9 * envelope * math.sin(phase))
    slap = smooth(noise(int(RATE * 0.03)), 6)
    slap = [0.35 * value * math.exp(-(i / RATE) / 0.006) for i, value in enumerate(slap)]
    return mix(thump, slap)


def bell(frequency, seconds, decay):
    """A soft bell: fundamental plus two quiet partials, fast attack, exponential decay."""
    out = []
    for index in range(int(RATE * seconds)):
        t = index / RATE
        envelope = (1 - math.exp(-t / 0.004)) * math.exp(-t / decay)
        tone = (math.sin(2 * math.pi * frequency * t)
                + 0.35 * math.sin(2 * math.pi * frequency * 2.0 * t) * math.exp(-t / (decay / 2))
                + 0.12 * math.sin(2 * math.pi * frequency * 3.01 * t) * math.exp(-t / (decay / 3)))
        out.append(envelope * tone)
    return out


def chime():
    """Two gentle descending notes (G5 then E5), like an office intercom."""
    out = bell(783.99, 0.55, 0.16)
    return mix(out, bell(659.25, 0.75, 0.22), 0.17)


def finish(samples, peak, fade_seconds=0.02):
    """Normalizes to `peak` (0..1 of full scale) and fades the tail to exact silence."""
    top = max(abs(value) for value in samples) or 1.0
    scaled = [value * peak / top for value in samples]
    fade = min(len(scaled), int(RATE * fade_seconds))
    for index in range(fade):
        scaled[len(scaled) - fade + index] *= 1 - (index + 1) / fade
    scaled[0] = 0.0
    return scaled


def encode(samples):
    return b"".join(struct.pack("<h", max(-32767, min(32767, round(value * 32767)))) for value in samples)


def write(path, samples):
    with wave.open(path, "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(RATE)
        handle.writeframes(encode(samples))


SOUNDS = {
    "hanko": lambda: finish(hanko(), peak=0.5),
    "chime": lambda: finish(chime(), peak=0.35),
}


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--out", default=OUT)
    args = parser.parse_args(argv)
    os.makedirs(args.out, exist_ok=True)
    for name, make in SOUNDS.items():
        samples = make()
        write(os.path.join(args.out, f"{name}.wav"), samples)
        print(f"{name}.wav: {len(samples) / RATE:.2f} s, peak {max(abs(v) for v in samples):.2f}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
