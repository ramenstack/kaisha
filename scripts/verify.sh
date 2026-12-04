#!/bin/bash
# Kaisha's checks, on your Mac or in CI. GitHub CI (.github/workflows/ci.yml) runs `--job macos`
# on an `xcode-27` runner for every pull request that changes code, and the same checks as
# `--job lint` on Linux; `ci-ok` needs both. Run it here before pushing to catch failures early.
#
# Usage: scripts/verify.sh [--job lint|macos|all]      (default: all)
#   lint   the same checks as CI's `lint` job: gitleaks, SwiftLint, docs, sprites, sounds,
#          contrast, perf audit logic, release appcast tool, Semgrep
#   macos  the macOS checks: core tests, unsigned build, app snapshot + UI smoke tests, bridge
#          contract, status line wrapper. Every step gets a temp KAISHA_HOME and
#          KAISHA_CLAUDE_ROOT (the app hosting the tests too), so the real ~/.claude, ~/.kaisha
#          and Application Support are never touched. Every Kaisha you have open is closed for the
#          app tests (an office panel can cover their windows) and reopened at the end, pass or fail.
#          The app tests take the screen: one run at a time on this Mac, others wait their turn
#
# The lint job uses the tool versions CI pins (read from ci.yml): a different gitleaks or SwiftLint
# fails the run; a different Semgrep is reported. Keep the lint job in step with ci.yml.
#
# On your Mac it refuses to run unless HEAD contains origin/main, so a pass covers main's latest
# changes too (GitHub CI tests a pull request merged with main): merge main into the branch first.
# In GitHub Actions (GITHUB_ACTIONS=true) it tests the checkout as it is.
#
# The UI smoke tests need macOS Automation Mode. Allow Xcode to turn it on without a password,
# once (it asks for yours):
#   automationmodetool enable-automationmode-without-authentication
# Without that, the macos job stops before the tests instead of hanging. GitHub's runners allow it.
set -uo pipefail

job="all"
while [ $# -gt 0 ]; do
    case "$1" in
        --job) job="${2:-}"; shift 2 ;;
        -h|--help) sed -n 2,26p "$0"; exit 0 ;;
        *) echo "verify: unknown argument $1 (see --help)" >&2; exit 2 ;;
    esac
done
case "$job" in lint|macos|all) ;; *) echo "verify: --job must be lint, macos or all" >&2; exit 2 ;; esac

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT" || exit 2
CI=.github/workflows/ci.yml
pin() { grep -o "$1" "$CI" | head -1 | sed -E "s/$2//"; }
GITLEAKS_PIN="$(pin 'gitleaks:v[0-9.]*' '^gitleaks:v')"
SWIFTLINT_PIN="$(pin 'swiftlint:[0-9.]*' '^swiftlint:')"
SEMGREP_PIN="$(pin 'semgrep==[0-9.]*' '^semgrep==')"
notes=()

ON_CI=""
[ "${GITHUB_ACTIONS:-}" = true ] && ON_CI=1

# --- The tree under test must include main's latest changes ---------------------------------
# Not in GitHub Actions: a pull request run already tests the PR merged with main, and a run
# started on a branch (release-please's) tests that branch as it is.
if [ -z "$ON_CI" ]; then
    git fetch -q origin main 2>/dev/null || notes+=("couldn't fetch origin; compared with the last fetched main")
    if ! git merge-base --is-ancestor origin/main HEAD 2>/dev/null; then
        echo "verify: refused. HEAD ($(git rev-parse --short HEAD)) doesn't contain origin/main ($(git rev-parse --short origin/main))."
        echo "  CI tests a pull request merged with main. Merge main into this branch, then run again:"
        echo "  git merge origin/main"
        exit 2
    fi
fi

step() { # step NAME COMMAND...: runs one step, stops the run on failure (like a CI job)
    local name="$1"; shift
    echo "── $name"
    if "$@"; then
        echo "   PASS  $name"
    else
        echo "   FAIL  $name"
        echo "verify: FAILED in \"$name\" (job $job, HEAD $(git rev-parse --short HEAD))"
        exit 1
    fi
}
need_version() { # need_version TOOL WANT GOT
    if [ "$2" != "$3" ]; then
        echo "   $1 $3 is installed, but CI pins $2. Install $2 so the check matches CI."
        return 1
    fi
}

secrets_scan() { # CI scans a fresh checkout, so scan only the tracked files of HEAD
    local tree
    tree="$(mktemp -d "${TMPDIR:-/tmp}/kaisha-verify.XXXXXX")" || return 1
    git archive HEAD | tar -x -C "$tree"
    gitleaks dir "$tree" --no-banner --redact
    local status=$?
    rm -r "$tree"
    return $status
}

