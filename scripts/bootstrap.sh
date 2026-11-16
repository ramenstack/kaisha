#!/usr/bin/env bash
# One-time developer setup for Kaisha.
set -euo pipefail
cd "$(dirname "$0")/.."

echo "==> Installing tooling (Brewfile)"
brew bundle --file=Brewfile

echo "==> Installing git hooks"
pre-commit install --hook-type pre-commit --hook-type commit-msg

if [[ ! -f Config/Local.xcconfig ]]; then
    cp Config/Local.example.xcconfig Config/Local.xcconfig
    echo "==> Created Config/Local.xcconfig — set DEVELOPMENT_TEAM to your Apple Developer Team ID"
fi

echo "==> Generating Kaisha.xcodeproj"
xcodegen generate

echo "==> Done. Try: swift test --package-path Packages/KaishaCore"
