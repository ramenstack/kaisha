#!/bin/sh
# Live check of desks by activity (FR-33) and the waiting room (FR-32) in the real app, fully
# isolated from the real ~/.claude and ~/.kaisha (KAISHA_HOME + KAISHA_CLAUDE_ROOT temp dirs, no
# `claude` on PATH). Fake sessions are `sleep` processes with registry entries:
#   1. Busy (working) sits at a window desk, Quiet (idle 10 min) at a back desk, Longwait (idle
#      13 h) is in the waiting room, Gone (idle 61 h) is removed;
#   2. Quiet starts working and Busy has been idle 6 min: they swap zones;
#   3. Newbie arrives working and takes a free window desk; the walks have finished;
#   4. the Waiting Room window is on screen and its 2F floor rendered.
# Needs a Debug build (debug-state.json and the KAISHA_DEBUG_RENDER* hooks).
# Usage: scripts/desk-zones-check.sh path/to/Kaisha.app [dir-to-keep-the-renders]
set -u
APP="${1:?usage: $0 path/to/Kaisha.app [renders-dir]}"
KEEP="${2:-}"
WORK="$(mktemp -d /tmp/kzone.XXXXXX)" || exit 1   # short path: the socket must fit sun_path
HOME_DIR="$WORK/h"
CLAUDE="$WORK/c"
STATE="$HOME_DIR/AppSupport/debug-state.json"
mkdir -p "$HOME_DIR/AppSupport" "$CLAUDE/sessions"
printf '{"version":1000,"completedAt":"2026-01-01T00:00:00Z"}' > "$HOME_DIR/AppSupport/onboarding.json"

PIDS=""
for name in busy quiet longwait gone newbie; do
    sleep 600 &
    eval "PID_$name=$!"
    PIDS="$PIDS $!"
done
APP_PID=""
cleanup() {
    [ -n "$APP_PID" ] && kill "$APP_PID" 2>/dev/null
    for p in $PIDS; do kill "$p" 2>/dev/null; done
    wait 2>/dev/null
    if [ -n "$KEEP" ]; then mkdir -p "$KEEP" && cp "$WORK"/*.png "$KEEP"/ 2>/dev/null; fi
    rm -r "$WORK"
}
trap cleanup EXIT
failures=0

# register NAME STATUS SECONDS-SINCE-STATUS-CHANGED (atomic write, like Claude Code's own).
register() {
    eval "pid=\$PID_$1"
    python3 -I - "$CLAUDE/sessions/$pid.json" "$pid" "$1" "$2" "$3" <<'PY'
import json, os, subprocess, sys, time
path, pid, name, status, ago = sys.argv[1:]
start = subprocess.run(["ps", "-o", "lstart=", "-p", pid], capture_output=True, text=True,
                       env={"TZ": "UTC"}).stdout.strip()
number = ["busy", "quiet", "longwait", "gone", "newbie"].index(name) + 1
entry = {"pid": int(pid), "sessionId": f"20ae0000-0000-4000-8000-00000000000{number}", "cwd": f"/tmp/{name}",
         "name": name.capitalize(), "status": status, "entrypoint": "cli", "kind": "interactive",
         "procStart": start, "startedAt": int((time.time() - 3 * 86400) * 1000),
         "statusUpdatedAt": int((time.time() - float(ago)) * 1000)}
with open(path + ".tmp", "w") as f:
    json.dump(entry, f)
os.replace(path + ".tmp", path)
PY
}

# expect LABEL NAME=ZONE...: ZONE is window, back, waiting or absent.
expect() {
    python3 -I - "$STATE" "$@" <<'PY' || failures=$((failures + 1))
import json, sys
# OfficeLayout.desksByWindowDistance: its first half is the window zone, the window island's six
# desks (0-5; OfficeLayoutOverlapTests.testWindowZoneIsTheWindowIsland pins it).
WINDOW = {0, 1, 2, 3, 4, 5}
state_path, label, *wants = sys.argv[1:]
sessions = {s["name"]: s for s in json.load(open(state_path))["sessions"]}
def zone(desk):
    if desk == "waiting":
        return "waiting"
    if desk == "overflow":
        return "overflow"
    return "window" if int(desk) in WINDOW else "back"
print(f"--- {label}")
ok = True
for want in wants:
    name, expected = want.split("=")
    s = sessions.get(name)
    got = zone(s["desk"]) if s else "absent"
    mark = "ok  " if got == expected else "FAIL"
    ok &= got == expected
    where = f"desk {s['desk']} ({s['activity']})" if s else "not shown"
    print(f"  {mark} {name:<9} {where:<24} expected {expected}, got {got}")
sys.exit(0 if ok else 1)
PY
}

register busy busy 0
register quiet idle 600          # 10 min quiet: back zone
register longwait idle 46800     # 13 h quiet: waiting room
register gone idle 219600        # 61 h quiet = 12 h + 48 h in the waiting room + 1 h: removed

KAISHA_HOME="$HOME_DIR" KAISHA_CLAUDE_ROOT="$CLAUDE" PATH=/usr/bin:/bin KAISHA_DEBUG_REDUCE_MOTION=1 \
    KAISHA_DEBUG_RENDER="$WORK/office.png" KAISHA_DEBUG_RENDER_WAITING="$WORK/floor.png" \
    "$APP/Contents/MacOS/Kaisha" >/dev/null 2>&1 &
APP_PID=$!

for _ in $(seq 1 30); do [ -f "$STATE" ] && [ -f "$WORK/office.png" ] && break; sleep 1; done
sleep 4
expect "1. at launch" Busy=window Quiet=back Longwait=waiting Gone=absent
cp "$WORK/office.png" "$WORK/office-1-launch.png" 2>/dev/null

register quiet busy 0
register busy idle 360           # quiet 6 min: back zone
sleep 5
expect "2. Quiet starts working, Busy quiet 6 min" Quiet=window Busy=back Longwait=waiting Gone=absent

sleep 15                         # let the walks finish before the next render
register newbie busy 0
sleep 5
expect "3. Newbie arrives working" Newbie=window Quiet=window Busy=back Longwait=waiting Gone=absent
cp "$WORK/office.png" "$WORK/office-3-settled.png" 2>/dev/null

echo "--- 4. Waiting Room window"
cat > "$WORK/windows.swift" <<'SWIFT'
import CoreGraphics
let pid = Int32(CommandLine.arguments[1])!
let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
for w in list where (w[kCGWindowOwnerPID as String] as? Int32) == pid {
    print(w[kCGWindowName as String] as? String ?? "?")
}
SWIFT
WINDOWS="$(swift "$WORK/windows.swift" "$APP_PID" 2>/dev/null)"
if echo "$WINDOWS" | grep -qx "Waiting Room"; then
    echo "  ok   on screen (windows: $(echo "$WINDOWS" | paste -sd ',' -))"
elif [ -f "$WORK/floor.png" ]; then
    echo "  ok   floor rendered from the window (window names not readable here)"
else
    echo "  FAIL the Waiting Room window didn't open"
    failures=$((failures + 1))
fi
[ -f "$WORK/floor.png" ] || { echo "  FAIL no floor render"; failures=$((failures + 1)); }

if [ "$failures" -eq 0 ]; then echo "PASS: desks by activity and the waiting room work live"; else echo "FAILED: $failures"; fi
[ -n "$KEEP" ] && echo "Renders: $KEEP (office-1-launch, office-3-settled, floor)"
[ "$failures" -eq 0 ]
