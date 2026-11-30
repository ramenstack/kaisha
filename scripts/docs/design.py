"""Minimal App II for the docs site: CSS variables from tokens.json, icons from bundle.js.

scripts/docs/minimal-app/ holds verbatim copies of the design system's tokens.json, bundle.css and
bundle.js (https://claude.ai/artifact/BF1zZg15cn9sDFRkWBah94, project/). Refresh them from there;
never hand-edit them. This module turns them into what a static page needs:

- tokens_css(): every token as a CSS variable. Dark is the default (`:root`), light applies
  under `[data-theme="light"]`, and with no choice made the reader's system setting picks.
- icon(name): the system's 16px line icons as inline SVG (the same paths MinimalApp.icon draws).
"""

import json
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
SYSTEM = os.path.join(HERE, "minimal-app")
TOKENS = os.path.join(SYSTEM, "tokens.json")
BUNDLE_CSS = os.path.join(SYSTEM, "bundle.css")
BUNDLE_JS = os.path.join(SYSTEM, "bundle.js")
THEMES = ("dark", "light")


def _themed(families, resolve):
    """{theme: [(name, value)]} for every token of `families`, aliases resolved per theme."""
    out = {theme: [] for theme in THEMES}
    for family in families:
        for token in family.get("tokens", []):
            value = token["value"]
            for theme in THEMES:
                raw = value.get(theme, value.get(THEMES[0])) if isinstance(value, dict) else value
                out[theme].append((token["name"], resolve(raw, theme)))
    return out


def tokens_css():
    """CSS variables for both themes. Light also follows prefers-color-scheme unless a theme is set."""
    with open(TOKENS, encoding="utf-8") as handle:
        tokens = json.load(handle)
    colours = {t["name"]: t["value"] for t in tokens["color"]["tokens"]}

    def resolve(raw, theme):
        alias = re.fullmatch(r"\{([A-Za-z0-9_.-]+)\}", str(raw))
        if not alias:
            return str(raw)
        target = colours[alias.group(1)]
        return resolve(target.get(theme, target.get(THEMES[0])) if isinstance(target, dict) else target, theme)

    families = [tokens[name] for name in ("color", "spacing", "radius", "shadow", "size", "duration", "easing")
                if name in tokens]
    themed = _themed(families, resolve)
    fonts = "".join(f"--font-{name}: {stack};" for name, stack in tokens["type"]["families"].items())

    def block(theme):
        return "".join(f"--{name}: {value};" for name, value in themed[theme])

    return (f":root {{ color-scheme: dark; {fonts}{block('dark')} }}\n"
            f':root[data-theme="light"] {{ color-scheme: light; {block("light")} }}\n'
            f'@media (prefers-color-scheme: light) {{ :root:not([data-theme]) {{ color-scheme: light; '
            f"{block('light')} }} }}\n"
            f"@media print {{ :root, :root[data-theme] {{ color-scheme: light; {block('light')} }} }}")


def _icon_paths():
    with open(BUNDLE_JS, encoding="utf-8") as handle:
        source = handle.read()
    table = source[source.index("var P = {"):source.index("};", source.index("var P = {"))]
    return {name: paths for name, paths in re.findall(r"""^\s*'?([a-z-]+)'?: '(.*)',?$""", table, re.M)}


ICONS = _icon_paths()


def icon(name, cls=""):
    """One of the system's line icons as inline SVG; colour comes from `currentColor`."""
    klass = f"ma-i {cls}".strip()
    return (f'<svg class="{klass}" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.5" '
            f'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" focusable="false">'
            f"{ICONS[name]}</svg>")


def bundle_css():
    with open(BUNDLE_CSS, encoding="utf-8") as handle:
        return handle.read().strip()
