#!/bin/sh
# Regenerates docs/html/ from the repository's Markdown (README, PRD, docs/, ADRs, CLAUDE.md).
# Pass --check to verify docs/html/ is up to date without writing (used by pre-commit and CI).
set -eu
cd "$(dirname "$0")/.."
exec python3 -I -B scripts/docs/build.py "$@"
