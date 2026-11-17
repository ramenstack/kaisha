#!/bin/sh
# Validates App/Resources/Sprites against the art spec (docs/art/prompt-guide.md): names, frame sizes,
# PNG-32, alpha, feet anchor, palette and the palette-swap map. Used by pre-commit and CI.
# Placeholder frames: python3 -I -B scripts/sprites/generate_placeholders.py
set -eu
cd "$(dirname "$0")/.."
exec python3 -I -B scripts/sprites/check_sprites.py "$@"
