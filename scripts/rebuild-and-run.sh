#!/bin/sh
# Rebuilds Kaisha (Debug) from main and relaunches it — the same build as ⌘R in Xcode.
#
#   scripts/rebuild-and-run.sh               # pull main, build, quit the old copy, open the new one
#   scripts/rebuild-and-run.sh --no-pull     # build whatever is checked out
#   scripts/rebuild-and-run.sh --no-relaunch # build only
#
# Signs with the team in Config/Local.xcconfig (see Config/Local.example.xcconfig); without it the
# build is unsigned and the widget's App Group won't work. Reads ~/.claude only when Kaisha runs;
# this script never changes Claude Code settings.
set -eu
cd "$(dirname "$0")/.."

pull=1
relaunch=1
for arg in "$@"; do
    case "$arg" in
        --no-pull) pull=0 ;;
        --no-relaunch) relaunch=0 ;;
        -h | --help) sed -n '2,10p' "$0"; exit 0 ;;
        *) echo "rebuild-and-run: unknown option $arg (try --help)" >&2; exit 2 ;;
    esac
done

for tool in git xcodegen xcodebuild; do
    command -v "$tool" >/dev/null 2>&1 || { echo "rebuild-and-run: $tool not found; run scripts/bootstrap.sh" >&2; exit 1; }
done

if [ "$pull" = 1 ]; then
    branch=$(git rev-parse --abbrev-ref HEAD)
    if [ "$branch" != main ]; then
        echo "rebuild-and-run: on '$branch', not main. Run 'git switch main' first, or pass --no-pull." >&2
        exit 1
    fi
    echo "==> Pulling main"
    git pull --ff-only --quiet
fi

echo "==> Generating the Xcode project"
xcodegen generate --quiet

signing=""
if [ ! -f Config/Local.xcconfig ]; then
    echo "    No Config/Local.xcconfig: building unsigned (copy Config/Local.example.xcconfig to sign)."
    signing="CODE_SIGNING_ALLOWED=NO"
fi

echo "==> Building Kaisha (Debug) at $(git rev-parse --short HEAD)"
products=$(xcodebuild -scheme Kaisha -configuration Debug -showBuildSettings 2>/dev/null |
    awk -F' = ' '$1 ~ /^ *BUILT_PRODUCTS_DIR$/ { print $2; exit }')
[ -n "$products" ] || { echo "rebuild-and-run: couldn't find the build folder" >&2; exit 1; }
# shellcheck disable=SC2086 # $signing is empty or one word
xcodebuild -scheme Kaisha -configuration Debug -destination "platform=macOS,arch=$(uname -m)" \
    -onlyUsePackageVersionsFromResolvedFile -quiet build $signing
app="$products/Kaisha.app"
[ -d "$app" ] || { echo "rebuild-and-run: build finished but $app is missing" >&2; exit 1; }
echo "    Built $app"

if [ "$relaunch" = 0 ]; then
    echo "Done (not relaunched)."
    exit 0
fi

echo "==> Relaunching"
if pgrep -x Kaisha >/dev/null 2>&1; then
    osascript -e 'tell application id "com.ianmapa.kaisha" to quit' >/dev/null 2>&1 || true
    waited=0
    while pgrep -x Kaisha >/dev/null 2>&1 && [ "$waited" -lt 20 ]; do
        sleep 0.5
        waited=$((waited + 1))
    done
    if pgrep -x Kaisha >/dev/null 2>&1; then
        echo "    Kaisha didn't quit within 10 s; stopping it."
        pkill -x Kaisha || true
        sleep 1
    fi
fi
open "$app"
echo "Kaisha is running the build from $(git rev-parse --short HEAD)."
echo "Next: Settings… → Enhanced Mode → Enable Enhanced Mode (docs/guides/enhanced-mode.md)."
