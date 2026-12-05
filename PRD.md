# Product Requirements Document — `Kaisha` (会社)

| Field | Value |
|---|---|
| Version | 0.1 (draft) |
| Date | 2026-11-30 (first draft 2026-11-16) |
| Author | Ian Mapa |
| Status | Draft — approved for v0 build |
| Owners | Product / Engineering / Security: Ian Mapa |
| Repo | `github.com/ramenstack/kaisha` (public since 2026-12-04, ADR-0006) |
| License | Free and open source: MIT for code, CC BY 4.0 for art, sounds and docs (ADR-0006) |

> **One-liner:** Kaisha is a native macOS menu bar app and desktop widget that shows every running Claude Code session as a salaryman in an isometric Japanese office, so you can see at a glance who is coding, who needs your stamp (a decision), who is waiting on a PR, and how much of your plan you have used.

---

## 1. Executive Summary

Power users of Claude Code now run 3–8 sessions in parallel across the CLI and the Claude desktop app's Code tab. Sessions silently block on permission prompts and questions, PRs wait on CI, and plan limits run out without warning. Kaisha turns that invisible state into an ambient, glanceable, delightful office: each session is an employee at a desk whose pose and speech bubble encode its live state, and a "time card" panel shows 5-hour and weekly plan usage plus tokens and estimated cost. It is local-only, read-only toward Claude Code, and works with zero configuration, with an opt-in Enhanced Mode for per-tool precision and plan-limit data. Success is Ian noticing a blocked agent in under 10 seconds instead of minutes, every day, followed by a free, open-source v2.

## 2. Problem & Opportunity

**Problem (user terms):** "I have six agents running. I don't know which one is stuck waiting for me, which is still coding, which opened a PR, and whether I'm about to hit my 5-hour limit — until I tab through every window."

**Evidence:**
- On 2026-11-16, Ian's machine had 6 concurrent sessions (5 desktop Code tab + 1 CLI + 1 background) — observed via `claude agents --json`.
- Blocked time is pure waste: an agent waiting on a permission prompt does zero work until a human notices.
- Plan limits are visible only inside a session (`/usage`, status line), not across sessions.

**Why now:**
- Claude Code exposes enough signal to do this well: a live session registry (`~/.claude/sessions/*.json`), a documented live session list (`claude agents --json`), 30+ hook events, and a status line payload that carries `rate_limits` (5-hour / 7-day) and the session's linked PR.
- Multi-session agentic workflows are mainstream; ambient tooling for them is still scarce on macOS. A charming, native, focused tool can be sold.

## 3. Goals & Success Metrics

**Goals**
1. **Never miss a blocked agent** — make "needs you" states impossible to overlook without being noisy.
2. **Ambient awareness** — show what every session is doing (coding, running, reading, thinking, waiting on PR, idle) at a glance.
3. **Usage clarity** — show plan limits (5-hour, weekly) with reset times, plus tokens and estimated cost per session and per day.
4. **Zero-risk integration** — never break or influence Claude Code; work with no config; Enhanced Mode is opt-in and fully reversible.
5. **Open-source craft** — native, fast and delightful enough that other Claude Code users install it and recommend it. Free and open source (v2, ADR-0006).

**Non-goals (v1)**
- Controlling sessions (no approving prompts, sending messages or stopping interactive sessions) — Kaisha is an observer in v1. The one exception is FR-31: closing a *background* session through the documented `claude stop`, after the user confirms (ADR-0005).
- Showing transcript content or acting as a chat viewer.
- Cloud sessions (claude.ai/code web), claude.ai chats, or non-Claude agents.
- Accounts, servers, sync, or telemetry.
- Mac App Store distribution, Windows, or Linux.

**Success metrics**

| KPI | Target | Measurement |
|---|---|---|
| Time-to-notice "needs you" | Median < 10 s from state entry to focusing the session | Local counter: `needsPermission/needsAnswer` start → focus click or state exit (Diagnostics) |
| State accuracy | ≥ 95% (Enhanced) / ≥ 85% (zero-config) | Scripted 50-transition session vs. ground truth (`Packages/KaishaCore/Tests/KaishaCoreTests/AccuracyTests.swift`) |
| Daily use | Panel or menu opened ≥ 5 days/week for 4 consecutive weeks | Local-only usage counter, shown in Diagnostics |
| Resource cost | CPU avg < 1% panel hidden, < 5% panel visible; RSS < 150 MB | Instruments + `scripts/perf/audit.py` |
| Integration safety | 0 incidents of Claude Code breakage from Enhanced Mode in 30 days | Manual log + installer test suite |
| v2 adoption | 100 downloads and 5 outside issues or pull requests in month 1 after the public launch | GitHub Releases download counts, issues and pull requests |

## 4. Users & Personas

**P1 — Ian, the Agent Wrangler (primary, v1)**
- Builder shipping several projects at once with Claude Code (CLI + desktop Code tab), Max plan.
- JTBD: "Tell me which agent needs me right now; let me jump to it in one click; warn me before I hit my limits."
- Frustrations: agents blocked for minutes unnoticed; window-hopping; surprise rate limits; no single picture of "the team".

**P2 — Dana, the Indie Developer (buyer, v2)**
- Pro/Max subscriber running 2–4 sessions; values polish and delight; wary of tools that edit config.
- JTBD: "A cute, trustworthy ambient view of my agents that I can install in a minute and remove cleanly."
- Frustrations: tools needing API keys or accounts, heavy Electron apps, anything that breaks Claude Code.

**P3 — Ken, the Team Lead (future, v2+)**
- Leads a small team of developers each running agents.
- JTBD: "See my team's office: who is blocked, who is burning usage."
- Out of scope for v1; the data model carries `machineId` / `rootId` so this is additive later.

## 5. User Journeys

**J1 — First launch (zero-config)**
1. Ian opens Kaisha.app → the menu bar shows a tiny office icon.
2. Within 3 s, the floating office panel shows one salaryman per live session at a desk, with a name plate (session name) and a pose for its state.
3. A three-page welcome opens once: what Kaisha reads, the optional Enhanced Mode (per-tool animations and plan limits), and the permissions macOS may ask for. Welcome Tour… in the menu shows it again.
- *Unhappy:* no sessions → office lights dimmed, "No one's at work yet." `~/.claude` missing → setup hint with the docs link. `claude` CLI not found → registry-only mode, flagged in Diagnostics.

**J2 — An agent needs a decision (primary journey)**
1. A session hits a permission prompt → its salaryman stands, walks to the bucho's desk (yours), and holds up a document awaiting your hanko; red "!" bubble; menu bar badge shows `1`.
2. Ian clicks the salaryman → Kaisha focuses that session's terminal tab or the Claude desktop app.
3. Ian approves in Claude Code → the hanko thump plays (if sounds are on), and the salaryman walks back to his desk along the aisles and gets back to work. He bows only when the turn ends.
- *Unhappy:* focusing fails (unsupported terminal) → toast "Couldn't focus — session id copied". The state goes stale (missed event) → reconciled within 10 s by the `claude agents` poll.

**J3 — Enable Enhanced Mode**
1. Settings → Enhanced Mode → Kaisha shows an exact diff of the `~/.claude/settings.json` changes (hook entries + status line wrapper).
2. Ian clicks **Enable** → backup written → atomic merge → validation → "Done. New sessions pick this up; restart running sessions to include them."
3. Ian's existing status line looks identical; plan-limit bars appear after the next assistant message.
- *Unhappy:* settings.json is invalid JSON or managed by policy → abort with an explanation, no write. The write fails → automatic restore from backup.

**J4 — Waiting on a PR**
1. A session opens a PR and finishes its turn → its salaryman files a ringi-sho (稟議書) in the circulation tray and sits checking his watch; amber ⏳ CI badge.
2. CI fails → red ✗ badge, optional notification "CI failed on #42 (kaisha)". Changes requested → the PR bubble turns red.
3. PR merged → the salaryman bows; the PR badge clears.

**J5 — Check usage**
1. Ian glances at the time card: "5-hour: 72% · resets 14:20 · in 1h 20m", "Weekly: 41% · resets Thu 09:00 · in 2d 3h 15m".
2. The expense slip shows "Today ≈ $38.20 (API-equivalent) · 4.1M tokens · 6 sessions"; hover a desk for per-session numbers.
3. At 80% / 95% of either limit, an optional notification fires.
- *Unhappy:* no recent status line data (no active session) → "as of 2h ago" in grey. Enhanced Mode off → limits hidden, with an "Enable Enhanced Mode to see plan limits" link.

**J6 — Remove Enhanced Mode / uninstall**
1. Settings → Enhanced Mode → **Disable** → Kaisha removes exactly its entries and restores the original `statusLine`.
2. If the app was deleted first, `~/.kaisha/bin/kaisha-statusline.sh` still runs the original status line, and `~/.kaisha/bin/kaisha-bridge uninstall` cleans up (documented in the README).

## 6. Functional Requirements

### 6.1 Must-have (v1) — each item is testable

**Session discovery & state (zero-config tier)**
- **FR-1** Discover live sessions from `<claudeRoot>/sessions/*.json` (default root `~/.claude`, plus any configured `CLAUDE_CONFIG_DIR` roots) within 1 s of file creation using FSEvents. Verify liveness with `kill(pid, 0)` plus a `procStart` match. Remove a session within 5 s of its process exiting.
- **FR-2** Reconcile with `claude agents --json` on registry change (debounced 300 ms) and every 10 s: every 2 s while any session needs you, so approvals clear quickly, and every 30 s when Enhanced Mode's hooks are healthy. Map `status` / `waitingFor` / `state` per §9.4. Decode tolerantly (unknown fields and values ignored, missing CLI → registry-only).
- **FR-3** Tail each live session's transcript (`<root>/projects/<encoded-cwd>/<sessionId>.jsonl`, or `transcript_path` from hooks) incrementally from a stored byte offset. Extract only `gitBranch`, `model`, `message.usage` (deduped by `message.id` + `requestId`), and the last in-flight `tool_use` name. Never persist message content.
- **FR-4** The StateEngine computes one `Activity` per session using the precedence rules in §9.4. Transient states expire automatically (`done` after 4 s, `arriving` after its walk-in animation).
- **FR-5** Desks: each session keeps a stable desk (keyed by `sessionId`, persisted). A new session takes a free desk in its zone (FR-33): an active newcomer takes the free window-zone desk nearest a window. 12 desks render as two islands (島) of three back-to-back pairs: the window island under the windows (desks 0–5) and the wall island along the left wall (desks 6–11), see §9.5. Overflow shows "+N in the break room" and is listed in the menu. An ended session plays its exit animation, then frees the desk.

**Enhanced Mode (opt-in tier)**
- **FR-6** Settings → Enhanced Mode shows a human-readable diff of the exact `~/.claude/settings.json` change and requires an explicit **Enable** click.
- **FR-7** Installer behavior:
  - Backs up to `~/Library/Application Support/Kaisha/backups/settings.<ISO8601>.json`.
  - Merges only Kaisha-owned entries (identified by the command path `~/.kaisha/bin/`), preserving every other key and hook.
  - Replaces `statusLine.command` with `~/.kaisha/bin/kaisha-statusline.sh` and stores the original command in Kaisha config.
  - Writes atomically (temp file + `rename`), then re-parses to validate.
  - Refuses if the file is invalid JSON, a symlink outside `$HOME`, or overridden by managed policy.
