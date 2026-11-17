"""WCAG 2.2 contrast check for Kaisha's design tokens (PRD §7 accessibility, design profile).

    python3 -I -B scripts/a11y/contrast.py

Reads the light/dark token values from App/Style/Theme.swift and checks every foreground /
background pairing the UI uses: text needs 4.5:1 (1.4.3), and the glyphs, fills and bars that
carry state need 3:1 against what they sit on (1.4.11). Exits 1 on any miss.
"""

import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
THEME = os.path.join(ROOT, "App", "Style", "Theme.swift")
TEXT, GRAPHIC = 4.5, 3.0
# macOS window and menu backgrounds the SwiftUI surfaces also sit on (light / dark).
SYSTEM = {"systemWindow": (0xECECEC, 0x1E1E1E), "white": (0xFFFFFF, 0xFFFFFF)}

# (foreground, background, minimum ratio, where it's used)
PAIRS = [
    ("textPrimary", "surface", TEXT, "all body text"),
    ("textPrimary", "surfaceRaised", TEXT, "cards"),
    ("textMuted", "surface", TEXT, "captions, secondary text"),
    ("textMuted", "surfaceRaised", TEXT, "card captions"),
    ("textMuted", "systemWindow", TEXT, "Settings and menu captions"),
    ("accentText", "surface", TEXT, "needs-you counts, removed lines in the diff"),
    ("accentText", "surfaceRaised", TEXT, "card badges"),
    ("accentText", "systemWindow", TEXT, "menu header count"),
    ("warningText", "surface", TEXT, "stale 'as of' times, warnings"),
    ("warningText", "systemWindow", TEXT, "Settings warnings"),
    ("doneText", "surface", TEXT, "'Enhanced Mode is on'"),
    ("doneText", "systemWindow", TEXT, "added lines in the diff"),
    ("white", "accentFill", TEXT, "white text on red badges and buttons"),
    ("accent", "surface", GRAPHIC, "needs-you glyphs, selection rings"),
    ("accent", "surfaceRaised", GRAPHIC, "critical usage bar"),
    ("warning", "surfaceRaised", GRAPHIC, "warning usage bar, waiting-on-PR glyphs"),
    ("done", "surfaceRaised", GRAPHIC, "normal usage bar, done glyphs"),
]


def theme_tokens(path=THEME):
    tokens = dict(SYSTEM)
    with open(path, encoding="utf-8") as handle:
        text = handle.read()
    for name, light, dark in re.findall(
            r"static let (\w+) = Color\.dynamic\(light: 0x([0-9A-Fa-f]{6}), dark: 0x([0-9A-Fa-f]{6})\)", text):
        tokens[name] = (int(light, 16), int(dark, 16))
    for name, value in re.findall(r"static let (\w+) = Color\(hex: 0x([0-9A-Fa-f]{6})\)", text):
        tokens[name] = (int(value, 16), int(value, 16))
    return tokens


def luminance(rgb):
    channels = [((rgb >> shift) & 0xFF) / 255 for shift in (16, 8, 0)]
    channels = [c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4 for c in channels]
    return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]


def ratio(a, b):
    high, low = sorted((luminance(a), luminance(b)), reverse=True)
    return (high + 0.05) / (low + 0.05)


def check(tokens):
    rows, failures = [], []
    for foreground, background, minimum, usage in PAIRS:
        if foreground not in tokens or background not in tokens:
            failures.append(f"missing token {foreground if foreground not in tokens else background}")
            continue
        for mode, index in (("light", 0), ("dark", 1)):
            value = ratio(tokens[foreground][index], tokens[background][index])
            ok = value >= minimum
            rows.append((f"{foreground} on {background} ({mode})", value, minimum, ok, usage))
            if not ok:
                failures.append(f"{foreground} on {background} ({mode}): {value:.2f}:1, needs {minimum}:1 — {usage}")
    return rows, failures


def main():
    rows, failures = check(theme_tokens())
    width = max(len(row[0]) for row in rows)
    for name, value, minimum, ok, usage in rows:
        print(f"{name.ljust(width)}  {value:5.2f}:1  (≥ {minimum})  {'ok  ' if ok else 'FAIL'}  {usage}")
    if failures:
        print(f"\n{len(failures)} contrast failure(s):", file=sys.stderr)
        for failure in failures:
            print(f"  - {failure}", file=sys.stderr)
        return 1
    print("\nAll token pairs meet WCAG 2.2 AA.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
