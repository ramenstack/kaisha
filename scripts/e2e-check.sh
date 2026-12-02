#!/bin/sh
# End-to-end check of the Phase 1 primary journey on this Mac, fully isolated from the real
# ~/.claude and ~/.kaisha (KAISHA_HOME + KAISHA_CLAUDE_ROOT temp dirs, fake `gh` on PATH):
#   1. a fake live session (a `sleep` process with a matching registry entry) takes a desk; with
#      Enhanced Mode on and limit checks off, the time card offers a way to get plan limits while
#      the session is a desktop-app one, and waits for a reply once it's a terminal one;
#   2. a PermissionRequest piped through the real `kaisha-bridge hook` shows as needs-you
#      (measured; the PRD budget is 1 s) — and the bridge prints nothing and exits 0;
#   3. a status line frame brings plan limits (the time card fills in); transcript fixtures bring
#      tokens, cost and the prompt-cache countdown;
#   4. a fake `gh` brings the session's PR status;
#   5. relaunched with limit checks on (ADR-0007) and a stand-in `claude` (KAISHA_LIMITS_CHECK_BIN,
#      it prints a captured `rate_limit_event`), the time card fills in from a check. No real
#      Claude request is ever sent.
# Needs a Debug build (it reads the app's debug-state.json).
# Usage: scripts/e2e-check.sh path/to/Kaisha.app
set -u
APP="${1:?usage: $0 path/to/Kaisha.app}"
BRIDGE="$APP/Contents/Helpers/kaisha-bridge"
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
FIXTURES="$ROOT_DIR/Packages/KaishaCore/Tests/KaishaCoreTests/Fixtures"
WORK="$(mktemp -d /tmp/ke2e.XXXXXX)" || exit 1   # short path: the socket must fit sun_path
HOME_DIR="$WORK/h"
CLAUDE="$WORK/c"
SID="e2e00000-0000-4000-8000-000000000001"
STATE="$HOME_DIR/AppSupport/debug-state.json"
mkdir -p "$HOME_DIR" "$CLAUDE/sessions" "$CLAUDE/projects/p" "$WORK/repo" "$WORK/bin"

sleep 900 &
SPID=$!
APP_PID=""
cleanup() {
    [ -n "$APP_PID" ] && kill "$APP_PID" 2>/dev/null
    { kill "$SPID"; wait "$SPID"; } 2>/dev/null
    rm -r "$WORK"
}
trap cleanup EXIT
now_ms() { perl -MTime::HiRes=time -e 'printf "%d\n", time * 1000'; }
failures=0
fail() { echo "FAIL: $1"; failures=$((failures + 1)); }

# Registry entry for the fake session (procStart in `ps -o lstart` format, UTC), written atomically.
# $1 is its entrypoint: "claude-desktop" or "cli".
PROC_START="$(TZ=UTC ps -o lstart= -p "$SPID" | sed 's/^ *//;s/ *$//')"
STARTED_MS="$(perl -MTime::HiRes=time -e 'printf "%d\n", time * 1000')"
register() {
    python3 -I - "$CLAUDE/sessions/$SPID.json" "$SPID" "$SID" "$WORK/repo" "$PROC_START" "$STARTED_MS" "$1" <<'PY'
import json, os, sys
path, pid, sid, cwd, proc_start, started, entrypoint = sys.argv[1:]
with open(path + ".tmp", "w") as f:
    json.dump({"pid": int(pid), "sessionId": sid, "cwd": cwd, "name": "E2E session", "status": "idle",
               "entrypoint": entrypoint, "kind": "interactive", "procStart": proc_start,
               "startedAt": int(started)}, f)
os.replace(path + ".tmp", path)
PY
}
register claude-desktop
# Enhanced Mode reads as installed: the installer's own golden output, in the temp Claude root.
cp "$FIXTURES/settings/empty.installed.json" "$CLAUDE/settings.json"
# Its transcript (usage + branch), re-keyed to the fake session and moved to the last few minutes:
# Kaisha counts usage only inside its 8-day window, so the fixture's own dates would age out. Its
# cache writes get the 1-hour TTL breakdown that subscription sessions write today.
python3 -I - "$FIXTURES/transcripts/recent-1.jsonl" "$CLAUDE/projects/p/$SID.jsonl" "$SID" <<'PY'
import datetime, json, sys
source, target, sid = sys.argv[1:]
lines = [json.loads(line) for line in open(source, encoding="utf-8") if line.strip()]
def parse(value):
    return datetime.datetime.fromisoformat(value.replace("Z", "+00:00"))
