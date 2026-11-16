# ADR-0002: Tiered data sources; command-hook bridge over a Unix socket

- **Status:** Accepted (pending Spike S2 confirmation of hook details)
- **Date:** 2026-11-16

## Context
Kaisha must show each session's live state without breaking or influencing Claude Code. Signals available (verified 2026-11-16 on Claude Code 2.1.325):
- `~/.claude/sessions/<pid>.json`: a live registry with `status` (busy/idle), `name`, `cwd`, `entrypoint`, `tmux`. Undocumented.
- `claude agents --json`: documented; `status` (busy/waiting/idle), `waitingFor`, `state`. Costs ~0.1 s CPU per call.
- Transcripts (`projects/**/<sessionId>.jsonl`): token usage, `gitBranch`, `tool_use` records. Internal format.
- Hooks: 30+ events; handler types `command`, `http`, `mcp_tool`, `prompt`, `agent`.
- Status line stdin: `rate_limits` (5-hour / 7-day), `cost`, `context_window`, `pr`.

Plan-limit data and per-tool precision require changing the user's `~/.claude/settings.json`, which buyers may distrust.

## Decision
1. **Tier 0 (zero-config, default):** FSEvents on the registry for instant busy/idle; `claude agents --json` on registry change plus every 10 s for waiting/blocked detail; transcript tailing for usage and best-effort tool activity; `gh` for PR status.
2. **Tier 1 (opt-in Enhanced Mode):** global `command` hooks run `~/.kaisha/bin/kaisha-bridge hook`, and the status line runs `~/.kaisha/bin/kaisha-statusline.sh`, which wraps the user's original command. Both forward to the app over a Unix domain socket (`~/.kaisha/run/ingest.sock`).
3. **Async command hooks + UDS instead of `http` hooks to localhost** (amended 2026-11-16: every Kaisha hook sets `"async": true`. Per the hooks docs this runs it in the background, and Claude Code ignores its output, so Kaisha cannot block or influence a session even if the bridge misbehaved):
   - No TCP port: no browser CSRF or DNS-rebinding surface, no port conflicts, and no token to manage.
   - Same-user authentication via directory permissions (`0700`) plus `getpeereid`.
   - The bridge is a fixed, signed binary that **never writes stdout and always exits 0**, so Kaisha can never emit a permission decision even if the app misbehaves.
   - Works offline: if the app isn't running, the bridge drops the event in under 1 ms after a failed connect.
4. Integration files live in `~/.kaisha/` (short paths without spaces; they survive app deletion so the status line keeps working).

## Consequences
- One process spawn per hook (~5–15 ms for a minimal Swift binary; budget p95 ≤ 25 ms, verified in Spike S2). If too slow, fall back to `http` hooks with a per-install token and an Origin-header rejection.
- The registry format may change without notice → tolerant decoding, `claude agents --json` as the documented fallback, and fixture contract tests per Claude Code release.
- Existing sessions pick up hooks only after a restart (Claude Code snapshots hooks at startup); the UI says so.
