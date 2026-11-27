# ADR-0005: Close background sessions with `claude stop`, on explicit confirmation only

- **Status:** Accepted
- **Date:** 2026-11-26

## Context
Kaisha v1 was a read-only observer: PRD §3 listed "stopping agents" as a non-goal. In practice, background sessions (`claude --bg`) get stuck. Ian had a background agent `blocked` for 15 days, showing a "?" bubble at desk 0 and counting toward the "needs you" badge. It has no terminal or app window to close; the only way to end it was typing `claude stop <id>` in a terminal.

Claude Code documents `claude stop|kill <id>`: it stops a background session and keeps its conversation (`claude attach <id>` or `claude --resume` reopens it). `claude agents --json` lists each background session's short `id`. Interactive sessions (Terminal, Desktop app, IDE) have no documented stop command. Ending them would mean signalling a process directly, and that could hit the wrong process or lose in-flight work.

## Decision
Kaisha may **stop a background session**, and nothing else, through the documented CLI:

1. **User-initiated only.** "Close Session…" appears in the office right-click menu, in the menu bar row's context menu, and as a VoiceOver action. It's offered only when `claude agents` currently lists the session as `background` with a valid short id, and the session isn't finished (`done`, `failed` or `stopped`, which `claude stop` can't act on) or leaving. Kaisha never closes anything on its own, on a timer, from the `kaisha://` URL scheme, or in the simulator.
2. **Confirmed.** An alert names the session and the exact command (`claude stop <id>`) and says how to reopen it. Cancel is the default button and has the initial focus.
3. **Documented CLI, argv only.** `ProcessRunner` runs `claude` with the arguments `["stop", <id>]`, without a shell, against the session's own Claude root (`CLAUDE_CONFIG_DIR` set the same way the `claude agents` poller sets it). The id must match `^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$`, so it can't be read as an option. The pipeline rebuilds the command from its own state, not the UI's copy, and refuses to run it if:
   - it differs from what the user confirmed;
   - another session reports the same id;
   - a stop for that session is already in flight.

   A short id is dropped as soon as `claude agents` stops listing the session. A hung stop times out after 15 s, gets SIGTERM, then SIGKILL 2 s later.
4. **Interactive sessions are never signalled.** Kaisha sends no `kill(2)`, no Apple Events that close windows, and no keystrokes. Users close those where they run, and **Focus** takes them there.
5. **Privacy.** The CLI's first error line appears in the failure alert. It is cleaned of control characters, capped at 160 characters, and never logged or stored. Logs record only "stop ok" / "stop failed" plus the 8-character session prefix in Diagnostics.

## Consequences
- The PRD's v1 non-goal now reads "no approving prompts, sending messages or stopping interactive sessions", and FR-31 describes Close Session.
- Kaisha's attack surface grows by one argv-only command. Its input is a validated id from the documented `claude agents --json`, and it runs only after the user confirms.
- A stopped session leaves the office within seconds: the pipeline triggers an early `claude agents` poll after the stop.
- If Claude Code documents a stop command for interactive sessions, extending Close Session to them needs a new ADR.