stamps = [parse(line["timestamp"]) for line in lines if isinstance(line.get("timestamp"), str)]
shift = datetime.datetime.now(datetime.timezone.utc) - datetime.timedelta(minutes=5) - max(stamps)
with open(target, "w", encoding="utf-8") as out:
    for line in lines:
        if isinstance(line.get("timestamp"), str):
            moved = parse(line["timestamp"]) + shift
            line["timestamp"] = moved.isoformat(timespec="milliseconds").replace("+00:00", "Z")
        message = line.get("message")
        usage = message.get("usage") if isinstance(message, dict) else None
        if isinstance(usage, dict) and usage.get("cache_creation_input_tokens"):
            usage["cache_creation"] = {"ephemeral_1h_input_tokens": usage["cache_creation_input_tokens"],
                                       "ephemeral_5m_input_tokens": 0}
        out.write(json.dumps(line).replace("00000000-0000-4000-8000-000000000006", sid) + "\n")
PY
# A fake gh: an open PR with failing CI and changes requested.
cat > "$WORK/bin/gh" <<'GH'
#!/bin/sh
case "$2" in
  list) echo '[{"number":42,"url":"https://github.com/example/repo/pull/42","title":"E2E change","isDraft":false}]' ;;
  view) echo '{"number":42,"url":"https://github.com/example/repo/pull/42","title":"E2E change","state":"OPEN","isDraft":false,"reviewDecision":"CHANGES_REQUESTED","statusCheckRollup":[{"status":"COMPLETED","conclusion":"FAILURE"}]}' ;;
esac
GH
chmod +x "$WORK/bin/gh"

state() { python3 -I -c "import json,sys,time;d=json.load(open(sys.argv[1]));print(eval(sys.argv[2]))" "$STATE" "$1" 2>/dev/null; }
wait_for() { # $1 = python expression on d, $2 = timeout seconds
    deadline=$(( $(now_ms) + $2 * 1000 ))
    while [ "$(now_ms)" -lt "$deadline" ]; do
        [ "$(state "$1")" = "True" ] && return 0
        sleep 0.01
    done
    return 1
}
session='next((s for s in d["sessions"] if s["name"]=="E2E session"),{})'

BEFORE="$(pgrep -f "$APP/Contents/MacOS/Kaisha" | tr '\n' ' ')"
# Limit checks off for steps 1-4 whatever your own Settings say (this launch only, NSArgumentDomain).
open -n --env KAISHA_HOME="$HOME_DIR" --env KAISHA_CLAUDE_ROOT="$CLAUDE" --env PATH="$WORK/bin:/usr/bin:/bin" "$APP" \
    --args -limits.checkEnabled NO
sleep 1
for pid in $(pgrep -f "$APP/Contents/MacOS/Kaisha"); do case " $BEFORE " in *" $pid "*) ;; *) APP_PID=$pid ;; esac; done

echo "1. fake live session takes a desk; the time card offers a way to get plan limits"
wait_for "$session.get('desk') not in (None,'overflow')" 10 || fail "session never seated"
wait_for "d['timeCard']=='noSource(enhancedModeOn: true)'" 10 || fail "desktop-only time card: $(state "d['timeCard']")"
register cli
wait_for "d['timeCard']=='waitingForData'" 10 || fail "terminal-session time card: $(state "d['timeCard']")"
echo "   desktop session only: noSource · terminal session: $(state "d['timeCard']")"

echo "2. PermissionRequest through the real bridge"
sed "s/11111111-2222-4333-8444-555555555555/$SID/" "$FIXTURES/hooks/PermissionRequest.json" > "$WORK/permission.json"
t0=$(now_ms)
KAISHA_HOME="$HOME_DIR" "$BRIDGE" hook < "$WORK/permission.json" > "$WORK/out" 2>/dev/null
code=$?
if wait_for "$session.get('activity')=='needsPermission' and d['needsYou']==1" 5; then
    echo "   needs-you shown after $(( $(now_ms) - t0 )) ms (budget 1000 ms)"
    [ $(( $(now_ms) - t0 )) -le 1000 ] || fail "slower than 1 s"
else
    fail "needs-you never shown"
fi
[ "$code" -eq 0 ] || fail "bridge exited $code"
[ -s "$WORK/out" ] && fail "bridge wrote to stdout"