- **FR-8** Uninstall removes exactly the Kaisha entries and restores the original `statusLine` (semantically equal to the pre-install file). It is idempotent. It is also available as the `kaisha-bridge uninstall` CLI.
- **FR-9** Hooks for `SessionStart`, `SessionEnd`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `PostToolUseFailure`, `PermissionRequest`, `Notification`, `Stop`, `StopFailure`, `SubagentStart`, `SubagentStop`, `PreCompact` and `PostCompact` run `kaisha-bridge hook`. The bridge:
  - reads at most 8 MB of stdin and reduces it to allow-listed fields (tool inputs to path/command/url/pattern; prompts, contents, responses and messages dropped; strings ≤ 2 KB), so every frame fits in 256 KB and a large `Write`'s permission request is never lost;
  - forwards it over the Unix domain socket `~/.kaisha/run/ingest.sock` within a 150 ms total budget (connects that hit a full backlog are retried within the budget);
  - **never writes to stdout** and **always exits 0**;
  - drops the event silently if the app is not running.
- **FR-10** `kaisha-statusline.sh` reads stdin once, passes a copy to `kaisha-bridge statusline` (background, ignoring failure), and then runs the user's original status line command with identical stdin, passing its stdout and exit code through unchanged. Added latency p95 ≤ 30 ms. If the bridge is missing, the original status line still renders.
- **FR-11** Per-tool activity from hooks per §9.4. The displayed tool target is redacted by default: file basename for edits/reads, program name only for Bash (`npm`, not `npm test --token=…`), host only for web fetches.

**Waiting on PR**
- **FR-12** For a session that is idle with a `gitBranch`, resolve its open PR from the status line `pr` field (Enhanced) or via `gh pr list --head <branch> --state open --json number,url,title,isDraft` run in `cwd` (zero-config). While the session is idle, poll `gh pr view <n> --json state,reviewDecision,statusCheckRollup,mergeable` every 60 s, with a global cap of 1 `gh` call per 10 s. Show `waitingOnPR` with CI (`pending` / `passing` / `failing`) and review (`required` / `approved` / `changesRequested`). A merge triggers a bow and clears the PR.
- **FR-13** If `gh` is missing or unauthenticated, PR features are disabled, with a one-line hint in Diagnostics. Kaisha never reads GitHub tokens itself.

**Usage**
- **FR-14** Plan limits: show 5-hour and 7-day usage from the freshest reading, from either of two sources. Each window shows when it resets (the time today, the weekday later this week, the date a week or more away) and the time left in days, hours and minutes (added 2026-12-02). Data older than 15 min shows "as of <time>".
  - **The status line** (Enhanced Mode): `rate_limits` from a terminal session's status line. Only terminal sessions run it; the desktop app doesn't (checked 2026-11-28 and 2026-12-02).
  - **Limit checks** (ADR-0007, off by default): a small headless `claude -p` request on Haiku whose `rate_limit_event` carries both windows. At most every 15 min while a session works, and when the menu opens if the reading is older than 5 min; never while a fresher reading exists. The card says "Checked <time>" under bars from a check.
  - **Refresh** (added 2026-12-03): the card's ↻ button re-reads the session registry, `claude agents` (unless it ran within its 10 s interval) and the usage totals, and works the countdowns out from that moment. With checks on, it runs one only if 15 min have passed since the last attempt and the freshest reading (and any back-off after failures), whether or not a session works; otherwise the card says "Next limit check after <time>". It never sends one with checks off.
  - With neither, the card offers **Turn On Limit Checks** (and **Enable Enhanced Mode…** when it's off). A terminal session counts as a source only if it was active in the last hour.
- **FR-15** Tokens and estimated cost: today, last 7 days, per session, and per model. Computed from transcripts under each root (including sessions that ended today) using a bundled, user-updatable `PriceTable.json`. Per-session cost prefers status line `cost.total_cost_usd` when present. Always labeled "API-equivalent estimate".
- **FR-16** Optional threshold notifications at 80% and 95% of each limit, at most once per limit window. Each says when the window resets and how long until then.

**Office panel**
- **FR-17** A floating `NSPanel`:
  - non-activating, always-on-top (toggleable), shown on all Spaces and beside full-screen apps;
  - draggable, with 3 scales (1×, 2×, 3× of the 480×320 art canvas);
  - remembers its position per display, with an adjustable opacity and a click-through toggle;
  - renders at ≤ 30 fps, and pauses rendering when occluded or hidden.
- **FR-18** An isometric office scene: the bucho's desk (you) at the front, 12 employee desks, and props per `docs/art/prompt-guide.md`. Each session is a salaryman with a name plate (session name, truncated to 14 chars), a tie color hashed from its project, and hair and suit colors hashed from the session (palette swap, `App/Resources/Sprites/palette-swap.json`). The windows show a city skyline that follows the local clock (day, dusk, night). Activities are animated per §9.5, with speech bubbles and badges as overlays. No sprite covers another: a name plate or bubble never covers another character, plate, bubble or sign, text never hides behind a prop, and no two characters share a spot or bump into each other, even while walking (worst case: every desk full, 14-character plates, the widest bubble; checked by `OfficeOverlapTests`, `OfficeLayoutOverlapTests` and, frame by frame with motion on, `OfficeWalkTests`). Depth that's meant to be there, like a character behind their own desk, is fine.
- **FR-19** Accessibility:
  - Reduce Motion → static poses plus icon bubbles. No walks: characters move to their spot at once.
  - VoiceOver → each desk is an element labeled "<name>, <activity>, <elapsed>".
  - Keyboard → arrow keys move between desks, Return focuses the session, Space shows its card.
- **FR-20** Placeholder art ships first: programmatic isometric blocks and figures. The `AnimationCatalog` maps each `Activity` to atlas frames, with a fallback to placeholders, so final art drops in with no code changes.

**Menu bar**
- **FR-21** `MenuBarExtra` with a template icon and a badge showing the number of sessions in `needsPermission` or `needsAnswer`. The dropdown contains:
  - the session list (state glyph, name, project, time in state), needs-you sessions first;
  - "+N in the break room" when there are more sessions than desks;
  - the collapsible waiting-room section (FR-32);
  - the time card (plan limits) and the expense slip (tokens and estimated cost);
  - the Simulator row (FR-30), in Debug builds or with ⌥ held;
  - Export Today's Report…, Welcome Tour… and Waiting Room…;
  - Open Office, Diagnostics…, Settings… and Quit.

**Interaction**
- **FR-22** The hover card (or Space key) shows:
  - session name, project (`~`-abbreviated cwd), branch and entrypoint (`cli` / `claude-desktop`);
  - activity and redacted target, plus time in state;
  - model, context %, tokens and estimated cost;
  - how long the prompt cache stays warm (FR-34);
  - PR number and CI/review status.
- **FR-23** Click to focus:
  - **`cli` in tmux** (registry `tmux` field) → `tmux switch-client` / `select-window`.
  - **`cli` in Terminal.app or iTerm2** → select the tab by TTY via Apple Events, passing the TTY as an argument (not by string interpolation).
  - **Other terminals** → activate the owning GUI app found by walking parent PIDs.
  - **`claude-desktop`** → open `claude://code/continue?session=<hostSessionId>` (registry `hostSessionId`, format `local_<uuid>`), which opens that exact Code session (confirmed 2026-11-16, Spike S1). If the id is missing or the link fails, activate Claude.app instead.
  - **On failure** → a toast, with the session id copied to the clipboard.
- **FR-24** The right-click menu offers Focus, Open PR, Reveal Project in Finder, Copy Session ID, Rename Label (local alias), Pin Desk and, for background sessions, Close Session (FR-31).

**Alerts**
- **FR-25** When a session enters `needsPermission` or `needsAnswer`:
  - the bubble and a red desk lamp show immediately, and the menu bar badge updates;
  - an optional macOS notification fires after a 3 s debounce, with a **Focus** action;
  - an optional sound plays.
  
  Notifications respect macOS Focus modes. They are off by default, to avoid duplicating Claude Code's own notifications.
  While any notification is on, Settings → Alerts says when macOS won't show them (no permission, notifications turned off, an unsigned build, or macOS's last error), offers the fix, and can send a test notification. Kaisha asks for permission at launch too, since a new build or install location needs its own (2026-12-02).
- **FR-26** CI failing or changes requested on a session's PR → red/amber badge, plus an optional notification.

**Widget**
- **FR-27** A WidgetKit extension with small, medium and large sizes reads `snapshot.json` from the App Group container:
  - **Small:** needs-you count plus 3 mini desks.
  - **Medium:** 6 desks plus 2 usage bars.
  - **Large:** the office plus the time card.
  
  Tapping opens `kaisha://focus?session=<id>` or the panel. The app reloads timelines on needs-you changes (throttled to ≥ 60 s apart) and otherwise every 15 min. The widget shows "as of HH:mm".

**Settings, diagnostics, tooling**
- **FR-28** Settings:
  - launch at login (`SMAppService`);
  - Claude roots, shown read-only (`~/.claude` plus `CLAUDE_CONFIG_DIR` when set);
  - Enhanced Mode;
  - notifications and sound;
  - panel behavior;
  - nap threshold (default 15 min);
  - tool-target privacy (`off` / `redacted` / `full`).
- **FR-29** A Diagnostics window shows:
  - the health of each source (registry, agents CLI, transcripts, hooks, status line, `gh`), with last success and last error;
  - the last 200 events (metadata only);
  - a **Copy diagnostics** button (redacted).
- **FR-30** An office simulator (Debug builds, plus ⌥-click in release) replays scripted timelines from `Simulator/*.json` to preview every state and animation without real sessions.
- **FR-32** **Waiting room (待合室)** (added 2026-11-27).
  - **Moving in:** a session quiet for a threshold (default 12 h; Settings 1–72 h, or off) leaves its desk for the waiting room, freeing the desk. Quiet means idle, napping, or idle with an open PR. It's measured from the registry's `statusUpdatedAt` when the registry says idle (so it survives a relaunch), else from when Kaisha first saw it idle. Sessions that need you, are working, errored or are rate limited never wait.
  - **Removal:** after a second threshold in the waiting room (default 48 h; 1–168 h, or never), a session is removed and isn't shown anywhere until it's active again.
  - **Where it shows:**
    - The Waiting Room window: the 2F lounge where they doze, its two thresholds, and a list with "leaves in" times whose rows still focus. It opens from the menu, the waiting-room section and the office panel's toolbar.
    - The office: a walk to the elevator and a "待合室 · N waiting" sign.
    - The menu: a collapsible section.
  - **Coming back:** any activity brings a session back, to its old desk when it's free.
  - **Widget and totals:** the widget shows only sessions at work; usage and the report still count waiting sessions.
- **FR-33** **Desks by activity** (added 2026-11-27). The six desks nearest the windows are the window zone. Active sessions (working, needs you, just finished, or quiet under 5 minutes) sit there; sessions quiet 5 minutes or more move to the other six, farthest first. A session keeps its desk while it's in its zone, moves when its zone has a free desk, and stays put when it's full. Pinned desks win over zones.
- **FR-34** **Prompt-cache countdown** (added 2026-11-29). The session card shows how long the session's prompt cache stays warm: "Prompt cache: 52 min left", seconds in the last minute, then "cold". The last 5 minutes (the last minute of a 5-minute cache) show in the warning color, and a tooltip says why it matters: after it goes cold, the next reply pays to cache the whole conversation again, at more than the input price, instead of reading it at a fraction of it.
  - **Source:** the session's own transcript, so desktop-app sessions get it too (no status line needed). Only usage numbers and timestamps are read.
  - **When:** the newest main-chain response that read or wrote the cache refreshed it when its request went out, right after the user line before it (a prompt or tool result). Lines of the same response don't move it; subagent turns don't refresh it.
  - **How long:** the TTL of the newest cache write: 1 hour when all its writes are 1-hour ones, otherwise 5 minutes (also when the transcript has no TTL breakdown or no write was seen yet).
- **FR-31** **Close Session** (added 2026-11-26, ADR-0005). A background session (`claude --bg`, `kind: background` in `claude agents --json`) can be closed from the office right-click menu, the menu bar row's context menu, or a VoiceOver action. Kaisha confirms with an alert that names the exact command, then runs `claude stop <id>` (argv only, validated short id, the session's own Claude root). The conversation is kept, and the session leaves the office within 5 s. Interactive sessions are never signalled. Clicking a background session copies `claude attach <id>`, because there's no window to focus. Its card shows "Background" as the host.

