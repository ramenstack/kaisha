#!/usr/bin/env bash
# Run the same lint checks as CI.
set -euo pipefail
cd "$(dirname "$0")/.."

dirs=()
for d in App AppTests UITests Widget Bridge Packages; do [[ -d "$d" ]] && dirs+=("$d"); done

swiftlint lint --strict --quiet
swift format lint --strict -r "${dirs[@]}"
echo "lint: ok"