echo "3. status line limits, transcript tokens, cost and prompt cache"
sed "s/11111111-2222-4333-8444-555555555555/$SID/" "$FIXTURES/statusline/full.json" | KAISHA_HOME="$HOME_DIR" "$BRIDGE" statusline
wait_for "d['limits']=='5h 63.0 / 7d 21.5'" 5 || fail "plan limits not shown ($(state "d['limits']"))"
wait_for "d['timeCard']=='available'" 5 || fail "time card not filled in ($(state "d['timeCard']"))"
wait_for "int($session.get('tokens','0'))>0" 15 || fail "no tokens from the transcript"
# Its newest request went out ~5.5 min ago (right after the tool result before it), with 1-hour writes.
cache_left="int($session.get('cacheExpiresAt','0')) - time.time()"
wait_for "$session.get('cacheTTL')=='3600' and 3000 < $cache_left < 3600" 5 \
    || fail "prompt cache not shown (TTL $(state "$session.get('cacheTTL')"), $(state "int($cache_left)") s left)"
echo "   limits: $(state "d['limits']") · time card: $(state "d['timeCard']") · session tokens: $(state "$session.get('tokens')") · cost: \$$(state "$session.get('costUSD')")"
echo "   prompt cache: $(state "$session.get('cacheTTL')") s TTL, cold in $(state "int($cache_left) // 60") min"

echo "4. PR status from gh"
# Approve the prompt and finish the turn, so the session is idle and its PR is followed.
sed "s/11111111-2222-4333-8444-555555555555/$SID/" "$FIXTURES/hooks/Stop.json" | KAISHA_HOME="$HOME_DIR" "$BRIDGE" hook
wait_for "$session.get('pr','-').startswith('#42 ci=failing review=changesRequested')" 40 || fail "PR status not shown ($(state "$session.get('pr')"))"
echo "   PR: $(state "$session.get('pr')") · label: $(state "$session.get('label')")"

echo "5. limit checks on: the time card fills in from a check"
# The stand-in records its arguments and prints a captured check's stream (no real request).
cat > "$WORK/bin/claude-check" <<STANDIN
#!/bin/sh
printf '%s\n' "\$@" > "$WORK/check-args"
cat "$FIXTURES/limits-check/stream.jsonl"
STANDIN
chmod +x "$WORK/bin/claude-check"
kill "$APP_PID" 2>/dev/null
while kill -0 "$APP_PID" 2>/dev/null; do sleep 0.1; done
rm -f "$HOME_DIR/AppSupport/limits.json" "$STATE"
BEFORE="$(pgrep -f "$APP/Contents/MacOS/Kaisha" | tr '\n' ' ')"
# -limits.checkEnabled YES reaches the app's defaults for this launch only (NSArgumentDomain).
open -n --env KAISHA_HOME="$HOME_DIR" --env KAISHA_CLAUDE_ROOT="$CLAUDE" --env PATH="$WORK/bin:/usr/bin:/bin" \
    --env KAISHA_LIMITS_CHECK_BIN="$WORK/bin/claude-check" "$APP" --args -limits.checkEnabled YES
sleep 1
APP_PID=""
for pid in $(pgrep -f "$APP/Contents/MacOS/Kaisha"); do case " $BEFORE " in *" $pid "*) ;; *) APP_PID=$pid ;; esac; done
wait_for "d['limitsSource']=='check' and d['limits']=='5h 28.0 / 7d 11.0'" 15 \
    || fail "no limits from a check ($(state "d['limits']"), source $(state "d['limitsSource']"), $(state "d['limitsCheck']"))"
wait_for "d['timeCard']=='available'" 5 || fail "time card not filled in from a check ($(state "d['timeCard']"))"
grep -qx -- '--no-session-persistence' "$WORK/check-args" && grep -qx -- '--safe-mode' "$WORK/check-args" \
    && grep -qx '{"disableAllHooks":true}' "$WORK/check-args" \
    || fail "the check didn't run isolated: $(tr '\n' ' ' < "$WORK/check-args" 2>/dev/null)"
[ -s "$HOME_DIR/AppSupport/limits.json" ] || fail "the checked limits weren't saved"
echo "   limits: $(state "d['limits']") from a $(state "d['limitsSource']") · time card: $(state "d['timeCard']")"

if [ "$failures" -ne 0 ]; then echo "e2e: $failures failure(s)"; exit 1; fi
echo "e2e: OK"