### 6.2 Nice-to-have (post-v1)
1. Subagent sprites: kōhai (juniors) appear on `SubagentStart` and run errands for their senpai.
2. Custom characters and skins per project; community sprite packs (free, CC BY 4.0).
3. Approve/deny permission prompts from Kaisha (v2, after a dedicated security review; uses Claude Code's `PermissionRequest` hook decision output).
4. Cloud sessions (claude.ai/code), if an official API appears.
5. Multi-Mac "team office" via opt-in CloudKit sync.
6. Japanese localization (String Catalog from day one).
7. Global hotkey to toggle the panel.
8. Day/dusk/night skyline following the local clock; seasonal decorations (sakura, tanabata, year-end). *(Skyline shipped in Phase 1.1; seasonal decorations remain.)*
9. Daily "office report" (sessions, hours, tokens, cost) exported as CSV/Markdown, optionally to a notes inbox. *(CSV + Markdown export shipped in Phase 1.1; the notes-inbox option remains.)*
10. Sound pack (hanko thump, typing, chime). *(Hanko thump and chime shipped in Phase 1.1, off by default; typing remains.)*
11. ~~Licensing and a 14-day trial (Lemon Squeezy).~~ **Dropped 2026-11-28:** Kaisha is free and open source (ADR-0006). Donations may come later, as a link only.
12. Homebrew cask.
13. Adapters for other coding agents (e.g., Codex CLI, Gemini CLI) behind a `SessionSource` protocol.
14. IDE-extension sessions (likely free if they register in `~/.claude/sessions`; verified in Spike S4).

### 6.3 External integrations

| System | Direction | Mechanism | Payload / fields used |
|---|---|---|---|
| Claude Code session registry | Read | FSEvents on `<root>/sessions/*.json` | `pid, sessionId, cwd, name, status (busy\|idle), kind, entrypoint (cli\|claude-desktop), tmux, startedAt, updatedAt, statusUpdatedAt, version` — **undocumented**, decoded tolerantly |
| `claude agents --json` | Read | `Process` spawn (~0.1 s CPU per call) | `id, sessionId, pid, name, cwd, kind, state (working\|blocked\|done\|failed\|stopped), status (busy\|waiting\|idle), waitingFor` — documented |
| Transcripts | Read | Incremental file tail | `type, timestamp, gitBranch, isSidechain, message.model, message.id, requestId, message.usage{input_tokens, output_tokens, cache_creation_input_tokens, cache_read_input_tokens}, message.content[].type=="tool_use".name` |
| Claude Code hooks | Inbound | `command` hook → `kaisha-bridge hook` → Unix domain socket | `session_id, transcript_path, cwd, hook_event_name, tool_name, tool_use_id, notification_type, agent_id, agent_type, source, reason, error` (`tool_input` used only for redacted targets, never stored) |
| Claude desktop app | Outbound | URL scheme `claude://code/continue?session=local_<id>` (**undocumented** route observed in Claude.app; also `claude://code/needs-input`) | Opens a specific Code session for click-to-focus |
| Claude Code status line | Inbound | `statusLine` wrapper → `kaisha-bridge statusline` | `session_id, rate_limits.five_hour/seven_day{used_percentage, resets_at}, cost.total_cost_usd, context_window.used_percentage, model.display_name, pr{number,url,review_state}, workspace.repo` |
| `~/.claude/settings.json` | Write (Enhanced Mode only) | JSON merge, atomic write | `hooks.*`, `statusLine` |
| GitHub | Read | `gh` CLI with the user's auth | PR `number, url, state, isDraft, reviewDecision, statusCheckRollup, mergeable` |
| macOS | Both | UserNotifications, WidgetKit, SMAppService, Apple Events (Terminal, iTerm2), `tmux` | — |
| Sparkle appcast (v1.1) | Read | HTTPS + EdDSA signature | appcast XML |

## 7. Non-Functional Requirements

- **Performance**

  | Metric | p50 | p95 | p99 |
  |---|---|---|---|
  | Hook event → sprite change | 60 ms | 250 ms | 500 ms |
  | Registry change → sprite change | 0.4 s | 1.5 s | 3 s |
  | `kaisha-bridge hook` wall time | 8 ms | 25 ms | 60 ms |
  | Status line added latency | 10 ms | 30 ms | 80 ms |

  - Cold launch to first frame < 1 s.
  - CPU: < 1% average with the panel hidden, < 5% with it visible at 30 fps.
  - RSS < 150 MB. Ingest: 50 events/s sustained with no `needs-you` events dropped.
  - Measured by `scripts/perf/audit.py` (isolated; 16 sessions × 50 events/s × 10 min through the real bridge, a typical office, a hidden panel). The Phase 1.1 results are in `docs/progress-log.md`; every budget is met.
- **Scalability:** track up to 32 concurrent sessions across all roots (12 rendered); scan up to 2 GB of transcripts incrementally (first scan in the background, then O(new bytes)).
- **Availability/reliability:** crash-free sessions ≥ 99.5%. Every source fails independently and degrades to the next tier. Kaisha failures must never affect Claude Code.
- **Accessibility:** WCAG 2.2 AA for all SwiftUI surfaces (contrast ≥ 4.5:1 for text, never color-only state, VoiceOver labels, full keyboard navigation, Reduce Motion, Reduce Transparency).
- **i18n/l10n:** English v1, with all strings in `Localizable.xcstrings`. Japanese in v2. Dates and numbers use the locale; ISO 8601 in files.
- **Support matrix:** macOS 15 Sequoia and later, universal binary (Apple Silicon + Intel). Claude Code ≥ 2.1.300 (tested on 2.1.325); newer versions must degrade gracefully, never crash. Terminals: Terminal.app, iTerm2 and tmux get first-class focus; Ghostty, WezTerm, Warp and VS Code get app-level focus.
- **Privacy:** no network access except `gh` (user-initiated auth), Sparkle (v1.1) and licensing (v2). No analytics.

## 8. Recommended Tech Stack

> Versions verified against GitHub releases on 2026-11-16. Re-check at install time (`gh api repos/<owner>/<repo>/releases/latest`).

| Layer | Technology | Version | Rationale |
|---|---|---|---|
| Language | Swift | 6.4 toolchain (Xcode 27.2), Swift 6 language mode, complete strict concurrency | Native, safe concurrency; required for WidgetKit |
| App UI | SwiftUI (`MenuBarExtra`, `Settings`, `Window`) + AppKit `NSPanel` | macOS 15 SDK+ | Native menu bar and floating panel; SwiftUI for cards and settings |
| Rendering | SpriteKit via `SpriteView` | system | 2D sprite animation, texture atlases, nearest-neighbor filtering, tiny footprint |
| Widget | WidgetKit | system | Desktop and Notification Center widget |
| Shared state | App Group container (team-ID-prefixed) | system | Widget reads the snapshot without prompts on macOS 15+ |
| Core logic | `KaishaCore` local Swift package | — | Pure, testable logic (`swift test`), with no UI dependencies |
| Bridge CLI | `kaisha-bridge` + swift-argument-parser | 1.8.2 | Tiny signed helper for hooks and the status line |
| Project generation | XcodeGen (`project.yml`) | 2.46.0 | No `.pbxproj` merge conflicts; agent-friendly |
| Auto-update | Sparkle | 2.10.1 | Standard for notarized direct-distribution Mac apps (EdDSA-signed) |
| Tests | Swift Testing (bundled) + XCTest (UI) + in-repo snapshot helper (`AppTests/SnapshotSupport.swift`) | bundled | Modern parametrized tests; snapshot tests for cards, onboarding and the office |
| Format / lint | `swift format` (toolchain-bundled) + SwiftLint | bundled / 0.65.1 | Formatting and lint rules |
| Secrets scan | gitleaks | 8.30.1 | Pre-commit + CI |
| Git hooks | pre-commit | 4.7.0 | gitleaks, format, lint, the commit-message check (`scripts/commit-msg-check.sh`) |
| SAST | Semgrep CE | 1.185.0 | Free on private repos (CodeQL needs paid GHAS on private repos) |
| Packaging | `xcodebuild archive` + `xcrun notarytool` + create-dmg | Xcode 27.2 / 1.3.0 | Developer ID–signed, notarized, stapled DMG |
| Release | release-please-action | v5.0.0 | Changelog and semver from Conventional Commits |
| CI | GitHub Actions (`ubuntu-latest` for lint, `xcode-27` for build/test: `scripts/verify.sh --job macos`) | — | Back on GitHub since the repo went public (standard runners are free); from 2026-11-30 to 2026-12-04 the macOS checks ran on Ian's Mac. `xcode-27` is the only image on macOS 27, which the snapshot references need |
| Agent tooling | XcodeBuildMCP | 2.7.1 | Lets Claude Code build, test and run the macOS app |
| Pixel font | DotGothic16 (OFL) | — | Commercial-OK, Japanese glyphs |
| Storage | JSON files (no database) | — | Tiny data; easy to inspect; no migration tooling needed in v1 |
| License | MIT (code), CC BY 4.0 (art, sounds, docs) | — | Free and open source; no licensing or payment code (ADR-0006) |

**User-set constraints:** native macOS only; direct distribution (no App Store); local-only data; Claude Code must never be affected.
**Deliberately not used:** Supabase, Next.js, Prisma, Vercel, and the skill's other web defaults. There is no server, account system or database; multi-tenancy is handled by `rootId` / `machineId` scoping (§11).

## 9. System Architecture

### 9.1 Components

```mermaid
flowchart LR
  subgraph CC["Claude Code processes (CLI, desktop Code tab)"]
    REG["sessions/*.json"]
    TR["projects/**/*.jsonl"]
    HK["hooks → ~/.kaisha/bin/kaisha-bridge hook"]
    SL["statusLine → ~/.kaisha/bin/kaisha-statusline.sh"]
  end
  AG["claude agents --json"]
  GH["gh CLI → GitHub API"]
  subgraph APP["Kaisha.app (non-sandboxed, LSUIElement)"]
    RW[RegistryWatcher]
    AP[AgentsPoller]
    TT[TranscriptTailer]
    IS[IngestServer UDS]
    PW[PRWatcher]
    SE[StateEngine actor]
    UE[UsageEngine actor]
    ST["Store (@MainActor @Observable)"]
    MB[MenuBarExtra]
    OP[Office panel / SpriteKit]
    SW[SnapshotWriter]
  end
  WG["KaishaWidget.appex (sandboxed)"]
  REG --> RW --> SE
  AG --> AP --> SE
  TR --> TT --> SE
  TT --> UE
  HK --> IS
  SL --> IS
  IS --> SE
  IS --> UE
  GH --> PW --> SE
  SE --> ST
  UE --> ST
  ST --> MB
  ST --> OP
  ST --> SW -->|App Group snapshot.json| WG
```

- **Kaisha.app:** an agent app (`LSUIElement`). It is not sandboxed, because it must read `~/.claude` and spawn `claude`, `gh` and `tmux`. It uses the hardened runtime and is notarized.
- **KaishaWidget.appex:** sandboxed (as WidgetKit requires). It reads only `snapshot.json` from the App Group container.
- **kaisha-bridge:** a signed CLI helper, copied from the app bundle to `~/.kaisha/bin/` on Enable, so hooks keep resolving if the app moves. Subcommands: `hook`, `statusline`, `doctor`, `uninstall`, `version`.
- **kaisha-statusline.sh:** a POSIX `sh` wrapper in `~/.kaisha/bin/`. It is the only command referenced from `statusLine` and always falls back to the original command.

### 9.2 Data flows

1. **Registry flow:** FSEvents → decode `sessions/<pid>.json` → `SessionSeen` / `SessionGone` → StateEngine.
2. **Reconcile flow:** a timer or registry change → `claude agents --json` → `AgentsSnapshot` → StateEngine (it authoritatively sets `waitingFor`, `state`, and liveness).
3. **Transcript flow:** for each live session, read `[offset, EOF)` → parse JSON lines → `UsageDelta` (UsageEngine) plus `ToolInFlight` (StateEngine, best effort).
4. **Hook flow:** Claude Code spawns `kaisha-bridge hook` → the bridge writes a length-prefixed NDJSON frame to `~/.kaisha/run/ingest.sock` → IngestServer checks the peer uid (`getpeereid`) → validate → `HookEvent` → StateEngine.
5. **Status line flow:** Claude Code runs the wrapper → it tees stdin to `kaisha-bridge statusline` → IngestServer → `StatusLineSnapshot` → UsageEngine (limits, cost) and PRWatcher (PR).
6. **PR flow:** idle session with a branch → PRWatcher (`gh`, 1 call per 10 s cap) → `PRStatus` → StateEngine.
7. **Output flow:** Store → SwiftUI menu, panel and SpriteKit scene; SnapshotWriter (debounced 2 s) → App Group `snapshot.json` → `WidgetCenter.reloadTimelines` (throttled).

### 9.3 Trust boundaries

| ID | Boundary | Data crossing | Primary control |
|---|---|---|---|
| TB1 | Claude Code → bridge → IngestServer | Hook and status line JSON | Unix socket in a `0700` dir, `getpeereid` uid == own uid, 256 KB frame cap, schema validation, write-only protocol |
| TB2 | `~/.claude` files → Kaisha | Registry, transcripts (may contain secrets and untrusted tool output) | Read-only, tolerant parsers, content never persisted or logged, field allow-list |
| TB3 | Kaisha → `gh` → GitHub | PR queries | `Process` with argv arrays (no shell), validated cwd, rate cap; token stays with `gh` |
| TB4 | Kaisha → `~/.claude/settings.json` | Hook and status line entries | Explicit consent + diff, backup, atomic write, validation, owned-entry tagging |
| TB5 | Kaisha → App Group → Widget | Minimal snapshot | Names, states and numbers only; versioned schema |
| TB6 | Update server → Kaisha (v1.1) | App binaries | HTTPS + Sparkle EdDSA + Developer ID + notarization |
| TB7 | Kaisha → Terminal / iTerm2 / tmux | Focus commands | TTY validated `^/dev/ttys[0-9]+$`; argv passing, no script string interpolation |
| TB8 | Kaisha → `claude stop` → a background session (FR-31) | A validated short id | Explicit confirmation every time, naming the exact command. Argv `["stop", <id>]`, no shell. Id regex `^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$`. Background sessions only, and the command must still match what was confirmed (ADR-0005) |

### 9.4 State model

```swift
enum Activity: Equatable, Sendable {
  case arriving, leaving
  case thinking
  case coding(target: String?)        // Edit, Write, MultiEdit, NotebookEdit
  case running(target: String?)       // Bash, BashOutput, KillShell, Monitor, mcp__* (v1)
  case reading(target: String?)       // Read, Grep, Glob, LS, LSP, WebFetch, WebSearch, ToolSearch
  case delegating(count: Int)         // Agent/Task/Workflow in flight
  case needsPermission(tool: String?) // permission prompt
  case needsAnswer                    // AskUserQuestion, ExitPlanMode, elicitation, "input needed"
  case waitingOnPR(PRStatus)
  case idle                           // time in state: SessionState.activitySince
  case napping                        // idle ≥ nap threshold (15 min)
  case done                           // turn finished (transient, 4 s)
  case error(String?)
  case compacting
  case rateLimited(resetsAt: Date?)
  case unknown
}
```

**Precedence when signals conflict** (highest first):
1. `needsPermission`
2. `needsAnswer`
3. `error`
4. `rateLimited`
5. `compacting`
6. tool activity: `coding` / `running` / `reading` / `delegating`
7. `thinking`
8. `waitingOnPR`
9. `done`
10. `napping`
11. `idle`

A signal older than its source's freshness window (hooks 120 s, agents 15 s, registry 30 s, transcript 60 s) loses to a fresher lower-tier signal. "Needs you" = `needsPermission` ∪ `needsAnswer`.

**Signal → activity mapping**

| Signal | Tier | Activity |
|---|---|---|
| Registry `status: busy` | 0 | `thinking` (refined by others) |
| Registry `status: idle` | 0 | `idle` → `waitingOnPR` if an open PR exists |
| Agents `status: waiting` + `waitingFor: "permission prompt"` / `"sandbox request"` | 0 | `needsPermission` |
| Agents `waitingFor: "input needed"` / `"dialog open"` / `"worker request"` | 0 | `needsAnswer` |
| Agents `state: blocked` (background) | 0 | `needsAnswer` (or `needsPermission` if `waitingFor` says so) |
| Agents `state: failed` | 0 | `error` |
| Transcript: last assistant `tool_use` with no matching `tool_result` | 0 (best effort) | Tool-mapped activity |
| `UserPromptSubmit` | 1 | `thinking` |
| `PreToolUse(tool)` | 1 | Tool-mapped; `AskUserQuestion` / `ExitPlanMode` → `needsAnswer` |
| `PostToolUse` / `PostToolUseFailure` | 1 | `thinking` |
| `PermissionRequest`; `Notification(permission_prompt)` | 1 | `needsPermission` |
| `Notification(elicitation_dialog \| agent_needs_input)` | 1 | `needsAnswer` |
| `Notification(idle_prompt)` | 1 | `idle` |
| `Stop` | 1 | `done` → `idle` |
| `StopFailure` | 1 | `error` |
| `SubagentStart` / `SubagentStop` | 1 | `delegating(count ± 1)` |
| `PreCompact` / `PostCompact` | 1 | `compacting` / `thinking` |
| `SessionStart` / `SessionEnd` | 1 | `arriving` / `leaving` |
| Status line `rate_limits.*.used_percentage ≥ 100`; `Notification(quota_*)` | 1 | `rateLimited` |
| PRWatcher result | 0 / 1 | `waitingOnPR(ci, review)` details |

### 9.5 Activity → office scene

| Activity | Scene | Animation (art spec) | Overlay |
|---|---|---|---|
| `arriving` / `leaving` | Walks in from or out to the elevator | `walk` | — |
| `thinking` | Seated, hand on chin | `sit_thinking` | "…" |
| `coding` | Typing fast, monitor glowing | `sit_typing` | — |
| `running` | At the copier, light blinking | `stand_copier` | — |
| `reading` | At the filing cabinet with a binder | `stand_filing` | — |
| `delegating` | Typing; kōhai sprites in v2 | `sit_typing` | small "×N" |
| `needsPermission` | At the bucho's desk holding a document for the hanko | `stand_hanko_request` | red "!" |
| `needsAnswer` | Hand raised at desk | `raise_hand` | red "?" |
| `waitingOnPR` | Ringi-sho in tray, checking watch | `sit_wait_pr` | CI badge ⏳ / ✓ / ✗ |
| `idle` | Sipping green tea | `sip_tea` | — |
| `napping` | Inemuri (dozing upright) | `nap_inemuri` | "Zzz" |
| `done` | Bows (ojigi) | `bow` | — |
| `error` | Head in hands | `sweat_panic` | sweat drop |
| `compacting` | Feeding the shredder | `shred` | — |
| `rateLimited` | Staring at the time-card clock | `stare_clock` | clock |
| `unknown` | Seated, idle | `sit_idle` | "?" |

Until the final art lands, the overlays are placeholder text bubbles (`App/Office/BubbleNode.swift`): "!!" for an error, and "PR ✓", "PR ✗", "PR .." or "PR" for a pull request, red when CI fails or changes are requested.

**Layout** (`App/Office/OfficeLayout.swift`). The 12 desks form two islands (島) of three back-to-back pairs, in an L: the window island under the windows (desks 0–5) and the wall island along the left wall (desks 6–11). The bucho's desk, marked "YOU", faces the room from the front corner. The filing cabinet, copier and shredder stand along the window wall in the back corner, the time clock stands under the wall clock on the left wall, and the elevator is on the left wall in the back corner. Signs along the bottom edge show "+N in the break room" (left) and "待合室 · N waiting" (right). Back-row sitters face the room, with plate and bubble above the head; front-row sitters have their backs to you, with plate and bubble on the floor in front of them.

Each prop and the bucho's desk take one session at a time, first come, first served. The rest wait seated at their own desks with the same overlay (typing for the copier, filing cabinet and shredder; a raised hand with "!" for the bucho; idle with the clock for the time clock; `AnimationCatalog.seatedClip`), so no two characters ever share a spot. The elevator is a doorway: sessions walk out of it toward their desks and back into it when they leave.

Walks follow the aisles (`OfficeLayout.aisleLinks`) around desks, props and everyone at a seat or stand spot, showing the walk strip that faces the way they go. A walk starts only when its whole way is clear of every other walker; until then the character waits where it is (an arrival waits in the elevator). A walker's plate and bubble hide until it arrives, and plates and bubbles of characters at rest hide while a walker passes under them.

### 9.6 Concurrency
- `IngestServer`, `RegistryWatcher`, `AgentsPoller`, `TranscriptTailer` and `PRWatcher` are actors emitting `SourceEvent`s into an `AsyncStream`.
- `StateEngine` (actor) reduces events → `[SessionID: SessionState]` and publishes diffs to the `@MainActor` `Store`.
- SpriteKit runs on the main thread. The scene subscribes to Store diffs and never polls.

## 10. File & Folder Structure

> This is the v0 plan (2026-11-16), kept for history. The repo has grown since; for the current layout, see the architecture map in `CLAUDE.md` and the repo itself.

```
kaisha/
├── .claude/
│   ├── settings.json                  # project permissions for Claude Code
│   ├── agents/
│   │   ├── security-reviewer.md       # installer/IPC/redaction-focused review
│   │   ├── swift-test-writer.md       # Swift Testing tests from fixtures
│   │   └── sprite-integrator.md       # validates atlases against the art spec
│   └── commands/
│       ├── simulate.md                # run an office simulator timeline
│       ├── capture-fixtures.md        # record + redact real payloads into fixtures
│       └── release-check.md           # pre-release checklist
├── .github/
│   ├── workflows/
│   │   ├── ci.yml
│   │   └── release.yml
│   ├── dependabot.yml
│   ├── CODEOWNERS
│   └── pull_request_template.md
├── App/                               # Kaisha.app target
│   ├── KaishaApp.swift
│   ├── AppDelegate.swift
│   ├── Store.swift
│   ├── MenuBar/MenuBarContent.swift
│   ├── MenuBar/StatusBadge.swift
│   ├── Panel/OfficePanel.swift        # NSPanel subclass
│   ├── Panel/OfficePanelController.swift
│   ├── Office/OfficeScene.swift
│   ├── Office/IsoGrid.swift
│   ├── Office/DeskNode.swift
│   ├── Office/SalarymanNode.swift
│   ├── Office/BubbleNode.swift
│   ├── Office/AnimationCatalog.swift
│   ├── Office/PlaceholderArt.swift
│   ├── Usage/TimeCardView.swift
│   ├── Usage/ExpenseSlipView.swift
│   ├── Cards/SessionCardView.swift
│   ├── Focus/SessionFocuser.swift
│   ├── Focus/TerminalFocusers.swift
│   ├── Alerts/AlertCenter.swift
│   ├── Settings/SettingsView.swift
│   ├── Settings/EnhancedModeView.swift
│   ├── Diagnostics/DiagnosticsView.swift
│   ├── Simulator/SimulatorController.swift
│   ├── Resources/Assets.xcassets
│   ├── Resources/Sprites/Characters.atlas/   # SpriteKit atlas folders (PNG frames, art guide §6)
│   ├── Resources/Sprites/Office.atlas/
│   ├── Resources/Sprites/UI.atlas/
│   ├── Resources/Sprites/palette-swap.json   # hair/suit/tie key colors → per-session/project variants
│   ├── Resources/PriceTable.json
│   ├── Resources/Localizable.xcstrings
│   ├── Info.plist
│   └── Kaisha.entitlements
├── Widget/
│   ├── KaishaWidgetBundle.swift
│   ├── Provider.swift
│   ├── SmallOfficeView.swift
│   ├── MediumOfficeView.swift
│   ├── LargeOfficeView.swift
│   ├── Info.plist
│   └── KaishaWidget.entitlements
├── Bridge/
│   ├── main.swift
│   ├── HookCommand.swift
│   ├── StatusLineCommand.swift
│   ├── DoctorCommand.swift
│   ├── UninstallCommand.swift
│   └── kaisha-statusline.sh
├── Packages/KaishaCore/
│   ├── Package.swift
│   ├── Sources/KaishaCore/
│   │   ├── Model/{Session,Activity,Usage,PRStatus,WidgetSnapshot,ClaudeRoot}.swift
│   │   ├── DataSources/{RegistryScanner,RegistryWatcher,FSEventsMonitor,AgentsPoller,ClaudeCLILocator,TranscriptTailer,IngestServer,PRWatcher}.swift
│   │   ├── Engine/{StateEngine,ActivityClassifier,UsageEngine,PriceTable,DeskAllocator}.swift
│   │   ├── Install/{EnhancedModeInstaller,SettingsMerger,BackupStore}.swift
│   │   ├── IPC/{Frame,UnixSocketServer,UnixSocketClient}.swift
│   │   └── Support/{Redactor,ProcessRunner,Clock,Paths,Log}.swift
│   └── Tests/KaishaCoreTests/
│       ├── Fixtures/{registry,agents,hooks,statusline,transcripts,settings}/
│       └── *.swift
├── Simulator/
│   ├── all-states.json
│   └── busy-morning.json
├── Tests/
│   ├── KaishaUITests/
│   ├── Accuracy/
│   └── Performance/
├── docs/
│   ├── implementation-plan.md
│   ├── progress-log.md
│   ├── compliance-roadmap.md
│   ├── art/prompt-guide.md
│   ├── art/references/README.md
│   ├── adr/0001-native-swift-spritekit.md
│   ├── adr/0002-tiered-data-sources-and-bridge.md
│   ├── adr/0003-direct-distribution-no-sandbox.md
│   ├── adr/0004-no-undocumented-usage-api.md
│   ├── adr/0005-close-background-sessions.md
│   └── runbooks/{sessions-missing,statusline-broken,high-cpu}.md
├── scripts/
│   ├── bootstrap.sh                   # brew bundle, pre-commit install, xcodegen
│   ├── capture-fixtures.sh
│   ├── check-sprites.sh
│   ├── lint.sh
│   └── release.sh
├── project.yml                        # XcodeGen spec
├── Brewfile
├── .pre-commit-config.yaml
├── .swiftlint.yml
├── .swift-format
├── .editorconfig
├── .gitattributes
├── .gitignore
├── config.example.json                # planned config keys (stale: settings live in UserDefaults, §11)
├── CHANGELOG.md
├── CLAUDE.md
├── LICENSE                            # MIT (code)
├── LICENSE-ASSETS.md                  # CC BY 4.0 (art, sounds, docs)
├── TRADEMARKS.md                      # the name and icon aren't licensed
├── THIRD_PARTY_NOTICES.md             # Sparkle, Swift Argument Parser
├── CONTRIBUTING.md                    # DCO sign-off, same licenses in and out
├── PRD.md
└── README.md
```

**Since then** (not in the plan above):
- `App/Office/OfficeLayout.swift` (desks, props, stand spots and aisles), `App/Office/Walks.swift` and `App/Office/OfficeScene+Walking.swift` (walks along the aisles).
- `App/WaitingRoom/` (FR-32).
- `AppTests/` (the snapshot suite and the office geometry suites) and `UITests/` (XCUITest smoke), in place of `Tests/`.
- More `Simulator/*.json` timelines.
- `docs/guides/` (how-tos).
- `scripts/` for release (`scripts/release/`), perf, a11y, sprites, sounds and docs.

> There is no `.env.example`: v1 has no secrets. Signing and notarization credentials live in the login Keychain locally and in GitHub Actions encrypted secrets (§13.6). `config.example.json` is left over from this plan: the app never writes a `config.json`, and its settings live in UserDefaults (§11).

## 11. Data Model

Storage:
- `~/Library/Application Support/Kaisha/`: `desks.json`, `usage.json` (the usage ledger and transcript cursors, saved together), `office-time.json`, `onboarding.json`, `enhanced-mode.json`, `limits.json`, `limit-alerts.json` and `backups/` (plus `debug-state.json` in Debug builds).
- `~/.kaisha/`: `bin/`, `run/ingest.sock` and `original-statusline`.
- The App Group container: `snapshot.json`.
- UserDefaults for settings (there is no `config.json`): `office.*` keys (nap threshold, waiting-room hours, tool-target privacy, aliases, desk pins), `panel.*` keys, `alerts.*` keys, `limitAlertsEnabled` and `updates.beta`.

Usage and limit records carry `rootId`, the local equivalent of tenant scoping. `machineId` isn't stored yet; a future multi-Mac / team office would add it. There are no shared mutable singletons. RLS is not applicable (no database).

| Entity | Fields (type) | Relationships / indexes | Sensitivity |
|---|---|---|---|
| `Machine` (planned, not stored in v1) | `machineId: UUID`, `hostname: String` | 1 per install | **Internal** (hostname may identify the user) |
| `ClaudeRoot` (not persisted) | `rootId: String` (`default`, or a hash of the path), `path: String`, `label: String` | From `~/.claude` and `CLAUDE_CONFIG_DIR` at launch | **Sensitive-internal** (path contains username) |
| `Session` (in memory) | `id: String` (sessionId), `rootId`, `pid: Int32`, `name: String`, `cwd: String`, `project: String`, `gitBranch: String?`, `entrypoint: enum`, `kind: enum`, `startedAt: Date`, `activity: Activity`, `activitySince: Date`, `toolTarget: String?` (redacted), `waitingFor: String?`, `pr: PRStatus?`, `model: String?`, `contextPct: Double?`, `tokens: TokenTotals`, `costUSD: Decimal?`, `deskIndex: Int`, `alias: String?` | Keyed by `(rootId, id)` | **Sensitive**: `name`, `cwd`, `toolTarget`, `gitBranch` (may contain client or project names) |
| `DeskAssignment` (persisted, `desks.json`) | `sessionId`, `deskIndex: Int`, `pinned: Bool`, `assignedAt: Date`, `lastSeenAt: Date` | Unique `sessionId`; unique `deskIndex` among live | Internal (aliases and pins are settings) |
| `ActivityEvent` (in-memory ring, 200) | `id: UUID`, `rootId`, `sessionId`, `source: enum`, `kind: String`, `toolName: String?`, `at: Date` | Per session | Internal (no content) |
| `UsageSnapshot` (persisted, `limits.json`, latest per root) | `rootId`, `capturedAt: Date`, `fiveHour: {usedPct: Double, resetsAt: Date}`, `sevenDay: {usedPct, resetsAt}` | Latest wins | Internal |
| `DailyUsage` (persisted, `usage.json`, 400 days) | `rootId`, `date: String (YYYY-MM-DD)`, `model: String`, `inputTokens, outputTokens, cacheCreationTokens, cacheReadTokens: Int64`, `estCostUSD: Decimal` | Unique `(rootId, date, model)` | Internal |
| `TranscriptCursor` (persisted, `usage.json`, with the ledger) | `path: String`, `inode: UInt64`, `offset: UInt64`, `recentMessageKeys: [String]` (≤ 128 64-bit FNV-1a hashes, for dedup) | Unique `path` | Sensitive-internal (path) |
| `PRStatus` | `number: Int`, `url: URL`, `title: String`, `state`, `isDraft`, `ci: pending\|passing\|failing\|none`, `review: required\|approved\|changesRequested\|none`, `checkedAt: Date` | Session 1→0..1 | **Sensitive** (title) |
| `Settings` (UserDefaults) | `office.napMinutes`, `office.waitingRoomHours`, `office.waitingRoomRemoveHours`, `office.toolTargetPrivacy: off\|redacted\|full`, `office.aliases`, `office.deskPins`; `panel.scale`, `panel.opacity`, `panel.alwaysOnTop`, `panel.clickThrough` (AppKit saves the frame); `alerts.notifyNeedsYou`, `alerts.notifyPR`, `alerts.sound`, `limitAlertsEnabled`; `updates.beta` | One per user | Sensitive (aliases) |
| `EnhancedModeState` (`enhanced-mode.json`; the command also in `~/.kaisha/original-statusline` for the wrapper) | `installedAt: Date`, `originalStatusLine: String?` (the user's `statusLine` object as JSON), `lastBackup: String?` | Present only while Enhanced Mode is on | Sensitive-internal (original command) |
| `SessionDayUsage` (persisted in `usage.json`, 8 days) | `sessionId`, `date: String (YYYY-MM-DD)`, tokens and `estCostUSD` | Unique `(sessionId, date)`; feeds the daily office report | Internal (no content) |
| `OfficeTimeDay` (persisted, `office-time.json`, 35 days) | `date`, `sessionId`, `name (≤ 80)`, `project (≤ 80)`, `gitBranch?`, `firstSeen`, `lastSeen`, seconds per bucket (working, needsYou, waitingOnPR, idle, blocked) | Unique `(date, sessionId)`; observed only while Kaisha runs | Internal (labels, no content) |
| `WidgetSnapshot` (App Group) | `schema: 1`, `generatedAt`, `needsYou: Int`, `desks: [{deskIndex, label (≤14), activityCode, since}]`, `usage: {fiveHourPct, fiveHourResetsAt, sevenDayPct, sevenDayResetsAt, todayCostUSD}` | — | Sensitive (labels); **no paths, no targets** |

Files are written `0600`, directories `0700`. Message content, tool inputs and outputs, and prompts are **never** persisted.

## 12. API Design

Kaisha has no network API in v1. Its interfaces are a local IPC protocol, a CLI, and a URL scheme.

**12.1 IngestServer IPC (Unix domain socket)**
- **Path:** `~/.kaisha/run/ingest.sock`. The parent dir is `0700`; the socket is created with `umask 077`; peer uid is verified with `getpeereid`.
- **Framing:** 4-byte big-endian length + UTF-8 JSON, max 256 KB. **Write-only:** the server never sends application data back. Each connection carries one frame and is then closed.
- **Envelope (v1):**
  ```json
  {"v":1,"kind":"hook","sentAt":"2026-11-16T11:42:03.120Z","bridgeVersion":"0.1.0","payload":{ "...Claude Code hook stdin JSON..." }}
  ```
  `kind ∈ {hook, statusline}`.
- **Validation:**
  - `v == 1`.
  - `payload.session_id` must match `^[A-Za-z0-9-]{8,64}$`.
  - `hook_event_name` must be in the allow-list.
  - Unknown fields are ignored; strings are truncated to 2 KB.
- **Errors:** an invalid frame is dropped and counted in Diagnostics (no response, so callers cannot probe).
- **Rate limiting:** a bounded queue of 10,000 frames. Under pressure, the oldest non-critical events (`PostToolUse`, status line) are dropped first; `PermissionRequest`, `Notification` and `Stop` are never dropped.
- **Versioning:** the envelope `v` field; the server accepts the current version and one previous version.

**12.2 `kaisha-bridge` CLI**

| Command | Purpose | Contract |
|---|---|---|
| `kaisha-bridge hook` | Forward minimized hook stdin | ≤ 150 ms total, stdout empty, exit 0 always |
| `kaisha-bridge statusline` | Forward a status line snapshot | Called by the wrapper in the background; exit 0 always |
| `kaisha-bridge doctor` | Print integration health | Human-readable; `--json` for machine output |
| `kaisha-bridge uninstall` | Remove Kaisha entries from `settings.json` | Same code path as the in-app Disable; prints the backup path |
| `kaisha-bridge version` | Print version | semver |

**12.3 URL scheme** — `kaisha://focus?session=<sessionId>`, `kaisha://open`, `kaisha://settings`, `kaisha://settings/general`, `kaisha://settings/enhanced`. Parameters are validated against live sessions, and unknown sessions are ignored.

**12.4 Installed Claude Code settings (exact shape)**
```json
{
  "statusLine": { "type": "command", "command": "~/.kaisha/bin/kaisha-statusline.sh" },
  "hooks": {
    "PreToolUse":   [{ "matcher": "*", "hooks": [{ "type": "command", "command": "~/.kaisha/bin/kaisha-bridge hook", "async": true }] }],
    "PermissionRequest": [{ "matcher": "*", "hooks": [{ "type": "command", "command": "~/.kaisha/bin/kaisha-bridge hook", "async": true }] }],
    "Notification": [{ "hooks": [{ "type": "command", "command": "~/.kaisha/bin/kaisha-bridge hook", "async": true }] }]
  }
}
```
The same entry is repeated for every event in FR-9. Per the hooks docs, `command` strings run via `sh -c` (so `~` expands), and `"async": true` hooks run in the background: Claude Code ignores their output and never waits on them. Kaisha's hooks therefore cannot block or influence a session even in principle. Confirmed live on 2026-11-16 (Spike S2): with `async: true`, every event Kaisha needs fired in a sandbox session, each logged within the same second as the action, and the permission prompt was unaffected.

## 13. Security Architecture

### 13.1 Threat model (STRIDE)

**Flow A — Hook and status line ingest (TB1)**

| Threat | Scenario | Control |
|---|---|---|
| S | Another local process forges events (fake "needs you") | Socket dir `0700`; `getpeereid` uid check. Same-uid malware is out of scope (it already owns the account). |
| T | A malformed or oversized frame corrupts state | 256 KB cap, schema validation, truncation, tolerant decoding, fuzz tests |
| R | "Why did it show X?" | Diagnostics ring buffer of event metadata with source and timestamp |
| I | The bridge leaks tool inputs or secrets | Bridge forwards stdin only to the local socket; the app keeps an allow-list of fields; `tool_input` reduced to a redacted target; never logged |
| D | Event flood slows the app or Claude Code | Bridge budget 150 ms, then exits 0; bounded queue; critical events prioritized |
| E | **Kaisha influences Claude Code permission decisions** via hook output | Hooks are installed with `"async": true`, so Claude Code ignores their output (documented). Defense in depth: the bridge never writes stdout and always exits 0 (contract test over every fixture event), and no `decision` / `permissionDecision` is ever emitted. |

**Flow B — Enhanced Mode install / uninstall (TB4)**

| Threat | Scenario | Control |
|---|---|---|
| S | — | N/A (user-initiated in the UI or CLI) |
| T | Corrupting `settings.json` breaks Claude Code | Timestamped backup, JSON merge of owned entries only, atomic rename, re-parse validation, auto-restore on failure, golden-file tests |
| R | User can't tell what changed | Diff preview before apply; backup path shown; log entry |
| I | The original status line command leaks | Stored in `enhanced-mode.json` and `~/.kaisha/original-statusline` (`0600`); never in logs or the widget |
| D | A wrapper failure blanks the status line | The wrapper always runs the original command, even if the bridge is missing or fails; it survives app deletion |
| E | Symlink tricks redirect the write | Resolve the path; refuse if outside `$HOME` or not a regular file; refuse if managed policy controls hooks |

**Flow C — Reading transcripts and displaying activity (TB2, TB5)**

| Threat | Scenario | Control |
|---|---|---|
| I | Secrets in commands or paths appear on screen (screen sharing) or in the widget | Redaction by default (basename / program / host), privacy setting, widget has labels and states only, VoiceOver labels exclude targets |
| T | Malicious content in a transcript crashes the parser | Line-by-line `JSONSerialization` with size caps; per-line failure isolation; fuzz tests |
| D | A huge transcript causes CPU spikes | Incremental offsets, a background `utility` QoS queue, 2 MB/s read cap on first scan |

**Flow D — Click-to-focus automation (TB7)**

| Threat | Scenario | Control |
|---|---|---|
| T / E | Injection via a crafted TTY or session name into AppleScript or shell | TTY regex; AppleScript parameters via `NSAppleEventDescriptor` (no string building); `Process` argv (no shell) for `tmux` |
| I | Apple Events permission overreach | Request Automation for Terminal and iTerm2 only, lazily, on first focus |

**Flow F — Close Session (TB8, FR-31)**

| Threat | Scenario | Control |
|---|---|---|
| T / E | A crafted id or `kind` in `claude agents --json` injects options or targets something else | Id regex (no leading `-`), argv only, background `kind` from `claude agents` only. The pipeline rebuilds the command from its own state and refuses it if it changed since the confirmation, if the session is leaving or finished, or if two sessions report the same id |
| S | Something other than the user triggers a stop | Only the right-click menus and a VoiceOver action reach it, all behind the same confirmation alert, where Return picks Cancel. The `kaisha://` URL scheme has no close action, and the simulator never runs it |
| D | `claude stop` hangs | 15 s timeout, then SIGTERM, then SIGKILL after a 2 s grace; one stop per session at a time |
| I | The CLI's error text leaks into logs | Its first line, with control characters removed and capped at 160 characters, appears only in the alert. Logs and Diagnostics record "stop ok" / "stop failed" and an 8-character id prefix |
| R | Did Kaisha stop it? | Diagnostics records every attempt and its outcome |

**Flow E — Distribution and updates (TB6, v1.1)**

| Threat | Scenario | Control |
|---|---|---|
| S / T | Malicious update | Developer ID signing, notarization + stapling, Sparkle EdDSA signatures, HTTPS-only appcast, hardened runtime, no `disable-library-validation` |

### 13.2 OWASP ASVS L2 mapping

ASVS targets web apps, so only the applicable chapters are mapped. N/A chapters are listed explicitly so their omission is a decision, not a gap.

| ASVS chapter | Applies to | Kaisha control |
|---|---|---|
| V1 Architecture & threat modeling | Whole app | §9 trust boundaries, §13.1 STRIDE, ADRs 0001–0006 |
| V2 Authentication / V3 Sessions | — | **N/A**: single-user local app with no accounts, and no license keys (free, ADR-0006). |
| V4 Access control | IPC, installer, Close Session | Deny-by-default: IPC is write-only with an event allow-list. The only write to Claude Code config is the consented installer, and the only action on a session is the confirmed `claude stop` for background sessions (TB8) |
| V5 Validation & encoding | IPC frames, transcripts, registry, `gh` JSON, URL scheme | Schema validation, size caps, regexes for ids and TTYs, argv-only process spawning, AppleScript parameters |
| V6 Stored cryptography | — | **N/A**: Kaisha stores no secrets. Signing and Sparkle keys stay in the Keychain and GitHub secrets, outside the app |
| V7 Errors & logging | All | `os.Logger` with `.private` for paths, names and targets; no content, inputs or commands in logs; Diagnostics redaction |
| V8 Data protection | Snapshot, config, cursors | Data minimization (no content), `0600` / `0700` permissions, minimal widget snapshot |
| V10 Malicious code / supply chain | Dependencies, build | 2 pinned SPM deps, Swift Argument Parser and Sparkle (`Package.resolved` committed), Dependabot, Semgrep, gitleaks, signed and notarized builds |
| V12 Files & resources | `settings.json`, transcripts | Path resolution, symlink and regular-file checks, atomic writes, backups |
| V13 API | IPC, URL scheme | Versioned envelope, rate limiting, input validation, no data returned |
| V14 Configuration | Build | Hardened runtime, minimal entitlements (App Group; Apple Events usage strings), no debug entitlements in release |

### 13.3 Authentication
None in v1 — local single-user; IPC is authenticated by filesystem permissions plus a peer uid check. v2 adds none: Kaisha is free, with no accounts or license activation (ADR-0006).

### 13.4 Authorization
Deny-by-default capabilities:
- The bridge can only submit events.
- The app only reads Claude Code data, with one exception: Close Session (FR-31) runs `claude stop <id>` on a background session after the user confirms.
- The single write path into Claude Code (the installer) requires explicit consent each time.
- The widget can only read `snapshot.json`.
- There is no command channel from Kaisha into sessions in v1: no prompts, messages or permission decisions, and interactive sessions are never signalled.

### 13.5 Data classification

| Field / data | Classification | Controls |
|---|---|---|
| Transcript content, prompts, tool inputs and outputs | **Confidential** | Never persisted, logged, or displayed (except redacted target) |
| Original status line command | Confidential | `enhanced-mode.json` and `~/.kaisha/original-statusline`, `0600`; not logged |
| `cwd`, paths, root paths, hostname | Sensitive-internal | Displayed `~`-abbreviated; `.private` in logs; excluded from the widget |
| Session names, aliases, branch, PR title | Sensitive | Displayed in the app; widget labels truncated; `.private` in logs |
| Activity states, counts, tokens, cost, limits | Internal | Persisted as aggregates |
| Signing / notarization / Sparkle keys | Secret | Keychain locally; GitHub encrypted secrets in CI |

### 13.6 Secrets management
- **v1 runtime:** none required. The UDS design removes the need for an IPC token.
- **Build/release (v1.1):**
  - Developer ID `.p12` + password, App Store Connect API key (`notarytool`), and the Sparkle EdDSA private key.
  - Stored in the macOS Keychain locally and in GitHub Actions encrypted secrets (environment `release`, required reviewer = Ian).
  - Rotated yearly or on suspected exposure; rotation is documented in `docs/runbooks/` (v1.1).
- **Never:** secrets in the repo, `project.yml`, or logs; gitleaks runs as a pre-commit hook and in CI.

### 13.7 Logging & audit
- **Logged:** source health, event kinds, state transitions (ids only), installer actions (backup path, result), errors.
- **Never logged:** message content, prompts, tool inputs, commands, file contents, tokens, or keys.
- **Retention:** unified log (OS-managed) plus an in-memory ring of 200 events.
- **Installer audit:** each backup file is the immutable record of a change.

### 13.8 Compliance mapping
- **v1:** no regulated data and no data leaves the machine, so GDPR, SOC 2, HIPAA and PCI do not apply.
- **v2 (going public):** see `docs/compliance-roadmap.md`. Kaisha is free and open source, so there's no EULA, store, sales tax or buyer data (ADR-0006). It covers the licenses (MIT, CC BY 4.0, third-party notices), a privacy statement ("Kaisha collects nothing"), Apple notarization requirements, and trademark guidance (nominative "for Claude Code" only, no Anthropic marks; Kaisha's own name and icon in `TRADEMARKS.md`).

### 13.9 Vulnerability management
- Dependabot version updates for KaishaCore's SPM pins and GitHub Actions, weekly. Dependabot alerts (on since 2026-12-05) cover every pin through GitHub's dependency graph, the app's Sparkle and Swift Argument Parser in `Config/Package.resolved` included.
- Semgrep on every PR; gitleaks on commit and PR. GitHub secret scanning with push protection (on since 2026-12-05) refuses a push that contains a known secret format.
- Fix SLAs: critical 48 h, high 7 d, medium 30 d, low next release.
- Security fixes ship as patch releases via Sparkle.

## 14. Git Workflow & Standards

- **Branching:** GitHub Flow. Short-lived `feat/…`, `fix/…`, `docs/…`, `chore/…`, `refactor/…`, `test/…` branches are cut from `main` → PR → squash-merge → delete the branch. Never commit to `main` directly.
- **Commits:** Conventional Commits. Examples:
  - `feat(core): map PermissionRequest hook to needsPermission activity`
  - `fix(installer): keep existing statusLine padding when wrapping`
  - `docs(art): add copier and shredder animation prompts`
- **Signed commits:** SSH signing (`git config gpg.format ssh`, `commit.gpgsign true`). Recommended now; required once the repo goes public or gains collaborators.
- **PR rules:**
  - aim for ≤ 400 changed lines;
  - use the template (summary, change type, testing, screenshots/GIF for UI, security considerations, breaking-change flag, rollback plan);
  - required check: `ci-ok` (it needs `lint` and, for a code change, the `macos` job);
  - `CODEOWNERS`: `* @ramenstack`;
  - self-merge allowed (solo).
- **Branch protection:** on since 2026-12-04, as the ruleset `main: ci-ok required`. It requires the `ci-ok` check from GitHub Actions on `main`, with no bypass, so GitHub refuses a merge without it, even the owner's. Not on yet: linear history, no force push, and dismissal of stale approvals.
- **Releases:**
  - release-please opens a release PR from Conventional Commits; merging it tags `vX.Y.Z`.
  - `release.yml` then archives, signs, notarizes, staples, builds the DMG, generates the Sparkle appcast, and publishes a GitHub Release.
  - `MARKETING_VERSION` follows semver; `CURRENT_PROJECT_VERSION` is the CI run number.
- **Hotfix:** cut `fix/…` from `main`, open a PR, then release-please produces a patch release; Sparkle delivers it within 24 h.

## 15. CI/CD Pipeline

| Stage | Runner | Required | Tooling |
|---|---|---|---|
| 1. Secrets scan | ubuntu | ✅ | gitleaks 8.30.1 |
| 2. Lint + format check | ubuntu | ✅ | SwiftLint 0.65.1 (container), `swift format lint` |
| 3. SAST | ubuntu | ✅ | Semgrep 1.185.0 (`p/default`) |
| 4. Core unit tests | `xcode-27` | ✅ for code changes | `swift test --package-path Packages/KaishaCore` |
| 5. App build + UI smoke | `xcode-27` | ✅ for code changes | `xcodegen generate` → `xcodebuild build test` (unsigned) |
| 6. Snapshot tests | `xcode-27` | ✅ for code changes | `AppTests/SnapshotSupport.swift` (in-repo, no library) |
| 7. Performance budget | local (Release build) | Before a release | `scripts/perf/audit.py`; CI runs only its logic tests (`scripts/perf/test_audit.py`) |
| 8. Package (tags only) | macos-26 | ✅ for release | archive → sign → notarize → staple → DMG → appcast |
| 9. Publish | ubuntu | Manual approval (env `release`) | GitHub Release + appcast upload |

- **Environments:** `dev` (local Debug), `beta` (Sparkle beta channel, v1.1), `release` (stable channel; manual approval).
- **As built (Phase 1.1):**
  - release-please runs by hand. Its PR is opened with the Actions token, which starts no CI, so it dispatches `ci.yml` on the PR's branch; when the PR merges it dispatches `release.yml` on the new tag.
  - `scripts/release.sh` does the packaging; `scripts/release/appcast.py` signs the appcast with OpenSSL ed25519, so Sparkle's own tools aren't needed.
  - The appcast and DMGs must be served from a public HTTPS host. The repository is public since 2026-12-04, so its GitHub Releases can be that host; see the progress log.
- **macOS checks:** stages 4–6 run in `ci.yml`'s `macos` job, `scripts/verify.sh --job macos` on an `xcode-27` runner, for every pull request that changes code:
  - standard runners are free on the public repo. From 2026-11-30 to 2026-12-04, while it was private and macOS minutes cost 10×, these stages ran on Ian's Mac and gated merges as a `local/check` status;
  - `xcode-27` runs macOS 27, which the snapshot references (`macos-27`) need; `macos-latest` (macOS 26) would only render them. Never use the billed `-xlarge` label;
  - `ci-ok` requires `lint` and, for a code change, `macos`;
  - CI runs only on pull requests to `main` (no re-run after a merge), with `concurrency: cancel-in-progress`;
  - `scripts/verify.sh` runs the same checks on Ian's Mac before a push. The unsigned release dry run is local (`scripts/release.sh --unsigned`).
  - Guide: `docs/guides/local-verify.md`.
- **No long-lived cloud credentials:** there is no cloud. Signing secrets are scoped to the `release` environment.

Skeletal `ci.yml` (the real one is `.github/workflows/ci.yml`):

```yaml
name: ci
on:
  pull_request: { branches: [main] }
  workflow_dispatch:
concurrency: { group: ci-${{ github.event.pull_request.number || github.ref }}, cancel-in-progress: true }
jobs:
  changes: # ubuntu: does the pull request change code? (a manual or dispatched run: yes)
    runs-on: ubuntu-latest
  lint: # ubuntu: gitleaks, SwiftLint, docs, sprites, sounds, contrast, perf logic, appcast, Semgrep
    runs-on: ubuntu-latest
  macos: # core tests, unsigned build, snapshot + UI smoke tests, bridge contract, status line wrapper
    needs: [changes]
    if: needs.changes.outputs.code == 'true'
    runs-on: xcode-27
    # newest released Xcode → brew install xcodegen → scripts/verify.sh --job macos
  ci-ok: # the one required check (ruleset "main: ci-ok required"): keep the name
    if: always()
    needs: [changes, lint, macos]
    runs-on: ubuntu-latest
    # green when lint passed and, if the PR changes code, macos passed
```
(Third-party actions are pinned by commit SHA.)

**Rollback:**
- **Bad release:** publish `vX.Y.Z+1` that reverts the change; Sparkle never downgrades automatically. The previous DMG stays on GitHub Releases for manual reinstall.
- **Bad Enhanced Mode change:** users run Disable or `kaisha-bridge uninstall`, which restores from backup.

## 16. Testing Strategy

| Layer | Scope | Tools | Coverage target |
|---|---|---|---|
| Unit (KaishaCore) | Parsers (registry, agents, hooks, status line, transcripts), ActivityClassifier, StateEngine precedence and freshness, DeskAllocator, UsageEngine and PriceTable math, Redactor, Frame codec | Swift Testing (parameterized, table-driven) | ≥ 80% Core |
| Security-critical unit | SettingsMerger, EnhancedModeInstaller (install, uninstall, idempotence, invalid JSON, symlink, managed policy), IngestServer (peer uid, caps, allow-list), bridge stdout-empty contract | Swift Testing + golden files | ≥ 90% |
| Integration | Bridge → socket → StateEngine end to end; wrapper script preserves the original status line output byte for byte; `gh` stubbed via a fake binary on `PATH` | XCTest + temp dirs (`KAISHA_CLAUDE_ROOT`, `KAISHA_HOME` overrides — tests never touch the real `~/.claude`) | Every flow in §9.2 |
| Snapshot | Time card (three states), prompt-cache line, onboarding pages, the office (all states, full house) and the waiting room, light/dark; the hover card, menu and widgets render in the Debug gallery (`KAISHA_DEBUG_GALLERY`) | `AppTests/SnapshotSupport.swift` (in-repo) | The views listed |
| UI smoke | App launches, menu bar item exists, panel opens and closes, simulator timeline renders | XCUITest | Critical paths |
| Accuracy | Scripted 50-transition timeline vs. expected activity, zero-config and Enhanced | `Packages/KaishaCore/Tests/KaishaCoreTests/AccuracyTests.swift` | ≥ 95% / ≥ 85% |
| Performance | 16 synthetic sessions × 50 events/s for 10 min: CPU, RSS, dropped critical events = 0; bridge p95 | `scripts/perf/audit.py` | Budgets in §7 |
| Security | SAST (Semgrep), secrets (gitleaks), dependencies (Dependabot), fuzzing of IPC frames, transcript lines and settings shapes (incl. JSONC, 10 MB files). DAST and IaC are N/A. | Swift Testing fuzz loops | Every release |

- **Test data:** `scripts/capture-fixtures.sh` records real payloads from Ian's machine (registry, `claude agents --json`, hook stdin, status line stdin, transcript slices) and redacts paths, names, commands and content before saving them to `Fixtures/`. Re-capture on each Claude Code minor version; contract tests fail loudly on new or removed fields.
- **Manual:** dogfood daily; a release checklist covers notarization and Gatekeeper on a clean macOS user account.

## 17. Observability & SRE

- **Logging:** `os.Logger(subsystem: "com.ianmapa.kaisha", category: ingest|state|usage|installer|focus|ui|widget)`, structured messages with privacy annotations. View with `log stream --predicate 'subsystem == "com.ianmapa.kaisha"'`.
- **Metrics (local, Diagnostics window):**
  - Golden signals per source: last success, error count, latency (e.g. bridge round-trip, `agents` poll duration), and event rate.
  - Business metrics: needs-you count, time-to-notice histogram, sessions per day, daily-use counter.
- **Tracing:** `OSSignposter` intervals for ingest → state → render, viewable in Instruments.
- **SLOs (local):**
  - 99% of state transitions rendered within 2 s (Enhanced) / 5 s (zero-config).
  - 0 dropped critical events.
  - Crash-free sessions ≥ 99.5%.
  - The error budget is reviewed at each release.
- **Alerting / on-call:** none — best-effort personal software. Crash reports come via Apple's crash reporter (the user shares them); opt-in Sentry is considered for v2.
- **Runbooks (top 3):**
  1. **Sessions don't appear:**
     - Check Diagnostics → Registry; confirm `~/.claude/sessions` exists and any `CLAUDE_CONFIG_DIR` root is added.
     - Run `claude agents --json`.
     - Check the Claude Code version and re-capture fixtures if the schema changed.
  2. **Claude Code status line is blank after Enhanced Mode:**
     - Run `~/.kaisha/bin/kaisha-statusline.sh < sample.json` to reproduce.
     - Run `kaisha-bridge doctor`.
     - Disable Enhanced Mode, or restore from `~/Library/Application Support/Kaisha/backups/`.
  3. **High CPU:**
     - Check Diagnostics for event rates.
     - Lower the panel fps or scale; pause animations.
     - Check for a transcript rescan loop (cursor inode mismatch).
     - Capture an Instruments trace.

## 18. Tooling & Plugins

### Developer tooling

| Tool | Version | Purpose |
|---|---|---|
| Xcode | 27.2 | Build, sign, Instruments |
| Swift | 6.4 | Toolchain (includes `swift format`) |
| XcodeGen | 2.46.0 | Generate `Kaisha.xcodeproj` from `project.yml` |
| SwiftLint | 0.65.1 | Lint |
| swift-format | bundled | Formatting (`.swift-format`) |
| pre-commit | 4.7.0 | Git hooks: gitleaks, swift format, SwiftLint, docs and sprite checks, the commit-message check (`scripts/commit-msg-check.sh`) |
| gitleaks | 8.30.1 | Secrets scan |
| Semgrep CE | 1.185.0 | SAST |
| create-dmg | 1.3.0 | DMG packaging |
| Sparkle | 2.10.1 | Updates (the appcast is signed by `scripts/release/appcast.py`) |
| swift-argument-parser | 1.8.2 | Bridge CLI |
| `AppTests/SnapshotSupport.swift` | in-repo | Snapshot tests (no third-party library) |
| Aseprite | latest | Sprite cleanup and export (art) |

All CLI tools are installed via `Brewfile` (`brew bundle`). SPM dependencies are pinned with `exact:` versions and `Package.resolved` is committed.

### MCP servers (Claude Code)

| MCP Server | Justification |
|---|---|
| `github` | PR, issue and repo operations during the ship-it flow |
| `XcodeBuildMCP` (2.7.1) | Build, test, run and read logs of the macOS app and widget from Claude Code |
| `filesystem` | Built-in tools suffice; no extra server |
| Database / Sentry | N/A in v1 (no database, no Sentry) |

### Claude Code project setup
- **`CLAUDE.md`:** what Kaisha is; key commands (`scripts/bootstrap.sh`, `xcodegen generate`, `swift test --package-path Packages/KaishaCore`, `xcodebuild … test`); architecture map; security boundaries (bridge stdout contract, installer rules, never touch the real `~/.claude` in tests); art pipeline; gotchas (macOS 15 App Group prompts, CI cost).
- **Commands** (`.claude/commands/`):
  - `/simulate <timeline>` — run the office simulator.
  - `/capture-fixtures` — record and redact payloads.
  - `/release-check` — run the pre-release checklist.
- **Subagents** (`.claude/agents/`):
  - `security-reviewer` — reviews the installer, IPC, redaction and focus code against §13.
  - `swift-test-writer` — writes Swift Testing tests from fixtures.
  - `sprite-integrator` — validates sprite names, sizes and palette against the art spec, and wires `AnimationCatalog`.
- **Hooks:** a `PostToolUse` hook on `Edit|Write` of `*.swift` runs `swift format --in-place` so formatting never drifts.
- **`.claude/settings.json`:** allow `xcodegen`, `xcodebuild`, `swift build/test/format`, `swiftlint`, `git` (non-destructive), `gh pr`; deny `rm -rf`, `sudo`, piping `curl` into a shell, and reading `~/.claude/sessions/*.key`.
- **Global `/build` skill** (`~/.claude/commands/build.md`) reads this PRD and `docs/implementation-plan.md` to drive phased implementation.

## 19. Risks & Mitigations

| Risk | Likelihood | Impact | Mitigation | Owner |
|---|---|---|---|---|
| Undocumented `~/.claude/sessions` format changes | High | Medium | Tolerant decoding; documented `claude agents --json` as fallback; fixture contract tests per Claude Code release; Diagnostics health | Ian |
| Hook or status line semantics change | Medium | High | Version detection; integration tests; one-click Disable; wrapper always falls back to the original status line | Ian |
| Enhanced Mode breaks the user's Claude Code setup | Low | High | Diff + consent, backups, atomic writes, golden tests, uninstall CLI that survives app deletion | Ian |
| Hook overhead slows Claude Code | Medium | Medium | Native bridge with a 150 ms hard budget; p95 ≤ 25 ms perf test; option to subscribe to fewer events | Ian |
| Plan limits only available via the status line | High | Low | "As of" staleness; never call undocumented OAuth usage endpoints or read Claude credentials (ADR-0004) | Ian |
| WidgetKit reload budget delays widget updates | High | Low | Panel and menu are primary; widget shows "as of"; throttled reloads | Ian |
| Isometric art takes long or looks inconsistent | High | Medium | Placeholder-first; art-agnostic `AnimationCatalog`; palette swaps cut the frame count; prompt guide + `check-sprites.sh` | Ian |
| Trademark ("Claude") | Medium | High (for sales) | Brand is Kaisha; nominative "for Claude Code" only; no Anthropic marks in art or icon | Ian |
| macOS 15+ App Group / Apple Events prompts confuse users | Medium | Medium | Team-ID-prefixed group; lazy, explained permission requests; onboarding copy | Ian |
| Click-to-focus unreliable across terminals | Medium | Low | Tiered focusers; graceful fallback (copy session id) | Ian |
| Undocumented desktop deep-link route changes | Medium | Low | Validate `hostSessionId` against `^local_[A-Za-z0-9-]{1,64}$`; fall back to activating Claude.app; re-check the route on each Claude desktop update | Ian |
| Platform competition (Anthropic or editor extensions ship similar views) | Medium | High (for sales) | Differentiate on a native ambient widget, usage + PR in one place, Japanese office charm, multi-agent adapters (v2) | Ian |
| macOS CI cost | Low | Low | The repo is public, so standard runners are free; the macOS job runs only for code changes, on a standard label (`xcode-27`, never `-xlarge`); no CI re-run after a merge; cancel-in-progress; local performance tests | Ian |

## 20. Roadmap & Milestones

### v0 — Foundation (Weeks 1–3, ~20 hrs)
**Scope:**
- Repo hygiene: Brewfile, pre-commit, SwiftLint, swift-format, PR template, Dependabot.
- XcodeGen project (App, Widget stub, Bridge stub, `KaishaCore` package) and CI (`lint`, `core-tests`, `app-build`).
- `MenuBarExtra` with a badge.
- RegistryWatcher + liveness, AgentsPoller, and a v0 StateEngine (`thinking`, `needsPermission`, `needsAnswer`, `idle`, `error`, `arriving` / `leaving`) plus DeskAllocator.
- Floating `NSPanel` with a placeholder isometric office (12 desks) and colored placeholder salarymen with bubbles; session list in the menu.
- Spikes:
  - **S1** `claude://` deep link to a session
  - **S2** hook `~` expansion, `async`, empty-stdout no-op, bridge latency
  - **S3** status line wrapper fidelity
  - **S4** IDE sessions in the registry
  - **S5** App Group with the dev signing identity on macOS 15+

**Exit criteria:** A user can launch Kaisha and, within 3 seconds, see every live local Claude Code session at its own desk with a correct busy / waiting / idle state, and the menu bar shows how many need them. *(The skill's "logged-in user" template does not apply — Kaisha has no accounts.)*
**Effort:** ~20 h.

### v1 — Core Features (Weeks 4–8, ~40 hrs)
**Scope:**
- FR-3 to FR-30: transcript tailer and UsageEngine; Enhanced Mode (bridge, installer, uninstall, IngestServer, status line wrapper).
- Full activity map with placeholder animations; PRWatcher.
- Time card and expense slip; hover card; click-to-focus and right-click menu; alerts.
- Widget (small, medium, large); Settings; Diagnostics; simulator; redaction; accessibility basics.

**Exit criteria:** The end-to-end primary journey works on Ian's Mac in daily use: an agent asks for permission → Kaisha shows it within 1 s (Enhanced) → one click focuses that session; plan limits, tokens/cost and PR status are visible.
**Effort:** ~40 h.

### v1.1 — Polish (Weeks 9–11, ~15 hrs)
**Scope:**
- Integrate Ian's final art (atlases, palette-swap shader, `check-sprites.sh`).
- Onboarding, sounds, day/night skyline.
- Daily office report export (CSV / Markdown), launch at login.
- VoiceOver and Reduce Motion audit; performance audit against the §7 budgets.
- Snapshot and E2E suites complete.
- Developer ID signing, notarized DMG and Sparkle beta channel.

**Exit criteria:** Kaisha is stable, tested, and usable daily without frustration, installed from a notarized DMG with auto-updates.
**Effort:** ~15 h.

### v2 — Scale / Open source (Future, ~80 hrs)
**Scope:**
- Open-source licenses (MIT, CC BY 4.0, trademarks, third-party notices), a privacy statement, a public repository, a landing page, Homebrew cask. Donations later, optional (ADR-0006).
- Japanese localization.
- Kōhai subagent sprites; skins and sprite packs; global hotkey.
- `SessionSource` adapters for other coding agents; cloud sessions if an official API exists.
- Approve/deny from Kaisha (after a dedicated security review).
- Opt-in multi-Mac team office (CloudKit); opt-in crash reporting.

**Exit criteria:** Kaisha is free and open source in a public repository, installs from a notarized DMG or Homebrew with auto-updates, and has a support policy and a privacy statement.
**Effort:** ~80 h.

## 21. Open Questions

| # | Question | Options considered | Decide by |
|---|---|---|---|
| 1 | ~~Can `claude://` open a specific Code-tab session?~~ **Answered 2026-11-16:** yes, via `claude://code/continue?session=<hostSessionId>` (Ian confirmed it opened the exact session) | Deep link / activate app only / Accessibility-API window match | Done |
| 2 | ~~Do command hooks expand `~`, support `async`, and is empty stdout a guaranteed no-op for `PermissionRequest` / `PreToolUse`?~~ **Answered 2026-11-16:** yes. `~` expands; `"async": true` hooks fired for SessionStart, UserPromptSubmit, PreToolUse, PermissionRequest, PostToolUse, Stop and SessionEnd in a live sandbox session; the permission prompt behaved normally. Bridge spawn p95 4.6 ms. | Absolute paths; `async: true`; restrict to observational events if unsure | 2026-12-07 (Spike S2) |
| 3 | Do IDE-extension sessions register in `~/.claude/sessions`? | Free support / separate adapter / out of scope | 2026-12-07 (Spike S4) |
| 4 | Bundle ID and domain: `com.ianmapa.kaisha` vs. a purchased product domain | Personal reverse-DNS / product domain / GitHub Pages | 2027-01-15 (before signing) |
| 5 | ~~Pricing for v2~~ **Answered 2026-11-28:** free and open source, no license activation; donations maybe later (ADR-0006) | One-time $19–29 / subscription / Setapp / free | Done |
| 6 | Apple Developer Program enrollment timing ($99/yr) | Before v1.1 / at v2 | 2027-01-15 |
| 7 | Other coding agents in v2? | Claude Code only / adapters for Codex CLI, Gemini CLI | v2 kickoff |
| 8 | Art timeline (Ian via Claude Design + image tools) | Art-complete before v1.1 / ship v1.1 with partial art | 2027-01-05 |
| 9 | ~~When to make the repository public~~ **Answered 2026-12-04:** now, with its history as is (the full-history secrets scan was clean) | After the full-history secrets scan / at the first signed release | Done |

## 22. Appendices

**Glossary**
- **Kaisha (会社):** "company"; the product.
- **Bucho (部長):** department head — you; your desk sits at the front of the office.
- **Hanko (判子):** personal seal used to approve documents. Waiting for the hanko = waiting for your permission.
- **Ringi-sho (稟議書):** a circulating approval document. Here it is the PR in the review tray.
- **Inemuri (居眠り):** dozing at work; long-idle sessions.
- **Ojigi (お辞儀):** bow; a turn finished.
- **Kōhai (後輩):** junior colleague; subagents (v2).
- **Enhanced Mode:** opt-in hooks + status line wrapper.
- **Claude root:** a Claude Code config dir (`~/.claude` or `CLAUDE_CONFIG_DIR`).
- **Bridge:** the `kaisha-bridge` helper.
- **Needs you:** `needsPermission` ∪ `needsAnswer`.

**ADR index**
- `docs/adr/0001-native-swift-spritekit.md` — native Swift/SwiftUI/SpriteKit over Tauri or Electron.
- `docs/adr/0002-tiered-data-sources-and-bridge.md` — zero-config tier plus opt-in Enhanced Mode; a command-hook bridge over a Unix socket instead of HTTP hooks.
- `docs/adr/0003-direct-distribution-no-sandbox.md` — notarized DMG + Sparkle; no App Store.
- `docs/adr/0004-no-undocumented-usage-api.md` — plan limits only from the status line; never read Claude credentials.
- `docs/adr/0005-close-background-sessions.md` — Close Session stops background sessions with the documented `claude stop`, on confirmation only; interactive sessions are never signalled.
- `docs/adr/0006-free-and-open-source.md` — free and open source: MIT code, CC BY 4.0 art and docs, the name and icon reserved; no licensing or payments.

**References**
- Claude Code hooks: https://code.claude.com/docs/en/hooks.md
- Status line: https://code.claude.com/docs/en/statusline.md
- Monitoring / OpenTelemetry: https://code.claude.com/docs/en/monitoring-usage.md
- Costs and `/usage`: https://code.claude.com/docs/en/costs.md
- Sessions and transcripts: https://code.claude.com/docs/en/sessions.md
- Agent view (`claude agents`): https://code.claude.com/docs/en/agent-view.md
- Agent SDK sessions: https://code.claude.com/docs/en/agent-sdk/sessions.md
- Art & prompt guide: `docs/art/prompt-guide.md`
- Implementation plan: `docs/implementation-plan.md`