lint_job() {
    step "gitleaks $GITLEAKS_PIN" need_version gitleaks "$GITLEAKS_PIN" "$(gitleaks version 2>/dev/null)"
    step "Secrets scan (gitleaks dir)" secrets_scan
    step "SwiftLint $SWIFTLINT_PIN" need_version swiftlint "$SWIFTLINT_PIN" "$(swiftlint version 2>/dev/null)"
    step "SwiftLint --strict" swiftlint lint --strict --quiet
    step "Docs converter tests" python3 -I -B scripts/docs/test_markdown.py
    step "Docs HTML matches the Markdown" scripts/build-docs.sh --check
    step "Sprite tool tests" python3 -I -B scripts/sprites/test_sprites.py
    step "Sprites match the art spec" scripts/check-sprites.sh
    step "Sounds" python3 -I -B scripts/sounds/test_sounds.py
    step "Contrast (WCAG 2.2 AA)" python3 -I -B scripts/a11y/contrast.py
    step "Perf audit logic" python3 -I -B scripts/perf/test_audit.py
    step "Release appcast tool" python3 -I -B scripts/release/test_appcast.py
    local semgrep_version
    semgrep_version="$(semgrep --version 2>/dev/null)"
    [ "$semgrep_version" = "$SEMGREP_PIN" ] || notes+=("Semgrep $semgrep_version ran; CI pins $SEMGREP_PIN")
    step "Semgrep p/default" semgrep scan --config p/default --metrics=off --error --quiet
}

automation_mode() { # on now, or Xcode may turn it on for the UI tests without a password
    local status
    status="$(automationmodetool 2>/dev/null)"
    if grep -q "Automation Mode is enabled" <<< "$status" \
        || grep -q "DOES NOT REQUIRE user authentication" <<< "$status"; then return 0; fi
    if [ -n "$ON_CI" ]; then # GitHub's runners set up UI testing their own way
        echo "   automationmodetool: ${status:-no answer}"
        echo "   GitHub Actions runner: going on; the UI smoke tests show whether they can run"
        return 0
    fi
    echo "   The UI smoke tests need macOS Automation Mode, which needs a password to turn on."
    echo "   Allow it without one, once (asks for your password):"
    echo "     automationmodetool enable-automationmode-without-authentication"
    return 1
}

# Every Kaisha you have open (/Applications, Debug builds from other worktrees) is closed for the app
# tests and reopened when the run ends, passed or failed: an always-on-top office panel can cover the
# windows the UI tests click. The app tests also take the screen and Kaisha's bundle ID, so one run
# at a time on this Mac gets them; a run from another worktree waits for the lock. On exit, the temp
# roots are removed too.
ISOLATED=""
RELAUNCH=()
APP_TEST_LOCK=/tmp/kaisha-app-tests.lock
LOCKED=""
on_exit() {
    [ -z "$ISOLATED" ] || rm -rf "$ISOLATED"
    local app
    for app in ${RELAUNCH[@]+"${RELAUNCH[@]}"}; do
        pgrep -f "^$app/Contents/MacOS/Kaisha" >/dev/null 2>&1 && continue
        echo "── Reopening $app"
        # Without the run's temp roots: the reopened app must use the real ones.
        env -u KAISHA_HOME -u KAISHA_CLAUDE_ROOT -u TEST_RUNNER_KAISHA_HOME -u TEST_RUNNER_KAISHA_CLAUDE_ROOT \
            open -g "$app" || echo "   couldn't reopen it: open $app by hand"
    done
    [ -z "$LOCKED" ] || rm -rf "$APP_TEST_LOCK"
}
trap on_exit EXIT

lock_app_tests() { # one app test run at a time on this Mac; waits up to 30 min for another
    local owner waited=0
    until mkdir "$APP_TEST_LOCK" 2>/dev/null; do
        owner="$(cat "$APP_TEST_LOCK/owner" 2>/dev/null)"
        if [ -n "$owner" ] && ! kill -0 "${owner%% *}" 2>/dev/null; then
            rm -rf "$APP_TEST_LOCK" # its run ended without unlocking
            continue
        fi
        if [ "$waited" -ge 1800 ]; then
            echo "   another run has held the app tests for 30 min (${owner:-owner unknown})."
            echo "   If none is running, remove $APP_TEST_LOCK and run again."
            return 1
        fi
        [ "$waited" -gt 0 ] || echo "   another run has the app tests (${owner:-its pid not recorded yet}); waiting"
        sleep 5
        waited=$((waited + 5))
    done
    LOCKED=1
    echo "$$ $ROOT" > "$APP_TEST_LOCK/owner"
    [ "$waited" -eq 0 ] || echo "   waited $waited s"
}

