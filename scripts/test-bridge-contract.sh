#!/bin/sh
# Contract test for kaisha-bridge (PRD FR-9, §12.2, §13.1 Flow A "E"):
#   - `hook` and `statusline` never write to stdout and always exit 0,
#   - for every hook/status line fixture and for hostile input (empty, garbage, binary, 9 MB),
#   - with and without Kaisha listening, finishing within the 150 ms budget (+ process start),
#   - and what reaches the socket never contains fixture secrets (prompts, contents, messages).
# Usage: scripts/test-bridge-contract.sh path/to/kaisha-bridge
set -u
bridge="${1:?usage: $0 path/to/kaisha-bridge}"
root="$(cd "$(dirname "$0")/.." && pwd)"
fixtures="$root/Packages/KaishaCore/Tests/KaishaCoreTests/Fixtures"
work="$(mktemp -d "${TMPDIR:-/tmp}/kbc.XXXXXX")" || exit 1
home="$work/h"
mkdir -p "$home"
listener=""
trap '[ -n "$listener" ] && { kill "$listener"; wait "$listener"; } 2>/dev/null; rm -r "$work"' EXIT
export KAISHA_HOME="$home"

# Hostile inputs.
: > "$work/empty"
printf 'not json at all {' > "$work/garbage"
printf '[1,2,3]' > "$work/array"
head -c 300000 /dev/urandom > "$work/binary"
head -c 9437184 /dev/zero | tr '\0' 'x' > "$work/huge"

now_ms() { perl -MTime::HiRes=time -e 'printf "%d\n", time * 1000'; }
failures=0
max_ms=0
run_case() { # $1 = subcommand, $2 = input file
    start=$(now_ms)
    "$bridge" "$1" < "$2" > "$work/out" 2> /dev/null
    code=$?
    elapsed=$(( $(now_ms) - start ))
    [ "$elapsed" -gt "$max_ms" ] && max_ms=$elapsed
    if [ "$code" -ne 0 ]; then echo "FAIL: $1 < $(basename "$2") exited $code"; failures=$((failures + 1)); fi
    if [ -s "$work/out" ]; then echo "FAIL: $1 < $(basename "$2") wrote to stdout"; failures=$((failures + 1)); fi
    if [ "$elapsed" -gt 400 ]; then echo "FAIL: $1 < $(basename "$2") took ${elapsed} ms"; failures=$((failures + 1)); fi
}

run_all() {
    for input in "$fixtures"/hooks/*.json "$fixtures"/statusline/*.json "$work"/empty "$work"/garbage \
        "$work"/array "$work"/binary "$work"/huge; do
        run_case hook "$input"
        run_case statusline "$input"
    done
}

echo "== without Kaisha listening"
run_all

echo "== with a listener"
mkdir -p "$home/run" && chmod 700 "$home/run"
python3 -I - "$home/run/ingest.sock" "$work/received" <<'PY' &
import os, socket, struct, sys
path, out = sys.argv[1], sys.argv[2]
s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
s.bind(path); s.listen(64)
with open(out, "ab") as f:
    while True:
        c, _ = s.accept()
        data = b""
        while True:
            chunk = c.recv(65536)
            if not chunk: break
            data += chunk
        c.close()
        if len(data) >= 4:
            (n,) = struct.unpack(">I", data[:4])
            f.write(data[4:4 + n] + b"\n"); f.flush()
PY
listener=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do [ -S "$home/run/ingest.sock" ] && break; sleep 0.2; done
run_all
sleep 0.5
frames=$(wc -l < "$work/received" | tr -d ' ')
echo "frames received: $frames"
hook_count=$(ls "$fixtures"/hooks/*.json | wc -l | tr -d ' ')
if [ "$frames" -lt "$hook_count" ]; then echo "FAIL: expected at least $hook_count frames"; failures=$((failures + 1)); fi
if grep -q "SECRET" "$work/received"; then echo "FAIL: a secret crossed the socket"; failures=$((failures + 1)); fi

echo "slowest run: ${max_ms} ms (includes process start)"
if [ "$failures" -ne 0 ]; then echo "bridge contract: $failures failure(s)"; exit 1; fi
echo "bridge contract: OK"
