#!/usr/bin/env bash
# Capture REDACTED fixtures from the real Claude Code root for KaishaCore tests.
# Read-only toward ~/.claude. Never reads sessions/*.key. Keeps structure only:
# names, paths, branches, commands, prompts and message text are replaced or dropped.
#
# Usage: scripts/capture-fixtures.sh [claude-root]   (default: ~/.claude)
set -euo pipefail
cd "$(dirname "$0")/.."

ROOT="${1:-$HOME/.claude}"
OUT="Packages/KaishaCore/Tests/KaishaCoreTests/Fixtures"
mkdir -p "$OUT/registry" "$OUT/agents" "$OUT/transcripts"

AGENTS_JSON="$(mktemp)"
trap 'rm -f "$AGENTS_JSON"' EXIT
if command -v claude >/dev/null 2>&1; then
    claude agents --json > "$AGENTS_JSON" 2>/dev/null || echo "[]" > "$AGENTS_JSON"
else
    echo "[]" > "$AGENTS_JSON"
fi

python3 -I - "$ROOT" "$OUT" "$AGENTS_JSON" <<'PY'
import json, os, sys, glob, pathlib

root, out, agents_path = sys.argv[1], sys.argv[2], sys.argv[3]
ids, cwds, names, misc = {}, {}, {}, {}

def fake_id(real):
    if real not in ids:
        ids[real] = "00000000-0000-4000-8000-%012d" % (len(ids) + 1)
    return ids[real]

def fake_cwd(real):
    if real not in cwds:
        cwds[real] = "/Users/fixture/Projects/project-%d" % (len(cwds) + 1)
    return cwds[real]

def fake_name(real):
    if real not in names:
        names[real] = "Session %d" % (len(names) + 1)
    return names[real]

def fake(kind, real):
    key = (kind, real)
    if key not in misc:
        misc[key] = "%s_%d" % (kind, len(misc) + 1)
    return misc[key]

def redact_registry(d):
    r = {}
    for k, v in d.items():
        if k in ("sessionId",):            r[k] = fake_id(v)
        elif k in ("hostSessionId", "bridgeSessionId"): r[k] = fake_id(v)
        elif k == "cwd":                   r[k] = fake_cwd(v)
        elif k == "name":                  r[k] = fake_name(v)
        elif k == "messagingSocketPath":   r[k] = "/tmp/fixture.sock"
        elif k == "tmux":                  r[k] = "/private/tmp/tmux-501/default,1111,0"
        elif k in ("pid", "startedAt", "procStart", "version", "peerProtocol", "peerFeatures", "kind",
                   "entrypoint", "pidDomain", "nameSince", "nameSource", "updatedAt", "status",
                   "statusUpdatedAt", "asksForConvertedSkills"):
            r[k] = v
        # anything else (unknown/new fields) is dropped
    return r

# Registry (*.json only — never *.key)
n = 0
for f in sorted(glob.glob(os.path.join(root, "sessions", "*.json"))):
    try:
        d = json.load(open(f))
    except Exception:
        continue
    n += 1
    json.dump(redact_registry(d), open(os.path.join(out, "registry", "live-%02d.json" % n), "w"), indent=2, sort_keys=True)

# claude agents --json
try:
    agents = json.load(open(agents_path))
except Exception:
    agents = []
red = []
for a in agents if isinstance(agents, list) else []:
    b = {}
    for k, v in a.items():
        if k in ("sessionId", "id"):  b[k] = fake_id(v) if isinstance(v, str) else v
        elif k == "cwd":              b[k] = fake_cwd(v) if isinstance(v, str) else v
        elif k == "name":             b[k] = fake_name(v) if isinstance(v, str) else v
        elif k in ("kind", "state", "status", "waitingFor", "startedAt", "pid"): b[k] = v
    red.append(b)
json.dump(red, open(os.path.join(out, "agents", "agents-live.json"), "w"), indent=2, sort_keys=True)

# Transcripts: structure + usage only, last 80 lines of the 3 most recent files.
def redact_content(items):
    res = []
    for it in items if isinstance(items, list) else []:
        if not isinstance(it, dict): continue
        t = it.get("type")
        if t == "tool_use":
            name = it.get("name", "")
            if isinstance(name, str) and name.startswith("mcp__"): name = "mcp__server__tool"
            res.append({"type": t, "name": name, "id": fake("toolu", it.get("id"))})
        elif t == "tool_result":
            res.append({"type": t, "tool_use_id": fake("toolu", it.get("tool_use_id"))})
        elif t in ("text", "thinking"):
            res.append({"type": t})
    return res

files = sorted(glob.glob(os.path.join(root, "projects", "*", "*.jsonl")), key=os.path.getmtime, reverse=True)[:3]
for i, f in enumerate(files, 1):
    lines = open(f, errors="replace").read().splitlines()[-80:]
    outl = []
    for line in lines:
        try: rec = json.loads(line)
        except Exception: continue
        r = {"type": rec.get("type"), "timestamp": rec.get("timestamp")}
        if rec.get("sessionId"): r["sessionId"] = fake_id(rec["sessionId"])
        if "isSidechain" in rec: r["isSidechain"] = rec["isSidechain"]
        if rec.get("gitBranch"): r["gitBranch"] = "feature/fixture"
        if rec.get("requestId"): r["requestId"] = fake("req", rec["requestId"])
        msg = rec.get("message")
        if isinstance(msg, dict) and rec.get("type") in ("assistant", "user"):
            m = {"role": msg.get("role")}
            if msg.get("model"): m["model"] = msg["model"]
            if msg.get("id"): m["id"] = fake("msg", msg["id"])
            if isinstance(msg.get("usage"), dict):
                u = msg["usage"]
                m["usage"] = {k: v for k, v in u.items()
                              if k in ("input_tokens", "output_tokens", "cache_creation_input_tokens",
                                       "cache_read_input_tokens", "speed")}
                if isinstance(u.get("cache_creation"), dict):
                    m["usage"]["cache_creation"] = {k: v for k, v in u["cache_creation"].items()
                                                    if k in ("ephemeral_5m_input_tokens", "ephemeral_1h_input_tokens")}
            m["content"] = redact_content(msg.get("content"))
            r["message"] = m
        outl.append(json.dumps(r, sort_keys=True))
    open(os.path.join(out, "transcripts", "recent-%d.jsonl" % i), "w").write("\n".join(outl) + "\n")

print("registry files: %d, agents entries: %d, transcripts: %d" % (n, len(red), len(files)))
PY
echo "Fixtures written to $OUT — review the diff before committing."