close_running_kaisha() { # close every Kaisha you have open; on_exit reopens them
    local pid exe app i alive pids=()
    for pid in $(pgrep -x Kaisha); do
        exe="$(ps -o comm= -p "$pid")"
        case "$exe" in
            "$ROOT"/build/*) echo "   a test build of this tree is running; left alone"; continue ;;
            */Kaisha.app/Contents/MacOS/Kaisha) app="${exe%/Contents/MacOS/Kaisha}" ;;
            *) echo "   Kaisha runs from an unexpected path ($exe); left open"; continue ;;
        esac
        kill -TERM "$pid" 2>/dev/null
        RELAUNCH+=("$app")
        pids+=("$pid")
        echo "   closing $app; reopened when the run ends"
    done
    [ ${#pids[@]} -gt 0 ] || { echo "   none to close"; return 0; }
    for i in 1 2 3 4 5 6 7 8 9 10; do
        alive=""
        for pid in "${pids[@]}"; do kill -0 "$pid" 2>/dev/null && alive=1; done
        [ -n "$alive" ] || return 0
        sleep 1
    done
    echo "   not all of them closed; an office panel may cover the UI tests' windows"
}

isolate() { # temp Kaisha and Claude Code roots for every macOS step, removed on exit
    ISOLATED="$(mktemp -d "${TMPDIR:-/tmp}/kaisha-verify-macos.XXXXXX")" || return 1
    mkdir -p "$ISOLATED/home" "$ISOLATED/claude/sessions" || return 1
    export KAISHA_HOME="$ISOLATED/home" KAISHA_CLAUDE_ROOT="$ISOLATED/claude"
    # xcodebuild hands TEST_RUNNER_-prefixed variables to the test process (the hosting app).
    export TEST_RUNNER_KAISHA_HOME="$KAISHA_HOME" TEST_RUNNER_KAISHA_CLAUDE_ROOT="$KAISHA_CLAUDE_ROOT"
}

# Xcode makes the UI test runner from Apple's XCTRunner and rewrites its Info.plist. With
# CODE_SIGNING_ALLOWED=NO nothing signs it again, so its bundle signature is invalid, and macOS kills
# it before it connects ("Test crashed with signal kill before establishing connection"). GitHub's
# runners let it run; a personal Mac doesn't. An ad hoc signature on the runner and its test bundle
# fixes that; the app, widget and bridge stay unsigned.
sign_ui_test_runner() {
    local runner=build/DerivedData/Build/Products/Debug/KaishaUITests-Runner.app
    codesign --force --sign - "$runner/Contents/PlugIns/KaishaUITests.xctest" &&
        codesign --force --sign - "$runner" &&
        codesign --verify --strict --deep "$runner"
}

macos_job() {
    echo "   $(xcodebuild -version | head -1), macOS $(sw_vers -productVersion)"
    step "Temp KAISHA_HOME and KAISHA_CLAUDE_ROOT" isolate
    step "KaishaCore tests" swift test --package-path Packages/KaishaCore --parallel
    step "xcodegen generate" xcodegen generate
    step "Build app, widget and bridge (unsigned)" xcodebuild -project Kaisha.xcodeproj -scheme Kaisha \
        -destination 'platform=macOS' -quiet -derivedDataPath build/DerivedData \
        -onlyUsePackageVersionsFromResolvedFile build CODE_SIGNING_ALLOWED=NO
    step "Automation Mode for the UI smoke tests" automation_mode
    step "Build the test products (unsigned)" xcodebuild -project Kaisha.xcodeproj -scheme Kaisha \
        -destination 'platform=macOS' -quiet -derivedDataPath build/DerivedData \
        -onlyUsePackageVersionsFromResolvedFile build-for-testing CODE_SIGNING_ALLOWED=NO
    step "Sign the UI test runner ad hoc" sign_ui_test_runner
    step "One app test run at a time on this Mac" lock_app_tests
    step "Close the Kaishas you have open (reopened at the end)" close_running_kaisha
    step "App snapshot + UI smoke tests" xcodebuild -project Kaisha.xcodeproj -scheme Kaisha \
        -destination 'platform=macOS' -quiet -derivedDataPath build/DerivedData \
        -onlyUsePackageVersionsFromResolvedFile -resultBundlePath "build/AppTests-$(date +%s).xcresult" \
        test-without-building CODE_SIGNING_ALLOWED=NO
    local bridge=build/DerivedData/Build/Products/Debug/Kaisha.app/Contents/Helpers/kaisha-bridge
    step "Bridge contract" scripts/test-bridge-contract.sh "$bridge"
    step "Status line wrapper is byte-identical" scripts/test-statusline-wrapper.sh "$bridge"
}

if [ -n "$ON_CI" ]; then
    echo "verify: job $job at $(git rev-parse --short HEAD) (GitHub Actions)"
else
    echo "verify: job $job at $(git rev-parse --short HEAD) (contains origin/main $(git rev-parse --short origin/main))"
fi
started=$(date +%s)
case "$job" in
    lint) lint_job ;;
    macos) macos_job ;;
    all) lint_job; macos_job ;;
esac
for note in "${notes[@]+"${notes[@]}"}"; do echo "note: $note"; done
echo "verify: PASS (job $job, $(( $(date +%s) - started )) s)"
