# Progress Log

## 2026-11-16 — PRD and repo
- **What:** Created the private repo `denismapa/kaisha`. Wrote the PRD (v0.1), implementation plan, art prompt guide, ADRs 0001–0004, compliance roadmap, CLAUDE.md, and README.
- **Decisions:**
  - Product name and theme:
    - Brand "Kaisha" (avoids the Claude trademark); Japanese salaryman office in isometric pixel art.
    - Surfaces: menu bar + floating SpriteKit panel + WidgetKit widget.
  - Platform and distribution:
    - Native Swift 6 / SwiftUI / SpriteKit, macOS 15+.
    - Notarized DMG + Sparkle; no App Store; built for personal use now, sellable later.
  - Data and integration:
    - Zero-config data from `~/.claude/sessions/*.json` + `claude agents --json` + transcripts.
    - Opt-in Enhanced Mode via a command-hook bridge over a Unix socket.
    - Plan limits only from the status line `rate_limits`.
  - Art: placeholder first; Ian produces the final art with Claude Design and image tools using `docs/art/prompt-guide.md`.
- **Findings:**
  - Claude Code 2.1.325 keeps a live registry in `~/.claude/sessions/<pid>.json`. `status` is `busy`/`idle`; `entrypoint` is `cli`/`claude-desktop`.
  - `claude agents --json` works (6 sessions listed) and costs ~0.1 s CPU per call.
  - The Claude desktop app registers the `claude://` URL scheme; session deep-linking is unverified (Spike S1).
  - Transcript assistant records carry `message.usage` with input/output/cache tokens.
- **Next:** Run `/build` → Phase 0 (tooling, XcodeGen project, KaishaCore, registry + agents sources, placeholder office, spikes S1–S5).

## 2026-11-16 — Phase 0: Foundation
- **What:** Phase 0 built on `feat/phase-0-foundation`.
  - Tooling: Brewfile, SwiftLint/swift-format configs, and local pre-commit hooks (gitleaks, format, lint, and a commit-message check that rejects AI-attribution text).
  - Agent tooling: project subagents and commands, plus a format-on-edit hook.
  - `KaishaCore` (Swift 6, 51 tests):
    - Tolerant registry and `claude agents` decoders.
    - FSEvents registry watcher with PID-reuse-safe liveness (`procStart` vs kernel start time).
    - Adaptive agents poller: 10 s normally, 2 s while someone needs you.
    - State reducer with precedence, freshness and transient states (arriving, done, leaving, napping).
    - Stable desk allocation and a pipeline actor.
  - App: menu bar badge and session list; always-on-top non-activating office panel (1×/2×/3×); placeholder isometric office with two desk islands, the bucho's desk at the head, walking salarymen, name tags and bubbles; empty state; minimal widget plus App Group snapshot; bridge stub.
  - CI workflow (lint on Linux; core tests and app build on macOS, path-filtered), Dependabot, CODEOWNERS.
- **Exit criteria — met (verified 2026-11-16, Claude Code 2.1.325):**
  - The Debug build, launched against the real read-only `~/.claude`, showed all 7 live sessions at their own desks within **0.33 s**.
  - States matched `claude agents --json` exactly: 5 idle, 1 busy shown as thinking, 1 blocked background job shown as needs-you.
  - The menu bar badge showed `1`.
  - Evidence comes from a Debug offscreen render (`KAISHA_DEBUG_RENDER`) and `debug-state.json`. The shell lacks Screen Recording permission, so `screencapture` can't capture the window.
- **Measurements:** CPU 4–6% with the panel visible at 30 fps (7 sessions); RSS 97–179 MB (budget: < 150 MB).
- **Spikes:**
  - **S2 (partial):** `kaisha-bridge hook` spawn plus stdin drain takes **p50 4.0 ms / p95 4.6 ms** (budget p95 ≤ 25 ms). It always exits 0 with empty stdout. The live-hook items are under "Needs Ian".
  - **S3 (done):** `Bridge/kaisha-statusline.sh` wrapping Ian's real status line produced **byte-identical output**. It adds p50 10.4 ms / p95 ~9 ms (budget ≤ 30 ms). The bridge input file descriptor is opened before backgrounding, to avoid a race with the cleanup trap.
  - **S5 (partial):**
    - The signed Debug app (team-prefixed App Group) wrote `snapshot.json` to `~/Library/Group Containers/<TEAM>.com.ianmapa.kaisha/` within 0.6 s of launch, with no blocking prompt.
    - macOS blocks other processes (the shell) from reading that container, which is the expected macOS 15+ protection.
    - Whether the widget renders on the desktop needs Ian (below).
- **Bugs found and fixed:** a test-override root (`KAISHA_CLAUDE_ROOT`) still ran `claude agents` against the real `~/.claude`, because only non-default root ids got `CLAUDE_CONFIG_DIR`. Every root other than the standard `~/.claude` now gets it; regression tests added.
- **Observations for Phase 1:**
  - **Stale blocked jobs:** a background job blocked since ~2026-11-11 counts as needs-you. Consider de-emphasizing blocked background sessions older than 24 h.
  - **PR links in transcripts:** they contain a `pr-link` record type, a possible zero-config PR source for FR-12 (verify the schema).
  - **Art facing:** in the desk-island layout, requesters face the bucho's desk toward the SE, so the art guide now asks for `stand_hanko_request` drawn facing SW and mirrored in code.
  - **Memory:** RSS peaked at 179 MB at 2× scale, above the 150 MB budget. Profile shape-node counts and switch to texture atlases (Phase 1.1) before the performance audit.

### Needs Ian
1. **S1 — `claude://` deep link:**
   - Run `open "claude://"` in Terminal and note what the Claude app does.
   - If you can find a session link (e.g. a "Copy link" option in the desktop app), share its format so click-to-focus can open the exact session.
   - Until then Kaisha only activates the Claude app.
2. **S2 — live hooks (do this in a throwaway folder, not your real settings):**
   1. `mkdir -p /tmp/hooktest/.claude`
   2. Create `/tmp/hooktest/.claude/settings.json` with a `PreToolUse` and a `PermissionRequest` command hook running `~/.kaisha/bin/kaisha-bridge hook`. Put a copy of the bridge there first, from `Kaisha.app/Contents/Helpers`.
   3. Start `claude` in `/tmp/hooktest` and ask it to edit a file.
   4. Confirm the hook runs (no "command not found", so `~` expanded) and the permission prompt still appears normally (empty output is a no-op).
   5. Check `/hooks` for any `async` option.
3. **S4 — IDE sessions:** start a Claude Code session from the VS Code extension, then check `ls ~/.claude/sessions` and `claude agents --json` for it.
4. **S5 — widget:**
   1. Run Kaisha from Xcode (scheme `Kaisha`).
   2. Right-click the desktop, choose Edit Widgets, and add "Kaisha Office".
   3. Confirm it shows the needs-you count and an "as of" time, and that no "Kaisha would like to access data from other apps" prompt appears.

## 2026-11-16 — Spike follow-ups (with Ian)
- **S1 (done):**
  - **How I found it:** Claude.app's bundled code has a `claude://code/...` handler. `claude://code/continue?session=<id>` accepts ids matching `^local_[A-Za-z0-9-]{1,64}$`, and every desktop session's registry file carries exactly such an id as `hostSessionId`.
  - **Result:** Ian ran `open "claude://code/continue?session=<a desktop session's hostSessionId>"`, and the app opened **exactly that session**. FR-23 now uses this for desktop sessions, with app activation as the fallback.
  - **Other routes seen:** `claude://code/needs-input` (the "Sessions Waiting for You" view) and `claude://code/session_<bridgeId>` (bridge sessions).
  - **Caveat:** these routes are undocumented. That's logged as a PRD risk, with validation and a fallback.
- **S2 (docs answered; live check deferred to Phase 1):**
  - Hook `command` strings run via `sh -c`, so `~` expands.
  - **`"async": true`** hooks run in the background, and Claude Code ignores their output. ADR-0002 and PRD §12.4 now install every Kaisha hook as async, so Kaisha can't block or influence a session at all. The "bridge never prints" contract stays as defense in depth.
  - For a synchronous `PreToolUse` hook, exit 0 with no output is documented as no decision, which keeps the normal permission flow.
  - The sandbox (`scratchpad/kaisha-hooktest`) and probe (`~/.kaisha/bin/kaisha-hook-probe.sh`, logging to `~/.kaisha/spike/hooks.log`) stay staged for the Phase 1 confirmation step.
- **S4 (deferred to Phase 1):** the VS Code extension (2.1.317) is installed, but no IDE session has run yet. The check is now a Phase 1 plan step.
- **S5 (done):**
  - Ian added the small and medium "Kaisha Office" widgets. Both render the App Group snapshot ("1 needs you", 1:52 PM) with **no permission prompt**.
  - **Fix shipped with these notes:** the medium widget listed desks in seat order, so the session that needed Ian (a break-room/background job) wasn't visible. The snapshot now lists needs-you sessions first, includes break-room sessions, and carries readable activity labels. Those rows get a red seal. Two tests added, and older snapshots still decode.
- **Needs Ian (Phase 0 list):** S1 and S5 resolved; S2 and S4 moved into the Phase 1 plan.
- **S2 (done, live, later the same evening):** Ian ran the sandbox session (`claude --permission-mode default`, "create hello.txt containing hi", approved, `/exit`).
  - **Events:** with `"async": true` command hooks pointing at `~/.kaisha/bin/…`, the probe logged SessionStart → UserPromptSubmit → PreToolUse(Write) → PermissionRequest(Write) → PostToolUse(Write) → Stop → SessionEnd. Each was logged within the same second as the action.
  - **Behavior:** `~` expanded, the permission prompt waited for Ian's approval (about 3 s), and `hello.txt` was written normally.
  - **Not seen:** `Notification(permission_prompt)` fires only after about 6 s without input, and Ian approved sooner. Consistent with the docs.
  - **Takeaway:** zero-config polling (every 10 s) can miss a short permission wait entirely, while the hook reported it instantly. This is the core argument for Enhanced Mode in Phase 1.
- **Reopen fix:** relaunching Kaisha (`open`, Finder, Spotlight) now brings back a closed office panel (`applicationShouldHandleReopen`). Shipped in PR #3.

## 2026-11-16 — Merge rule: CI must pass before merge
- **What:** CI now runs on every PR. A new `ci-ok` aggregate job is green only when every job that ran passed; the macOS job still runs only for code changes. The rule is written into CLAUDE.md ("Merge rule") and the PR template.
- **Why:** the Phase 0 PR was merged while its first CI run was still pending, and `main` went red. GitHub's Free plan can't enforce required checks on private repos (API returns 403), so the rule is procedural until the repo is on GitHub Pro; then `ci-ok` becomes a required status check.

## 2026-11-16 — Phase 1 · A: Transcripts & usage
- **Built (KaishaCore):**
  - `TranscriptRecord` decodes only type, timestamp, branch, sidechain flag, model, `message.id` + `requestId`, usage (with the 5-minute/1-hour cache-write split) and tool-use/tool-result ids. Text, tool inputs and results are never decoded.
  - `TranscriptReader` reads complete lines from a byte offset. It leaves a partial last line for later and skips lines over 8 MB. A rotated or truncated file restarts at 0 but keeps its dedup keys.
  - `TranscriptTailer` (actor, utility priority):
    - **Discovery:** every 60 s, finds transcripts under each root's `projects/` modified within 8 days, including `subagents/` files (counted toward the parent session as sidechain usage).
    - **Live sessions:** reads the last 256 KB of each live transcript first, for branch, model and the in-flight tool.
    - **Backlog:** ingests the rest newest-first under a 2 MB/s budget measured by elapsed time.
  - `PriceTable` plus a bundled `App/Resources/PriceTable.json` (first-party list prices, both cache-write TTLs, fast-mode multiplier). A user copy in Application Support overrides it. Lookup tolerates date suffixes and provider ids, and never lets an unknown model borrow a sibling's price; unknown models count tokens only.
  - `UsageLedger` / `UsageEngine` keep per-(root, local day, model) totals (400-day retention), per-session totals (status line cost wins later) and the today/7-day/per-model summary. The ledger and cursors are written together, ledger first. If one of the two files is missing, the engine rescans the window instead of double counting.
  - **Pipeline:** transcript info refines a busy session's activity (`coding`/`running`/`reading`/`delegating`/`needsAnswer`, for at most 10 min). `OfficeSnapshot` now carries usage, and each session carries branch, model and usage.
- **Tests:** 86 passing (33 new): parsing incl. hostile lines, reader edge cases (partial, long, oversized, rotation), tailer (dedup, restart, subagents, budget, window, real-shaped fixture), price math, ledger aggregates/days/retention/round-trip, engine persistence and resync, reducer refinement and tool mapping.
- **Measured on Ian's Mac:**
  - Live sessions show their model and tokens within the first second.
  - The 8-day window held ~1.05 GB of transcripts, so the first full scan takes ~9 min at the PRD's 2 MB/s cap. Later launches resume from cursors.
  - CPU during the first scan is ~5–11%.
- **Found and fixed while verifying live:**
  1. Unread files reported size 0, so backlog and newest-first ordering were wrong. Size and date now come from discovery.
  2. Utility-QoS sleeps stretched ticks, so the scan ran at ~0.8 MB/s. The budget is now time-based.
  3. 512 raw dedup keys per file made `cursors.json` ~4 MB. Keys are now 64-bit FNV hashes, capped at 128 per file (live data showed a response's repeated records are always adjacent, and no response repeats across files).
- **Fixture capture:** `scripts/capture-fixtures.sh` now keeps the usage `cache_creation` TTL breakdown and `speed`.
- **Live cross-check (after the first full scan):** Kaisha's totals matched an independent recomputation of the raw transcripts exactly, for today and for the last 7 days. Shipped in PR #5.

## 2026-11-16 — Phase 1 · B: Enhanced Mode
- **IPC (KaishaCore/IPC):**
  - `Frame`: 4-byte big-endian length, ≤ 256 KB.
  - `IngestEnvelope`: v1, validated version, kind and payload.
  - `UnixSocketServer`: `~/.kaisha/run/ingest.sock`. The directory must be ours and is forced to `0700`; the socket is bound under `umask 077`. Every peer's uid is checked with `getpeereid`. One frame per connection, read with a 250 ms timeout; nothing is ever written back.
  - `IngestQueue`: bounded at 10,000. The oldest non-critical events are dropped first; PermissionRequest, Notification and Stop are never dropped.
  - `UnixSocketClient`: a one-shot sender with a deadline and no SIGPIPE.
- **Data minimization:** `PayloadMinimizer` runs inside the bridge, so only allow-listed fields ever cross the socket. Tool inputs shrink to path/command/url/pattern/subagent type (each ≤ 2 KB). Prompts, file contents, tool responses, messages and free-text errors are dropped. Oversized payloads (e.g. a 3 MB `Write`) still fit one frame, so a big write's permission request is never lost.
- **Bridge:**
  - `hook` and `statusline` forward minimized frames within 150 ms (hard stop at 140 ms), never print and always exit 0. `doctor` (`--json`) and `uninstall` share the in-app code.
  - **Contract test** (`scripts/test-bridge-contract.sh`, now in CI): empty stdout and exit 0 for all 21 fixtures plus empty, garbage, binary and 9 MB input, with and without a listener. 42 frames delivered with no fixture secret on the socket. Slowest run 23–27 ms including process start.
  - **Wrapper test** (`scripts/test-statusline-wrapper.sh`, in CI): byte-identical output and exit code with the bridge present, with it missing, and with no original command.
- **Installer:**
  - `SettingsMerger` is order-preserving (`OrderedJSON`, strict — JSONC is refused). It adds one async command hook per FR-9 event (matcher `*` on tool events) and wraps the status line, owning only entries under `~/.kaisha/bin/`. Golden files cover: empty, existing hooks, status line with padding, idempotence and the round trip, plus refusals.
  - `EnhancedModeInstaller` order: back up (`backups/settings.<UTC>.json`, newest 20), install the binaries atomically, write via `rename` keeping permissions (new files `0600`), re-parse, restore on failure.
  - It refuses symlinks that leave `$HOME` (in-home links are followed and preserved), non-regular files, invalid JSON, and managed policies with `allowManagedHooksOnly`/`disableAllHooks`.
  - **Uninstall** restores the original status line object. Without saved state, it falls back to the wrapper's command file.
- **State engine:**
  - Every hook event maps per PRD §9.4. Fixture tests cover permission, question, tool with redacted target, subagent count, compaction, Stop → bow → idle, StopFailure(rate_limit), SessionEnd and early hooks.
  - Hooks win while fresh (120 s), and needs-you is never hidden. A tier-0 reading more than 3 s newer that contradicts the hook clears it (a denied prompt, an Esc'd turn).
  - The status line feeds plan limits (persisted in `limits.json`), session cost (overrides the estimate), context % and model name. Agents polling relaxes to 30 s while hooks flow.
- **Redactor:** basename for files, program name for commands (skips `VAR=x`, `sudo`, `env`…), host only for URLs, the MCP server name, nothing for search patterns. `full` shows home-abbreviated paths and clamped commands; `off` shows nothing. Control characters are stripped.
- **UI:** Settings gains an Enhanced Mode tab. It explains what changes, shows the exact `settings.json` diff, and has Enable (prominent) / Disable / Repair, the backup link (reveal in Finder), last hook and status line times, and the restart note.
  - Reviewed via a new Debug gallery renderer (`KAISHA_DEBUG_GALLERY=dir` renders SwiftUI surfaces offscreen, light and dark) against an isolated sandbox.
  - Isolated runs (`KAISHA_HOME` set) now write the widget snapshot under `KAISHA_HOME`, never to the real App Group.
- **End to end (Core test):** registry session → real socket → `PermissionRequest` → snapshot shows `needsPermission(Write)` in milliseconds (the test takes 9 ms). A status line frame then shows 63% of the 5-hour limit.
- **Tests:** 145 passing.
- **Needs Ian:**
  1. **S4 — IDE sessions:** start a Claude Code session from the VS Code extension, then run `ls ~/.claude/sessions` and `claude agents --json | head -40` and paste me the new entry's `entrypoint` and `kind`. Kaisha will show it either way; this tells us whether click-to-focus can target VS Code.
  2. **Enable Enhanced Mode (when you're ready to dogfood):**
     1. Kaisha → Settings… → Enhanced Mode.
     2. Read the diff and click **Enable Enhanced Mode**.
     3. Restart your running sessions.
     4. To undo: click **Disable**, or run `~/.kaisha/bin/kaisha-bridge uninstall`.

## 2026-11-16 — Phase 1 · C: Waiting on PR
- **`PRWatcher` (actor):**
  - **PR number:** the status line's `pr` seeds it when Enhanced Mode is on (no lookup). Otherwise `gh pr list --head <branch> --state open` runs in the session's folder, retried every 5 min while nothing is found.
  - **Refresh:** while the session is idle, `gh pr view <n> --json …statusCheckRollup,reviewDecision` runs every 60 s, with at most one `gh` call per 10 s overall.
  - **Mapping:** CI from CheckRuns (`status`/`conclusion`) and status contexts (`state`); review from `reviewDecision`, with the status line's `review_state` as a fallback.
  - **Merged or closed:** a merge clears the PR and the session bows. Closed just clears it.
  - **Failures:** a missing `gh` disables PR features and reports `ghMissing` in health. An unauthenticated `gh` backs off for 10 min. Other failures (not a repo, no remote) are normal and silent.
  - Branch names that could read as flags (`-…`), default branches and odd characters are never passed to `gh` (argv only, never a shell). Kaisha never reads GitHub tokens.
- **State:** an idle or napping session with an open PR shows `waitingOnPR`. Its label carries the badge ("· CI failing", "· changes requested", "· approved, CI passing"…), and `PRStatus.needsAttention` flags failing CI or requested changes for alerts (section E).
- **Office:** the ringi-sho bubble shows "PR ✓" (green), "PR ✗" (red), "PR .." (amber) or red for changes requested. Fixed while verifying: salarymen redrew only when the activity *kind* changed, so a CI update on the same PR never showed. The scene now keys redraws on PR CI/attention and the helper count.
- **Tests:** 155 passing (10 new). Uses a fake `gh` on PATH with an explicit path, so tests never run the real one. Covers lookup → view, the 10 s global cap, idle-only 60 s refresh, merge, status line seeding, missing and unauthenticated `gh`, unsafe branches, CI rollup mapping and the waiting/merge/bow transitions.
- **Live check (real sessions, read-only `gh`):** a real session showed "Waiting on PR #5 · approved, CI passing", and the office rendered a green "PR ✓". The ingest socket is live at `~/.kaisha/run/ingest.sock` (directory `0700`, socket `0600`), and nothing is sent to it until Enhanced Mode is enabled.

## 2026-11-16 — Phase 1 · D: Usage UI
- **Models in Core** (`Presentation/UsagePresentation.swift`), so the formatting is unit-tested:
  - **`TimeCard`:** 5-hour and weekly bars, warning at 80% and critical at 95%, reset countdowns ("resets in 2h 14m", or a weekday and time in the user's own 12/24-hour style), "as of HH:mm" when older than 15 min, and "reset" once a window has passed.
  - **Time card states:** Enhanced Mode off (call to action) or waiting for the first reading.
  - **`ExpenseSlip`:** today, 7 days, the top 4 models and live sessions by cost, with "API-equivalent estimate" plus "still counting" and unpriced-model notes. Money is `$12.34` or `<$0.01`; tokens are `312M`; model names are "Opus 5.5" / "Haiku 4.5".
- **`LimitThresholds`:** 80% and 95% fire at most once per limit window (keyed by reset time); jumping past both announces only 95. State persists (`limit-alerts.json`).
- **App:**
  - `TimeCardView` and `ExpenseSlipView` sit in the menu bar dropdown. Glyph + color for warning/critical (never color alone); VoiceOver labels per bar.
  - Settings → General gains "Notify at 80% and 95% of plan limits" (off by default). Notification permission is requested only when it's turned on.
  - The time card knows whether Enhanced Mode is installed (`Store.enhancedModeInstalled`, refreshed after Enable/Disable).
- **Deviation from the plan:** "snapshot tests" are model snapshot tests in Core plus a light/dark visual review through the Debug gallery. There's no app UI test target yet, and macOS CI minutes are costly. Image snapshots stay a Phase 1.1 item ("Complete snapshot + XCUITest smoke suites").
- **Tests:** 164 passing (9 new).
- **Live check:** the menu showed today's and the last 7 days' cost by model (Fable 5.2, Opus 5.5, Haiku 5.5) and by session, plus the time card's Enhanced Mode call to action (limits need the status line).

## 2026-11-16 — Phase 1 · E: Office & interaction
- **`AnimationCatalog` (Core):** every activity maps to its art-spec clip: name, SW/NE facing, frame count, 10 fps, loop or once (bow), place (desk, bucho, copier, filing, shredder, time clock, elevator) and overlay (alert, question, thinking, Zzz, sweat, clock, PR CI badge, ×N helpers).
  - A test parses `docs/art/prompt-guide.md` and checks that every clip's frame names match the spec's file list exactly. Art and code can't drift apart.
  - `SpriteLibrary` plays `Characters` atlas frames when present (nearest-neighbor, feet anchor (16, 4), hanko request mirrored to face the bucho). Otherwise the placeholder figure plays the same clip, so final art needs no code changes.
- **Office:**
  - Placeholder props: filing cabinet, copier (scan light sweeps while in use), shredder (paper strips fall while compacting) and a time clock under the wall clock.
  - Sessions walk to their clip's place, queue in staggered spots, and face NE at props. Idle salarymen sip tea; waiting-on-PR ones check their watch.
  - Reduce Motion stills every loop, bob and walk. Bubbles stop bobbing too (they didn't before). The 30 fps cap and pause-when-occluded already existed.
- **Interaction (invisible SwiftUI hotspot layer over the SpriteKit scene):**
  - Hover shows the session card (FR-22): name, entrypoint, `~` project, branch, activity + redacted target + time in state, model, context %, tokens, cost, PR + badge.
  - Click focuses the session.
  - Right-click: Focus, Open PR (https only), Reveal Project in Finder, Copy Session ID, Rename Label… (local alias on the name plate), Pin/Unpin Desk (by session name, honored by `DeskAllocator` preferred desks; other new sessions avoid pinned desks while any desk is free).
  - VoiceOver: each desk is a button labeled "<name>, <activity>, <elapsed>" (never paths or targets), with Show details / Copy session ID actions.
  - Keyboard: clicking the office makes the non-activating panel key; arrows move between desks, Return focuses, Space toggles the card, Esc hides it.
- **Click to focus:**
  - `FocusRouter` (Core, tested with a fake process tree) picks a route:
    - desktop → `claude://code/continue?session=<hostSessionId>` (validated `^local_…`);
    - tmux → pane by pid ancestry, then `select-window` / `select-pane` / `switch-client`, all argv, then the terminal hosting the tmux client is raised;
    - Terminal.app / iTerm2 → tab by TTY;
    - other terminals → activate the owning app;
    - else → unavailable.
  - The tab is selected by an AppleScript handler with the TTY passed as an `NSAppleEventDescriptor` parameter (no script building). On failure: a toast, with the session id copied.
  - `hostSessionId` is now decoded from the registry, validated.
- **Alerts:**
  - The desk lamp, bubble and badge update immediately (already the case).
  - `AlertCenter` adds three opt-ins, all off by default: a needs-you notification after a 3 s debounce with a **Focus** action (withdrawn if it's resolved first), a sound, and a notification when a session's PR has failing CI or requested changes (once per PR state).
  - What's already waiting at launch doesn't alert.
- **Tests:** 175 passing (catalog vs. art spec, focus routing, host id validation, pinned desks, the real process table).
- **Not verified here (by design):** clicking a real session sends Apple Events to Ian's terminals or opens the desktop app, so the live click check is Ian's (dogfood). The deep link itself was confirmed in Spike S1.
- **CI found a real ingest bug while merging E:**
  - **What failed:** the flood test failed on the slower CI runner. Under load the server closed connections unread when all 16 reader slots were busy, so a critical `PermissionRequest` could be dropped before its priority was known.
  - **Root causes:**
    1. On macOS a full Unix-socket listen backlog makes `connect()` fail with `ECONNREFUSED` (not `EAGAIN`), so the client never retried.
    2. Retrying `connect()` on the same descriptor fails (its state after a failed connect is unspecified).
  - **Fixes:**
    - The server waits up to 500 ms for a reader instead of dropping, and listens with `SOMAXCONN`.
    - The client retries `EAGAIN`/`ECONNREFUSED` on a fresh socket each time, within its deadline. `ENOENT` (no socket file) still means "Kaisha isn't running" and gives up at once.
    - A new regression test fills a real listen backlog, then accepts after 100 ms, and requires the frame to get through.
  - CI green after the fix; merged as PR #9.

## 2026-11-16 — Phase 1 · F: Widget
- **Snapshot (schema 1, backward compatible):**
  - Each desk gains `sessionId`, for tap-to-focus.
  - New `usage` block: 5-hour and weekly %, reset times, limits time, today's cost and tokens.
  - **Privacy fix:** desks now carry a *target-free* activity label. Hooks can put a file or program name in the full label, and the widget must never show targets (PRD §13.5). A test asserts that no path or target text reaches the snapshot.
- **Writer:** debounced 2 s (coalesces bursts). Timelines reload when the needs-you count changes, at most once per 60 s; otherwise the widget's own 15-minute timeline applies. Isolated runs write under `KAISHA_HOME`.
- **Widget views** (`Widget/Provider.swift`, `WidgetStyle.swift`, `OfficeWidgetViews.swift`):
  - **Small:** needs-you count + 3 mini desks; tapping opens the first session that needs you, else the office.
  - **Medium:** 6 desks with activity + needs-you badge + 5-hour/weekly bars.
  - **Large:** a 3-column grid of up to 12 state-tinted desk tiles with time in state, plus the time card and today's cost.
  - Every desk is a `kaisha://focus` link. "as of HH:mm" on every size. Without plan limits it says "Plan limits need Enhanced Mode". Placeholder content for the widget gallery.
- **`kaisha://` URLs** (`KaishaURL`, Core, tested): `focus?session=<id>` (validated id; unknown or ended sessions just open the office), `open`, `settings/enhanced|general` (allow-listed tabs, opens Settings on that tab). Anything else is ignored and logged without the URL.
- **Review:** the widget views also build into the app so the Debug gallery renders all three sizes from live data (light/dark). In the app-hosted render, `Link` text uses the system link color; WidgetKit doesn't apply that tint.
- **Tests:** 179 passing (URL parsing and round trip, widget snapshot extras).

## 2026-11-16 — Phase 1 · G: Settings, diagnostics, simulator, exit check
- **Settings → General:**
  - Panel: scale, always on top, opacity (0.4–1), click-through.
  - Office: nap threshold (5–120 min) and tool details (hidden / redacted / full), both applied live to the pipeline.
  - Launch at login (`SMAppService`), all four alert opt-ins, and Claude roots / CLI path (read-only).
- **Diagnostics window** (menu → Diagnostics…):
  - Per-source health with last success/error and plain hints: registry, agents CLI, transcripts with backlog, hooks, status line, `gh` (missing → `brew install gh`, signed out → `gh auth login`).
  - A time-to-notice histogram, from the bridge's `sentAt` to the office (< 100 ms … ≥ 2 s).
  - The last 200 events, metadata only: source, event, tool, 8-character session prefix.
  - **Copy diagnostics:** a report with counts, versions and health; a test asserts it has no names, paths or targets.
- **Office simulator (FR-30):**
  - `SimulatorTimeline` (Core) replays `Simulator/all-states.json` (12 desks rotating through all 16 states every 8 s) and `busy-morning.json` (a 60-second story: arrivals, a permission walk to the bucho, a question, CI failing then passing, a merge bow, compaction, a rate limit, a departure).
  - Debug builds start it from `KAISHA_SIMULATOR_TIMELINE` (the `/simulate` contract), or from the menu's Simulator row (any build with ⌥ held).
  - While simulating, nothing reaches the widget and no alerts fire.
  - Render check: with `KAISHA_DEBUG_REDUCE_MOTION=1` every place and overlay showed correctly — bucho queue, copier, filing cabinet, Zzz, ?, PR ✓/✗, ×3, !!.
  - Found while checking: the debug renderer debounced and never fired under the simulator's 0.5 s updates; it now throttles. With the display asleep SpriteKit draws no frames, so walks only progress on screen. That's expected; the override exists for offscreen checks.
- **Accuracy (PRD §3):**
  - A scripted 50-transition day (`Fixtures/accuracy/timeline.json`) is replayed through the real reducer. Each source behaves as it does live: registry ~0.3 s, `claude agents` every 10 s (2 s while needs-you), transcript tool_use ~1 s, hooks ~50 ms. Approving a permission fires no hook.
  - **Zero-config:** 50/50 transitions correct within 12 s (busy/idle/needs-you level); strict time-weighted 98.1%.
  - **Enhanced:** 50/50 within 3 s (exact activity); strict time-weighted 98.5%.
  - Thresholds asserted: ≥ 85% and ≥ 95%. The budget for Enhanced is 3 s, not 1 s: approving a prompt fires no hook, so the office returns to "running" on the next fast agents poll (~2 s).
  - **Location:** the test lives with the Core tests (`AccuracyTests.swift`) rather than a separate `Tests/Accuracy` target, so CI runs it with no extra target.
- **Exit-criteria check (`scripts/e2e-check.sh`, isolated `KAISHA_HOME`/`KAISHA_CLAUDE_ROOT`, real built app and bridge, fake live `sleep` session, fake `gh`):**
  1. The session takes a desk.
  2. A `PermissionRequest` piped through `kaisha-bridge hook` shows as needs-you **108 ms** after the call (budget 1 s). Bridge stdout empty, exit 0.
  3. The status line gives 5-hour 63% / weekly 21.5%. Transcript tokens 1,429,798 exactly match the fixture, and the session cost $1.2345 comes from the status line.
  4. The fake `gh` gives the PR: "#42 · CI failing · changes requested".
- **Live, read-only, earlier in Phase 1:**
  - Real sessions seated with models and tokens.
  - Today and 7-day cost matched an independent recomputation exactly.
  - A real PR showed as "Waiting on PR #5 · approved, CI passing".
  - The PRD now states the bridge reads up to 8 MB of stdin and minimizes it into a ≤ 256 KB frame (FR-9).
- **Needs Ian (to close Phase 1 in daily use):**
  1. **Enable Enhanced Mode:** Settings… → Enhanced Mode, review the diff, click Enable, then restart your sessions.
  2. **Dogfood for 3 days:** note anything that looks wrong — Diagnostics → Copy diagnostics gives a safe report.
  3. **Click-to-focus check:** click a Terminal/tmux session and a desktop-app session. The first Terminal click shows macOS's Automation prompt for Terminal; allow it.
  4. **S4:** start a session from the VS Code extension and tell me its `entrypoint` from `claude agents --json`.
  5. **Optional:** turn on the alerts you want (Settings → General → Alerts).

## 2026-11-17 — Docs as HTML
- **What:** every doc is now also a static HTML page in `docs/html/`. Open `docs/html/index.html` for the docs home: a phase progress table read from the plan's checkboxes, plus cards for every doc.
  - **Docs covered:** README, PRD, implementation plan, progress log, compliance roadmap, art prompt guide, art references, design profile, the four ADRs, and the agent guide (`CLAUDE.md`).
  - **Each page has:** a sidebar of all docs, an "On this page" outline, the design-profile palette with automatic dark mode, print styles (no navigation, page-break rules), and heading anchors.
  - **Rendering:** task lists render as ✓ (done), ~ (manual) and empty boxes. Cross-doc `.md` links point at the HTML pages.
  - **Privacy:** pages inline their CSS and load nothing from the network.
- **How:**
  - `scripts/docs/markdown.py` is a small stdlib-only GFM converter (no new dependencies): headings with GitHub ids, nested and ordered lists, task lists, aligned tables, fenced code, blockquotes, rules, inline formatting, links. Raw HTML is escaped.
  - `scripts/docs/build.py` builds the site; `scripts/build-docs.sh` wraps it, and `--check` reports drift.
- **Kept in sync:** a pre-commit hook regenerates `docs/html/` whenever Markdown changes (re-stage if it did). Output has no timestamps, so rebuilding unchanged docs changes nothing. A CI step (converter tests + `--check`) comes in a separate PR: any workflow change triggers the macOS job, and GitHub's macOS runners weren't picking up jobs on 2026-11-17.
- **Verified:**
  - 12 converter unit tests pass.
  - Every page scanned for unconverted Markdown: none.
  - Source vs. HTML counts match: 23/23 PRD tables, 15/15 and 21/21 tables and code blocks in the art guide, and 95 plan checkboxes (6 manual).
  - Visual check in the in-app browser: index, PRD, plan, progress log, and a forced-dark copy of the PRD.
- **Follow-up:**
  - CI's lint job now also runs the converter tests and `scripts/build-docs.sh --check`, so a stale `docs/html/` fails the PR.
  - A Python bytecode cache that slipped into the docs commit is removed. `__pycache__/` is now ignored, and the scripts run with `-B` so they never write one.

## 2026-11-17 — Phase 1.1 · A: Art pipeline
- **What:**
  - **Sprite checker:** `scripts/check-sprites.sh` (stdlib Python under `scripts/sprites/`) validates `App/Resources/Sprites` against the art guide:
    - the palette (32 max) and the palette-swap map against each other, with swap keys at least 8 apart in one channel from every other color;
    - every salaryman frame named in §3.5/§8.4, with complete clips only;
    - PNG-32, 32×48 frames, alpha 0 or 255;
    - feet on row 43 from the top, centered on x = 16 (walk exempt from centering);
    - palette-only colors, and tile/prop/UI names in the other atlases.

    It runs in pre-commit and in CI's lint job (it takes under a second, so it always runs), next to 31 tool tests (`scripts/sprites/test_sprites.py`).
  - **Placeholder frames:** `scripts/sprites/generate_placeholders.py` draws all 62 frames of the 16 clips from the guide's names and the palette's named colors. They're clearly placeholder: each PNG carries a `kaisha-placeholder-generator` text marker. The generator never overwrites a frame without that marker, so final art is safe. `--preview` writes a contact sheet.
  - **Atlas:** the frames live in `App/Resources/Sprites/Characters.atlas/`. Xcode compiles it to `Characters.atlasc`, which `SpriteLibrary` already loads, so the office now plays sprite frames instead of the shape figure.
  - **Palette swap:**
    - `docs/art/kaisha-palette.gpl` is a 32-color starter palette whose first eight slots are the swap keys.
    - `App/Resources/Sprites/palette-swap.json` is the code-owned map: 3 hair, 3 suit and 2 tie keys → 4 hair, 4 suit and 8 tie variants.
    - `PaletteSwap` (Core) decodes and validates the map and picks variants by stable FNV-1a: hair and suit per session, tie per project. `StableHash` is now shared with the transcript cursors.
    - `PaletteSwapShader` (App) is one shared `SKShader`: keys are uniforms, each sprite's targets are attributes, so draws still batch.
  - **Skyline:** the three office windows show a city that follows the local clock.
    - `Skyline` (Core) maps the hour to day/dusk/night, finds the next change DST-safely, and generates a deterministic two-layer city whose lit windows grow from dusk to night.
    - `SkylineArt` (App) paints one crisp texture per window, cut from a continuous panorama so towers line up and the horizon stays level.
    - The scene checks twice a minute, which costs nothing while paused. `KAISHA_DEBUG_SKY=day|dusk|night` pins it for renders.
- **Decisions:**
  - **`.atlas` folders, not `.spriteatlas`:** plain SpriteKit atlas folders take PNGs with no `Contents.json` and compile to the `.atlasc` that `SpriteLibrary` detects. XcodeGen marks them `folder.skatlas`. The art guide §6, PRD §10 and the sprite-integrator agent now say `.atlas`.
  - **New tie colors:** the Phase 1 list included the reserved status red (`#C8372D`) and amber (`#E0A030`), against the style bible. The new 8 (indigo, plum, teal, sakura, wine, bronze, slate, violet) avoid status colors; a tool test enforces it.
  - **Name tags and bubbles sit 10 pt higher** when sprite art is bundled, because a 32×48 frame is taller than the shape figure.
  - **Sky schedule** uses fixed local hours with no location access: dusk 05–07 and 17–19, day 07–17, night 19–05. Dawn uses the dusk window art (the guide has day/dusk/night tiles only).
  - **Office and UI atlases:** the checker already validates them, but wiring them into the scene waits for the final tile footprints. The office layout moves onto the 64×32 tile grid when the art lands.
- **Verified:**
  - Tests: 198 Core tests pass (new: palette swap 6, skyline 5 including DST) and 31 sprite tool tests pass, including PNG filter types 0–4 as Aseprite exports them.
  - `scripts/check-sprites.sh`: 62 frames, 0 problems. Build and lint are clean.
  - **Offscreen renders** (isolated `KAISHA_HOME`/`KAISHA_CLAUDE_ROOT`, `Simulator/all-states.json`): every character plays its sprite from the compiled atlas, crisp at 2×.
  - **Shader on vs. off:** with the shader, sessions show grey or black hair, charcoal or black suits, and plum, wine, sakura or violet ties; without it, everyone is the same navy/indigo.
  - **Skyline:** rendered in all three phases.
- **Needs Ian (final art, the `[MANUAL]` step):**
  1. Open the art guide (`docs/html/art-prompt-guide.html`). Work through §2 (reference workflow), then §3.1 scene concept → §3.2 tileset (incl. `tile_window_left_day/dusk/night`) → §3.3 props → §3.4 salaryman base → §3.5 animations → §3.6 overlays → §3.7 time card → §3.8 icons. Use §4 for the UI screens in Claude Design.
  2. In Aseprite, Palette → Load Palette → `docs/art/kaisha-palette.gpl`. Customize any slot except the eight `swap-*` ones, and keep the names. Paint hair, suit (jacket and trousers) and tie only with the `swap-*` slots.
  3. Export each animation per §6 (File → Export Sprite Sheet → Output: separate files) into `App/Resources/Sprites/Characters.atlas/`, overwriting the placeholder of the same name. Tiles and props go to `App/Resources/Sprites/Office.atlas/`, bubbles/badges/time-card pieces to `App/Resources/Sprites/UI.atlas/`.
  4. Run `scripts/check-sprites.sh` until it prints "Sprites match the art spec." The first line shows how many placeholders remain.
  5. Run the simulator (menu → Simulator → all-states, or `KAISHA_SIMULATOR_TIMELINE=Simulator/all-states.json`) and check every state at 1× and 2×.
  6. Tell me when the characters, tiles/props or icons land. Characters need no code changes. Tiles/props need the scene moved onto the tile grid, and the app/menu bar icons need an asset catalog; I'll wire those.

## 2026-11-17 — Phase 1.1 · B: Onboarding, sounds, office report
- **What:**
  - **Onboarding:** a three-page welcome on first run, reopened from the menu's **Welcome Tour…**.
    1. What Kaisha reads, with real `~`-abbreviated locations from `Paths`, and what it never does.
    2. The Enhanced Mode offer. "Review Enhanced Mode…" opens Settings → Enhanced Mode, which shows the exact diff; nothing is installed from onboarding.
    3. Which permissions macOS may ask for later and when (Automation, Notifications, widget data), plus two preferences: launch at login and office sounds.

    Skip, close and "Open the Office" all mark it done in `<appSupport>/onboarding.json` (0600, versioned so a future revision can show again). Isolated `KAISHA_HOME` runs keep their own state.
  - **Sounds:** `scripts/sounds/synthesize.py` (stdlib) synthesizes two original sounds into `App/Resources/Sounds/`:
    - `hanko.wav`: 0.22 s, a pitch-dropping thump plus a soft paper slap;
    - `chime.wav`: 0.92 s, two descending bell notes.

    `OfficeSounds` (Core) decides the cues: a chime when a session newly needs you, a hanko thump when a permission request is answered (not when the session quits). Each cue plays at most once per 1.5 s, so a burst sounds once, and nothing plays for states already present at launch. Off by default; Settings → General → Alerts has "Office sounds" with preview buttons. This replaces the system "Glass" sound.
  - **Daily office report:** **Export Today's Report…** writes `kaisha-report-YYYY-MM-DD.csv` and `.md` into a folder you pick. It covers sessions, hours per state, tokens and estimated cost.
    - `OfficeTimeLedger` (Core) credits each second to a session's state bucket (working, needs you, waiting on PR, idle, blocked). Gaps over 2 min, such as sleep or Kaisha being closed, aren't counted. It persists to `office-time.json` (0600, 35 days) with names, projects and branches only.
    - `UsageLedger` now also keeps each session's usage per local day (`sessionDays`, 8 days, backward-compatible decoding), so per-session tokens and cost are exact for the day, even for sessions Kaisha never saw. Those appear as "Not observed".
    - The CSV follows RFC 4180, and text cells are guarded against spreadsheet formula injection (`'` prefix). In the Markdown table, `|`, `*`, `_`, backticks, brackets and angle brackets are escaped.
  - Small refactor: `LaunchAtLogin` is shared by Settings and onboarding.
- **Decisions:**
  - Hours per state are observed time, not reconstructed: Kaisha can't know what happened while it was closed, and the report says so. Tokens and cost come from transcripts, so they cover the whole day.
  - The PRD's optional "export to a notes inbox" is left for later. Export writes to a folder you choose, which can be the inbox.
  - No sound for "turn done" or typing: two quiet cues keep the office calm. Sounds are off by default, as before.
- **Verified:**
  - Tests: 15 new Core tests (time ledger, report CSV/Markdown/escaping, per-day usage incl. old-ledger decoding, sound cues and throttling, onboarding state and sources), 213 in total, all passing. 3 sound tests: format, duration, loudness, silent start/end, no DC offset.
  - **Isolated live run** (`KAISHA_HOME`/`KAISHA_CLAUDE_ROOT` temp dirs, a fake `sleep` session, a fixture transcript moved to today, `KAISHA_DEBUG_REPORT`): the exported report shows the session with project `repo`, branch `feature/fixture`, 1,429,798 tokens (matches the fixture exactly) and $0.57. The CSV has ISO 8601 first/last-seen times. `office-time.json` was written.
  - The onboarding pages, menu (new links) and Settings (Office sounds) render correctly in light and dark through the Debug gallery.
  - Both `.wav` files are in the app bundle. An onboarding window that's killed without closing stays pending, as intended.

## 2026-11-17 — Phase 1.1 · C: Performance, accessibility, test suites
- **Performance audit** (`scripts/perf/audit.py`, Release build, isolated `KAISHA_HOME`/`KAISHA_CLAUDE_ROOT`, fake `gh`, no network). Setup:
  - 16 live fake sessions (`sleep` processes with registry entries) get hook events through the real `kaisha-bridge hook` at **50 events/s for 10 minutes**: 29,994 events.
  - Two more zero-config sessions flip their registry status every 8 s.
  - Each PermissionRequest is held 0.5 s.
  - Latency comes from an opt-in trace probe (`KAISHA_PERF_TRACE`: session ids and activity codes only). An event whose sprite never showed counts as a miss (infinite latency).

  | PRD §7 budget | Measured | Budget | Result |
  |---|---|---|---|
  | Hook → sprite (p50/p95/p99) | 9 / 12 / 17 ms (n = 18,758, 0 missed) | 60 / 250 / 500 ms | pass |
  | Registry → sprite | 17 / 22 / 216 ms (n = 148) | 0.4 / 1.5 / 3 s | pass |
  | `kaisha-bridge hook` wall time | 8 / 9 / 13 ms (n = 29,994; 0 non-zero exits, 0 stdout bytes) | 8 / 25 / 60 ms | pass |
  | Status line added latency | 9 / 10 / 11 ms | 10 / 30 / 80 ms | pass (after a fix, below) |
  | Cold launch → first frame | 211, 195, 196 ms | < 1 s | pass |
  | CPU, panel visible (typical office, 2 events/s) | 3.9 % | < 5 % | pass |
  | CPU, panel hidden (1 event/s) | 0.7 % | < 1 % | pass |
  | RSS | 99 MB (stress), 109 MB (typical), 76 MB (hidden), 118 MB (real first scan) | < 150 MB | pass |
  | Needs-you events dropped at 50 events/s | 0 of 4,281 | 0 | pass |

  - **Under the 50 events/s stress the app uses 18.7 % CPU.** The PRD has no budget for this; it's 25× a busy real office.
  - **First live snapshot** arrives 221 / 203 / 203 ms after exec.
  - **Real first scan:** read-only against the real `~/.claude` (914 MB of transcripts from the last 8 days, 121 files): RSS peaks at 118 MB and the scan takes about 5 s of CPU in its first minute. Phase 0 had seen up to 179 MB.
- **Regressions found and fixed:**
  - **Menu bar badge redraws:** about a quarter of main-thread time under load went to `NSStatusItem` replicant redraws, because the badge view read the whole `store.snapshot`. The badge now reads a separate `needsYouCount` that changes only when the count does, at most every 250 ms (leading edge immediate). Stress CPU fell from 37 % to 18.7 %.
  - **Status line wrapper** was just over its 10 ms p50 budget. It now reads the saved command with shell builtins instead of `cat`, saving one fork/exec. It is still byte-identical, and the wrapper test gained a multi-line original command case. p50 10.4 → 8.8 ms.
    - A faster noclobber temp file (7.4 ms) was tried and reverted after the security review: noclobber isn't O_EXCL for FIFOs or symlinks, and with `TMPDIR` unset the name in `/tmp` would be predictable. `mktemp` stays.
  - **Harness fixes**, caught before recording:
    - A busy → idle registry flip correctly shows the 4 s "done" bow first, so the audit accepts it.
    - Visible-CPU and first-frame numbers are only valid with the display awake. While the display slept, the scene paused, and one run's 7.9 % came from the display waking mid-phase. The audit now detects this and reports "not measured".
    - The percentile used round-half-even and read one rank high; 7 tests now cover the audit's logic.
- **Accessibility audit:**
  - **Contrast:** `scripts/a11y/contrast.py` checks every token pairing against WCAG 2.2 AA in pre-commit and CI. Failures found and fixed:
    - muted text in light mode was 4.15:1, now `#6E6357` at 4.9:1;
    - accent text was 4.35:1;
    - warning text was 1.9:1 and done text 2.3:1;
    - white on the dark-mode accent was 3.73:1;
    - the light-mode warning and done fills were under 3:1.

    New tokens: `accentText`, `warningText`, `doneText`, `accentFill`, plus darker light-mode `warning`/`done` fills. The design profile is updated.
  - **Widget:** `.tertiary` text and 8 pt text became `.secondary` at 9 pt.
  - **VoiceOver:**
    - The office hotspots and menu rows read `activity.label`, which can carry a tool target (a file name or command). That broke PRD §13.5 ("VoiceOver labels exclude targets"); they now use `genericLabel`.
    - Widget rows read "<name>, <activity>" instead of the SF Symbol's name.
    - The XCUITest suite asserts the office's accessible labels.
  - **Reduce Transparency:** the panel's opacity setting is now ignored while Reduce Transparency is on (opaque, updating live), and Settings says so. Materials already follow the setting.
  - **Reduce Motion:** already static poses (Phase 1).
  - **Keyboard:** office arrows / Return / Space / Escape (Phase 1). Onboarding and Settings use default (Return) and cancel (Escape) buttons, which the UI test drives.
- **Test suites:**
  - **`KaishaTests` (snapshot):** hosted in the app. Covers the time card (two states), the three onboarding pages and the office scene (all-states timeline, noon sky), each in light and dark.
    - References are per macOS major version in `AppTests/__Snapshots__/macos-<n>/`, recorded with `TEST_RUNNER_KAISHA_RECORD_SNAPSHOTS=1`.
    - Comparison allows 0.5 % of pixels to differ by more than 24/255.
    - On a macOS version without references (e.g. the CI runner) the render is still checked (right size, not blank) and the comparison is skipped with a note.
  - **`KaishaUITests` (XCUITest smoke):**
    - First-run onboarding: driven by keyboard, writes its state, and shows only once.
    - The office: simulated sessions are exposed to VoiceOver as "<name>, <activity>, <elapsed>" buttons.
    - Isolated per launch. Runs in CI. Locally it needs macOS Automation Mode, which asks for an admin password here.
  - CI's macOS job runs both suites; its change filter now includes `AppTests/`, `UITests/` and `Simulator/`.
- **Empty and error states:**
  - Reviewed: office, menu, time card, expense slip, widget, Diagnostics, Enhanced Mode, report export, onboarding.
  - Fixed: the "no Claude data" hint hard-coded `~/.claude` even when a custom root (`CLAUDE_CONFIG_DIR`, `KAISHA_CLAUDE_ROOT`) was the missing one. The menu now names the actual folder, and the office points to Diagnostics.
- **Needs Ian (optional):**
  1. **Live VoiceOver listen-through:** turn on VoiceOver (⌘F5), Tab into the office panel, and move with the arrow keys. Each salaryman should read as "name, activity, time" with no file names or commands.
  2. **Run the UI tests locally:** `sudo automationmodetool enable-automationmode-without-authentication` once, then `xcodebuild -project Kaisha.xcodeproj -scheme Kaisha -destination 'platform=macOS' test -only-testing:KaishaUITests CODE_SIGNING_ALLOWED=NO`.

## 2026-11-17 — Phase 1.1 · D: Release pipeline and Sparkle
- **What:**
  - **`scripts/release.sh`:** a universal (arm64 + x86_64) Release archive, then a DMG (create-dmg 1.3.0 with `--skip-jenkins`, so no AppleScript to Finder; plain `hdiutil` if create-dmg is missing), then a Sparkle appcast entry. It checks the architectures of the app, bridge and widget, and the compiled-in version, `SUFeedURL` and `SUPublicEDKey`. It then verifies the appcast signature against that key.
    - `--unsigned`: a local dry run. The app is unsigned and nothing is notarized; the appcast is signed with a throwaway EdDSA key made for the run (a temp file, never the Keychain).
    - Signed mode (CI): Developer ID signing with `--timestamp`, notarization with `notarytool` (App Store Connect API key) for the app and the DMG, stapling, and `spctl` on the DMG.
  - **`scripts/release/appcast.py`:** builds Sparkle items and feeds, signs them EdDSA (ed25519) through `openssl pkeyutl -rawin` (Sparkle-compatible, so no Sparkle binaries are downloaded), verifies, and derives the public key.
    - Merging into an existing feed is text-based: DOCTYPEs and entities are refused, so no XML parser ever reads a feed that came back from a web host (Semgrep's XXE rule).
    - 6 tests, run in CI and pre-commit.
  - **`.github/workflows/release.yml`:** runs only on `vX.Y.Z` tags or by hand (`workflow_dispatch`).
    - **Tag runs:** the `package` job runs behind the `release` environment (Ian approves; tag rule `v*`). The version comes from the tag, and an input version must match it. Secrets are written only after every third-party tool is installed. The Developer ID `.p12` goes into a temporary runner keychain. The job packages and attaches the DMG and appcast to the GitHub Release, uploading to the release release-please made if it exists, else creating it. All signing material is removed on exit.
    - **Manual runs from a branch:** a `dry-run` job with no environment and no secrets.
    - Checkout doesn't keep credentials.
  - **`.github/workflows/release-please.yml`** (manual dispatch, release-please-action v5.0.0 pinned by SHA): opens the release PR (`CHANGELOG.md` + the version in `project.yml`). When that PR merges, it starts `release.yml` on the new tag via `workflow_dispatch`, since a tag pushed by `GITHUB_TOKEN` can't trigger workflows. Config: `release-please-config.json`, `.release-please-manifest.json`.
  - **Sparkle 2.10.1** (SPM, `exactVersion`):
    - Sparkle and ArgumentParser are pinned to their release-tag commits in `Config/Package.resolved`. I checked them against upstream. XcodeGen's `postGenCommand` (`scripts/pin-packages.sh`) copies the file into every generated project, and CI and release builds pass `-onlyUsePackageVersionsFromResolvedFile`.
    - `Updater` starts Sparkle only when the build has an https `SUFeedURL` and an `SUPublicEDKey`. They come from `KAISHA_APPCAST_URL` / `KAISHA_SPARKLE_PUBLIC_KEY`, empty in dev builds. It never runs in isolated runs (`KAISHA_HOME` or `KAISHA_CLAUDE_ROOT` set).
    - `SUVerifyUpdateBeforeExtraction` is on.
    - Sparkle asks before its first automatic check.
    - Settings → General → Updates: automatic checks, "Get beta updates" (Sparkle's `beta` channel via `allowedChannels`), and Check for Updates….
  - **Helpers stay current after updates:** `EnhancedModeInstaller.refreshHelpers(bundleVersion:)` replaces `~/.kaisha/bin/kaisha-bridge` and `kaisha-statusline.sh` with the app's bundled copies when they differ. Before this, an updated app kept running the old bridge and wrapper. Guards:
    - only while Enhanced Mode is on, and only for helpers that are installed;
    - only from a build newer than the one that last wrote them (`.helpers-version`), so an older copy never downgrades them;
    - only in Release builds (a Debug build must never swap in a work-in-progress bridge);
    - it never touches `settings.json`, and a symlink at the destination is replaced, not followed.

    The app runs it at launch.
- **Security review** (security-reviewer agent; nothing blocking on security):
  - **Fixed:**
    - the helper refresh was dead code: `Store` built the installer without the app bundle;
    - refresh guards (version, Release only, Enhanced Mode on);
    - strict `X.Y.Z` validation, since the old pattern let newlines through into `$GITHUB_ENV`;
    - secrets only on tag runs;
    - checkout no longer keeps credentials;
    - pinned package revisions;
    - https checks for the feed, download and release-notes URLs;
    - the private key must match `KAISHA_SPARKLE_PUBLIC_KEY`;
    - only 32-byte seeds accepted;
    - kept appcast items must be signed and https;
    - temp-key cleanup on errors;
    - a private log of error descriptions;
    - publishing to a release release-please already made.
  - **Also fixed, on the section C branch:** the status line wrapper's faster temp file is reverted to `mktemp` (noclobber isn't O_EXCL for FIFOs or symlinks).
  - **Left as notes:** Homebrew's `xcodegen` and `create-dmg` aren't version-pinned on CI; signed appcast feeds (`SURequireSignedFeed`) can come later.
- **Verified:**
  - **Dry run:** `scripts/release.sh --unsigned` produced:
    - a universal `Kaisha.app` (app and bridge are `x86_64 arm64`, Sparkle.framework embedded);
    - `Kaisha-0.1.0.dmg` (5.9 MB, with `Kaisha.app` and an Applications link);
    - `appcast.xml` with a signed item whose signature verifies against the key compiled into `Info.plist`.
  - Tests: 8 appcast tool tests, and an installer test covering refresh only while on, newer and different; no downgrade; symlinks replaced; `settings.json` untouched; nothing after Disable.
  - Semgrep (`p/default`) is clean on the new files.
- **Decisions:**
  - The appcast must be served from a **public** HTTPS host. This repository is private, so its release assets aren't publicly downloadable. The workflow builds everything and attaches it to a GitHub Release here, and `KAISHA_APPCAST_URL` / `KAISHA_DOWNLOAD_BASE` point wherever Ian decides to host. The upload step to that host gets added once it's chosen.
  - release-please runs by hand, not on every push to `main`, so CI on `main` never depends on Actions being allowed to open PRs.
- **Needs Ian:**
  1. **Apple Developer Program + certificates** (the plan's first manual signing step):
     1. Enroll at https://developer.apple.com/programs/enroll/ (Individual) and wait for approval.
     2. Xcode → Settings → Accounts → your team → **Manage Certificates…** → **+** → **Developer ID Application**.
     3. Keychain Access → My Certificates → "Developer ID Application: … (TEAMID)" → right-click → **Export…** → `.p12` with a strong password. Then run `base64 -i DeveloperID.p12 | pbcopy` and delete the `.p12`.
     4. https://appstoreconnect.apple.com/access/integrations/api → **Team Keys** → **+** → name "Kaisha notarization", access **Developer** → **Generate** → download `AuthKey_<ID>.p8` (one-time). Note the **Key ID** and the **Issuer ID** at the top. Then run `base64 -i AuthKey_<ID>.p8 | pbcopy`.
  2. **Sparkle keys** (the second manual signing step):
     1. Download `Sparkle-2.10.1.tar.xz` from https://github.com/sparkle-project/Sparkle/releases/tag/2.10.1 and extract it.
     2. Run `./bin/generate_keys`. The private key goes to your login Keychain; it prints the public key. Save that as the `KAISHA_SPARKLE_PUBLIC_KEY` variable below.
     3. Run `./bin/generate_keys -x sparkle_private_key.txt`, copy the file's contents into the GitHub secret below, then delete the file. Never rotate this key casually: installed copies only accept updates signed by it.
  3. **GitHub** (github.com/denismapa/kaisha → Settings):
     - **Environments → New environment `release`:** Required reviewers = you; Deployment branches and tags = Selected, add only the tag rule `v*`. Manual dry runs from `main` don't use the environment or any secret.
       - Environment **secrets**: `DEVELOPER_ID_P12_BASE64`, `DEVELOPER_ID_P12_PASSWORD`, `NOTARY_KEY_P8_BASE64`, `NOTARY_KEY_ID`, `NOTARY_ISSUER_ID`, `SPARKLE_ED_PRIVATE_KEY`.
       - Environment **variables**: `DEVELOPMENT_TEAM` (your Team ID), `KAISHA_SPARKLE_PUBLIC_KEY`, `KAISHA_APPCAST_URL`, `KAISHA_DOWNLOAD_BASE` (both `https://`).
     - **Pick the public host** for `appcast.xml` and the DMGs. One option: a small public repo `denismapa/kaisha-releases` with GitHub Pages; `KAISHA_APPCAST_URL` = `https://denismapa.github.io/kaisha-releases/appcast.xml`. Tell me which and I'll add the upload step.
     - **Actions → General → Workflow permissions:** tick "Allow GitHub Actions to create and approve pull requests" (for release-please).
  4. **First release:** Actions → **release-please** → Run workflow. Review and merge its PR, approve the `release` run, then check the GitHub Release (DMG + `appcast.xml`).
  5. **Clean-account install** (the plan's third manual step):
     1. System Settings → Users & Groups → **Add User…** (Standard), then log in to it.
     2. Open the DMG, drag Kaisha to Applications and launch it. Expect only the normal "downloaded from the internet" prompt.
     3. `spctl -a -vv /Applications/Kaisha.app` → "source=Notarized Developer ID". Then check the menu bar icon, onboarding, the widget in the gallery, and that there's no App Group prompt.
     4. With Claude Code installed there: Settings → Enhanced Mode → Enable, start a session (the office reacts live), then Disable. `~/.claude/settings.json` should match the backup.
     5. Quit and delete `/Applications/Kaisha.app`, `~/Library/Application Support/Kaisha` and `~/.kaisha`. Nothing of Kaisha should remain in `~/.claude/settings.json`.
     6. After a second release, Settings → Updates → **Check for Updates…** should install it. Then delete the test user.

## 2026-11-17 — Phase 1.1 · Verification
- **`main` after the last section merge (bf6bea7):**
  - The loop's build, lint and test commands all exit 0 (214 Core tests).
  - `main`'s own CI run is green: lint, macOS build, Core tests, snapshot and XCUITest suites, bridge contract, status line wrapper.
  - The section PRs all merged with a green `ci-ok` on their head commit: A #14, B #15, C #18, D #19. The docs PRs #16 and #17 (Midjourney guide) did too.
- **Live read-only run** (the Debug build from `main`; real `~/.claude` read-only; isolated `KAISHA_HOME`; fake `gh`, no network):
  - The office showed all 8 live sessions at desks as sprite frames from the compiled atlas, with palette-swapped hair, suits and ties (sessions in one repo share a tie) and the day skyline. Needs-answer and thinking bubbles showed on the right sessions.
  - First-run onboarding opened for the fresh home; its pages rendered in the Debug gallery, light and dark.
  - Today's office report exported as CSV and Markdown.
  - Kaisha wrote only into the isolated `KAISHA_HOME`: `cursors.json`, `desks.json`, `office-time.json`, `snapshot.json`, `usage-ledger.json` and `debug-state.json`. Updates stayed off (isolated run). The first frame arrived as in the audit.
- **Performance:** every PRD §7 budget is met; the numbers are in the "Phase 1.1 · C" entry above, from the 16 sessions × 50 events/s × 10 min audit plus the typical, hidden and real-data runs.
- **Release:** `scripts/release.sh --unsigned` produced a universal app, a DMG and a verified appcast entry ("Phase 1.1 · D").
- **Needs Ian**, all in one place:
  1. Final art, with prompts in `docs/art/prompt-guide.md` or the Midjourney guide `docs/art/midjourney-guide.html` (steps in "Phase 1.1 · A").
  2. Developer ID, the App Store Connect API key, the Sparkle keys, the `release` environment, the public appcast host, then the first release and the clean-account install ("Phase 1.1 · D").
  3. Optional: a live VoiceOver listen-through, and running the UI tests locally with Automation Mode ("Phase 1.1 · C").
  4. From Phase 1: enable Enhanced Mode and dogfood for 3 days, the click-to-focus check, and S4 (the VS Code session entrypoint).

## 2026-11-23 — GitHub account renamed to ramenstack
- **What:** Ian's GitHub account `denismapa` is now `ramenstack`, so the repo is `ramenstack/kaisha`. `.github/CODEOWNERS` and the PRD's repo row and CODEOWNERS rule now name `@ramenstack`.
- **Why:** GitHub redirects old repo URLs but does not rewrite CODEOWNERS, so `@denismapa` no longer matched anyone and review requests stopped.
- **Next:** if the appcast goes on GitHub Pages ("Phase 1.1 · D"), the host is `ramenstack/kaisha-releases` and `KAISHA_APPCAST_URL` = `https://ramenstack.github.io/kaisha-releases/appcast.xml`; Pages URLs do not redirect from the old name.

## 2026-11-26 — Close Session for background sessions
- **What:** Ian asked for a way to close a session. The trigger: a background agent (`claude --bg`) had been `blocked` since 2026-11-11, sitting at a desk with a "?" bubble and counting toward the needs-you badge, with no window to close it from. **Close Session…** now stops a background session with the documented `claude stop <id>`:
  - **Where:** the office right-click menu, the menu bar row's context menu, and a VoiceOver action, shown only for background sessions with a valid short id.
  - **Confirmation:** an alert names the session and the exact command and says how to reopen it (`claude attach <id>` / `claude --resume`). Return doesn't pick the destructive button. Failures get an alert, because the office may be hidden.
  - **Core:** `SessionCloser` builds `["stop", <id>]` (argv only; id `^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$`) and runs it against the session's own Claude root, reusing the poller's `CLAUDE_CONFIG_DIR` rule. `SessionPipeline.closeSession(id:confirmed:)` rebuilds the command from its own state and runs it only if it still matches what was confirmed. It then logs "stop ok/failed" to Diagnostics and triggers an early `claude agents` poll, so the salaryman leaves within seconds. The simulator never runs it.
  - **Also:** a background session's card now reads "Background" (it read "Terminal" when its first sighting was a registry file). Clicking one copies `claude attach <id>` instead of failing to focus.
- **Decisions:**
  - Only background sessions. `claude stop` is the documented, conversation-keeping way to end them. Interactive sessions have no documented stop command, and signalling their processes risks the wrong process or lost work, so Kaisha never touches them (ADR-0005).
  - The PRD's v1 non-goal now excludes only approving prompts, sending messages and stopping interactive sessions. Added FR-31; FR-24's menu lists Close Session.
- **Security review** (security-reviewer agent): no high findings.
  - **Fixed:**
    - **Medium:** the PRD's security sections still said "read-only". Added TB8 and STRIDE Flow F, and reworded §13.4 and ASVS V4.
    - **Lows:**
      - The command must still match what was confirmed.
      - The short id is cleared when `claude agents` stops listing the session, and duplicate ids are refused.
      - A registry file can't flip `kind` away from `claude agents`.
      - `ProcessRunner` sends SIGKILL 2 s after a timeout's SIGTERM.
      - OSC and C1 controls are stripped from the error line.
      - Cancel is the default button with the initial focus.
      - An in-flight guard stops a second confirm from running stop twice.
      - The pipeline test asserts it found the fake CLI.
      - Finished background sessions aren't offered Close.
  - **Kept:** a background session's Focus still copies `claude attach <id>`, matching FR-23's "session id copied" on any focus failure.
- **Verified:**
  - Core: 231 tests green (17 new: id validator table, which sessions get a command, finished and leaving sessions, the stale id cleared, registry vs agents `kind`, error-line cleaning, `stop` against the session's root with and without `CLAUDE_CONFIG_DIR`, exit codes, timeout, guards, SIGKILL after the grace period, and an end-to-end pipeline run where only the background session is stopped, a changed command is refused, and the session then leaves). Every test uses a fake `claude`, never the real CLI.
  - App builds with no warnings; lint clean.
  - Live read-only run (new Debug build, real `~/.claude` read-only, isolated `KAISHA_HOME`, fake `gh`): a stuck background agent showed as "Background", and the Terminal and Desktop sessions were unchanged. Nothing was stopped.
  - Local snapshot suite: the same 4 pixel diffs on a clean `main` worktree (office 3.69%, time card 3.85% / 0.75% / 0.83%), so they predate this change; local macOS rendering has drifted since the baselines were recorded. CI is the gate.
- **Needs Ian:** right-click the "?" background salaryman → **Close Session…** → **Close Session** to stop it (relaunch the Debug build first; the running copy is older). That run is also the first real `claude stop` from Kaisha; tell me if the alert shows an error.

## 2026-11-27 — Enhanced Mode wouldn't turn on; expense slip guide; Almanac docs; work tracking
- **What:** Ian couldn't turn Enhanced Mode on.
  - **Cause:** the Settings `TabView` is bound to `SettingsRouter.tab`, but only the General tab had a tag (since #10). An untagged tab can't be selected through the binding, so clicking **Enhanced Mode** stayed on General and the Enable button was unreachable. Onboarding's **Review Enhanced Mode…** and `kaisha://settings/enhanced` also opened Settings with `showSettingsWindow:`, which macOS 14+ ignores for a SwiftUI `Settings` scene, and the time card's **Enable Enhanced Mode…** opened the General tab.
  - **Ruled out:** Ian's `settings.json` is strict JSON with a command status line and well-formed hooks, and there's no managed policy. The real installer, run on a copy of it in a temp sandbox, previewed (+157 / −1 lines), installed, validated and backed up cleanly. Nothing touched the real `~/.claude`.
  - **Fix:**
    - The Enhanced Mode tab is tagged.
    - `SettingsRouter.open(_:)` is now the one way to open Settings: it picks the tab, activates the app and calls SwiftUI's `openSettings`, which the always-visible menu bar label hands to the router. Onboarding, the `kaisha://` handler, the time card link and the menu's **Settings…** all use it.
    - If the change preview fails, the screen now says why (a **Problem** pill with the reason) instead of leaving a silently disabled button. Install and preview failures are logged with private details.
  - **Tests:** two new XCUITests. One goes onboarding → **Review Enhanced Mode…** → **Enable Enhanced Mode** → **On**, writing only to the test's temp `KAISHA_CLAUDE_ROOT`. The other opens `kaisha://settings/enhanced`. They run in CI; Automation Mode is off on this Mac.
  - **CI took four rounds** (merged as #23, `b2f6cb2`):
    1. On the runner, nothing had handed over `openSettings` yet, so the old selector opened nothing. `SettingsRouter` now falls back to the app menu's **Settings…** item.
    2. The always-on-top office panel covered the welcome window, so **Review Enhanced Mode…** was never hittable. That test now hides the panel.
    3. The temp-root guard matched `label`, but macOS static text carries its string in `value`. It now matches either.
- **Docs:**
  - **Expense slip guide** (`docs/guides/expense-slip.md`): where it is, and how cost is calculated, covering the transcript fields, dedup, the price formula, local-day and 7-day windows, the status line override, a worked example, display rules and price overrides.
  - **Enhanced Mode guide** (`docs/guides/enhanced-mode.md`): turning it on, and a symptom → fix table for every problem message.
  - The README and the docs home highlight both guides.
  - **Almanac:** the HTML docs now use Ian's Almanac design system. `scripts/docs/almanac.css` is a verbatim copy of its `docs.css` (the tokens match the live system), and `style.css` maps the converter's output to Almanac components: sidebar TOC, numeral masthead on the index, inverse badge and meta stack under each H1, ink-bar H2s, al-code blocks with **Copy command**, checklist boxes, Note callouts and the end mark. The Midjourney guide embeds the same CSS. The converter and its tests are unchanged.
- **Menu bar → session window** (asked for mid-task): each row in the menu's session list is now a full-width button, highlighted on hover, that goes to the session's window. It's the same `OfficeInteraction.focus` as clicking a salaryman: a Terminal/iTerm2 tab, a tmux pane, or the Claude desktop app, and for a background session it copies `claude attach <id>`. The row's right-click menu gains **Go to Session**. Focus feedback ("…copied", "brought the terminal forward") now also shows in the menu, because the office panel may be hidden. No UI test: simulated sessions have fake terminals, so a click would send Apple Events on the CI runner. The isolated Debug gallery render shows the new rows.
- **Work tracking:** the phases and tasks are also on Ian's Jira board (five epics, one per phase plus "Needs Ian", and 45 tasks with their PR links), reached through an Atlassian MCP connector. Since 2026-12-03 the connector lives in Ian's own Claude Code config, not in the repo.
- **Security review** (security-reviewer agent):
  - **Fixed, Medium (blocking):** now that `kaisha://settings/enhanced` really opens the Enhanced Mode pane in front, Return could have enabled it from a link (Enable was the default button). Enable and Repair now need a pointer click. A UI test opens the link, presses Return and Enter, and asserts nothing was written.
  - **Fixed, Medium:** issue-tracker content is untrusted data. CLAUDE.md now says nothing local goes into the tracker, writes need Ian's OK each time, and no tracker tools are allow-listed.
  - **Fixed, Lows:**
    - `kaisha://settings` links within 2 s of the last one are ignored.
    - On-screen errors no longer show raw paths or NSError text; the raw error goes to the private log.
    - The focuser logs only the route kind publicly.
    - A background row's tooltip says clicking copies its attach command.
    - The Enable UI test checks it targets its temp root before clicking.
  - **Kept:** the docs fetch Almanac's Google Fonts, as the design system specifies, so a page view sends the reader's IP to Google. Self-hosting the fonts is the alternative if that matters.
- **Verified:**
  - Core: 231 tests green.
  - The app, unit tests and UI tests build. Lint is clean, and `build-docs.sh --check` passes.
  - All 17 doc pages have no horizontal scroll at 390 px or 1280 px, in Paper and Night. The focus ring is a 2 px `line-strong` outline. No hex colours, radii or shadows outside `almanac.css`.
  - Local snapshot suite: the same pixel drift as on 2026-11-26 on a clean `main` (time card 3.85% / 0.75% / 0.83%), so this change adds no new diff. CI is the gate.
- **Needs Ian:**
  1. Relaunch the new Debug build. Then **Settings… → Enhanced Mode → Enable Enhanced Mode**, and restart running sessions.
  2. ~~Authorize Jira~~ Done; the board is filled.

## 2026-11-27 — "Enhanced Mode doesn't work": the running build was old; rebuild script and docs map
- **What:** Ian reported Enhanced Mode still didn't work after #23 merged.
  - **Cause:** his Debug build in Xcode's DerivedData was from 2026-11-26, before the fix, and nothing had rebuilt it. Kaisha wasn't running, and nothing was installed: no Kaisha hooks in `settings.json` and no `enhanced-mode.json`.
  - **Fixed on his Mac:** rebuilt from `main` (`57cce0c`, signed with his team, into Xcode's usual DerivedData folder) and relaunched it. `kaisha://settings/enhanced` then opened the **Enhanced Mode** window. Enabling it stays Ian's click. The scratch test builds were unregistered from LaunchServices so `kaisha://` links reach his app.
- **New:**
  - `scripts/rebuild-and-run.sh` pulls `main`, regenerates the project, builds Debug the way ⌘R does, quits the running Kaisha and opens the new build (`--no-pull`, `--no-relaunch`). It refuses to pull on another branch, and builds unsigned (with a note) when `Config/Local.xcconfig` is missing.
  - `docs/guides/rebuild-and-run.md` covers the script, the Xcode route, how to tell you're on the new build, and a troubleshooting table.
  - The Enhanced Mode guide now opens with a pointer to it.
- **Docs organization:**
  - `docs/README.md` maps the folder: what lives where, which paths are fixed (`implementation-plan.md` and `progress-log.md` are read by `/build` and other skills; `docs/art/` and `docs/adr/` by the sprite tools and code), and how to add a doc.
  - The README's Docs table is grouped the way the HTML site is (Guides, Product, Delivery, Design, Decisions, Engineering), and the README gained a "Getting updates" step.
  - The docs site lists the map under Overview and the rebuild guide first among the guides.
  - No files moved: every doc already sat in the folder its kind belongs to, and the fixed paths can't move without breaking tools.
- **Verified:**
  - The script's full run on `main`: pulled, built in about 7 s (incremental), quit the running copy and opened the new build. `--help`, `--no-relaunch` and a bad option (exit 2) also checked.
  - `build-docs.sh --check` passes.
- **Needs Ian:** in the Settings window that's open, click **Enable Enhanced Mode**, then restart running Claude Code sessions.

## 2026-11-27 — Waiting room (待合室) for sessions quiet 12 h+
- **What:** Ian asked that sessions idle for the last 12 hours leave their desks for a waiting room. FR-32.
  - **Rule** (`WaitingRoom`): a session waits once it has been quiet for the threshold. Quiet means idle, napping, or idle with an open PR. The default threshold is 12 h; Settings offers 1–72 h, or off. Needs-you, working, error and rate-limited sessions never wait.
  - **Quiet clock** (`SessionState.idleStartedAt`, set by the reducer): starts at the registry's own `statusUpdatedAt` when the registry says idle, so a session already quiet for 14 h waits right after Kaisha launches. Without that time, or with a time in the future, it starts when Kaisha first saw the session idle. Any activity clears it. The nap logic is unchanged.
  - **Pipeline:** waiting sessions are left out of desk assignment, and their desk record stays, so they usually get their old desk back. The 1-second tick republishes when anyone crosses the threshold, because that changes nothing in the reducer. `OfficeSnapshot` gains `waitingRoom` (longest-quiet first) and `atWork`; `allSessions` still lists everyone, so focus, alerts, usage and the report keep working.
  - **Office:** a session going to the waiting room walks to the elevator and fades out. A "待合室 · N waiting" sign, bottom right, is invisible while no one waits, so the existing office snapshot is unchanged. An office where everyone is waiting says so.
  - **Menu:** a collapsible **Waiting room 待合室** section (with the count and threshold) sits under the sessions at work. Its rows focus like any row, and the header reads "N at work · M waiting".
  - **Elsewhere:** Settings → General → Office has the toggle and hours. The widget shows only sessions at work. The VoiceOver office summary counts the waiting room. The simulator takes `quietHours` per session, and `busy-morning` starts with two waiting sessions.
- **Verified:**
  - Core: 238 tests green (7 new). They cover the rule table (13 cases), the threshold clamp, snapshot order, and the quiet clock (registry time, fallback, future time, cleared by activity). There's also an end-to-end pipeline run from real registry files: a 14 h quiet session waits; turning the room off seats it; 12 h puts it back.
  - App, unit tests and UI tests build, and lint is clean. The local snapshot suite shows only the known time-card drift; `office-all-states` passes unchanged.
  - The isolated Debug run with `busy-morning` rendered the menu's Waiting room row, the Settings controls, and the office with "待合室 · 2 waiting".
- **Docs:** `docs/guides/waiting-room.md`, plus updates to the README, the docs map, PRD FR-32 and the plan.

## 2026-11-27 — Waiting Room window, removal after 48 h, desks by activity, floor art
- **What:** Ian asked for:
  - a way to change the waiting room's idle time;
  - its own view;
  - removal after 48 hours there;
  - active sessions near the windows, and sessions inactive over 5 minutes at desks farther away;
  - Midjourney prompts for the waiting-room floors.
- **Waiting Room window** (FR-32):
  - **Floor:** the 2F lounge in placeholder art on the office grid (`WaitingRoomScene`). It has three benches with nine seats (extras show "+N more"), a navy vending machine, a water cooler, a 受付 counter, a magazine rack, a plant, two tall windows and the 2F elevator. Waiting sessions doze on the benches.
  - **Controls:** the two thresholds, with the same storage as Settings.
  - **List:** quiet time and "leaves in N h"; rows focus like the menu's.
  - **Opening it:** from the menu (**Waiting Room…** and the section's link) and from a lounge-chair button with the count in the office toolbar. `SettingsRouter` now also captures `openWindow`, so AppKit callers can open it.
- **Removal:** after 48 h in the waiting room (Settings 1–168 h, or never), `WaitingRoom.isRemoved` drops a session from the snapshot until it's active again. `OfficeSnapshot.removedFromWaitingRoom` counts them for the window.
- **Desks by activity** (FR-33):
  - `DeskZones` puts working, needs-you, just-finished and recently quiet sessions in the window zone, and sessions quiet 5 min+ in the back zone. Leaving sessions stay put.
  - `DeskAllocator.assign(zoned:)` assigns in four passes: pins win; sessions in the right zone keep their desk; movers take a free desk in their zone (nearest window, or farthest back) or stay put when it's full; newcomers come last.
  - `OfficeLayout.desksByWindowDistance` ranks desks by seat distance to the three window centres, and the app sends that order to the pipeline at launch.
  - The tick now compares a whole `Placement` (waiting, removed, back zone), because all three change with the clock alone.
- **Art:**
  - `docs/art/prompt-guide.md` §3.9 adds the 2F waiting room (built) and 3F reading room (planned, for when 2F's nine seats are full): layouts, concepts, 15 tile and prop specs, and a §8.8 checklist.
  - The Midjourney guide gains section 8 · Waiting-room floors: 17 new prompts (61 in all), with the same copy buttons, checklist and acceptance checks.
  - No new `salaryman_*` animations, so the sprite checker is unchanged and passing.
- **Verified:**
  - Core: 247 tests green (9 new). They cover zone rules, a fresh office, two sessions swapping zones, staying put when the zone is full, pins over zones, leaving sessions keeping their desk, overflow, order completion, the removal rule, and an end-to-end pipeline run. In that run a 61 h quiet session is hidden, the busy one sits at the nearest-window desk, and removal off brings it back.
  - App, unit tests and UI tests build, and lint is clean.
  - Isolated Debug run with `busy-morning`: the Waiting Room window rendered the rules, the list ("leaves in 34 h" and "46 h", correct for 26 h and 14 h quiet) and the 2F floor with both sessions on the front bench.
    - First renders showed sessions hidden behind the bench (seat depth and isometric sorting); fixed by seating them on the front edge, layered above their bench.
  - The sprite checker and its tests pass.
- **Not verified:** the window-desk moves in the real office. The simulator seats by index, so they show only with live sessions after a rebuild.

## 2026-11-27 — Desks by activity and the waiting room, checked live
- **What:** The last entry left the window-desk moves unverified in the real office. Added `scripts/desk-zones-check.sh`, an isolated live check modeled on `e2e-check.sh`:
  - it runs the real Debug app with temp `KAISHA_HOME`/`KAISHA_CLAUDE_ROOT` and no `claude` on PATH;
  - fake sessions are `sleep` processes with registry entries, rewritten atomically while the app runs;
  - it reads `debug-state.json` and asserts each session's zone.
- **Verified (main `a803706`, Debug build), all steps pass:**
  1. **At launch:** Busy (working) at desk 2, a window desk; Quiet (idle 10 min) at desk 11 at the back; Longwait (idle 13 h) in the waiting room; Gone (idle 61 h) not shown.
  2. **Within 5 s of Quiet starting work and Busy going 6 min quiet:** Quiet walked to window desk 6 and Busy to back desk 11.
  3. **Newbie arrives working:** takes window desk 2, the one Busy left.
  4. **Waiting Room window:** on screen beside the office panel (`CGWindowList` on-screen windows: "Kaisha Office", "Waiting Room"). Its 2F floor rendered with Longwait dozing on a bench and "Leaves after 48 h here".
  - Office renders before and after match: Quiet moves from the far island by the door to the windows, and Busy goes the other way.
  - The check fails as it should on a wrong expectation (tested against a hand-made state file).
- **Not verified:** a screenshot of the window itself. `screencapture` needs Screen Recording, which the shell doesn't have.

## 2026-11-27 — GitHub Actions ran out; skip the macOS rerun after a merge
- **What:** CI stopped starting jobs: the account's included Actions compute for November was used up (GitHub Free, private repo):
  - macOS `core-tests-and-build`: 183 min (126 min on pull requests, 57 min rerun on main after merges);
  - Linux jobs: 190 min; Dependabot is free.
- **Change:** on a push to main, the `changes` job now looks up the merged PR the commit came from. If that PR head's tree is identical to main's and its `ci-ok` passed, the macOS job is skipped, because that exact code was already tested.
  - Any lookup failure, a different tree (main moved before the merge) or a head that wasn't green falls through to the usual path filter.
  - The job gains read-only `pull-requests` and `checks` permissions for the lookups.
  - Saves the 18 macOS reruns on main a month, at November's pace.
- **Verified:** ran the new step locally against real data. All of the last 12 merges to main are recognized as already tested, and the initial commit (no PR) falls through. With a shimmed `git` or `gh`, the macOS job still runs on a code change when the tree differs, the PR head isn't green, or the GitHub API fails. Pull request runs are unchanged.
- **Not verified:** the change on GitHub itself, because Actions is blocked. The PR waits until Actions runs again: the included compute resets at 00:00 UTC on 2026-12-01.

## 2026-11-28 — Free and open source: no billing, open-source licenses
- **Decision (Ian):** Kaisha will be free and, in time, open source. No license activation, trial or pricing; donations maybe later. Recorded in ADR-0006. The Lemon Squeezy plan was already in doubt: Lemon Squeezy is folding into Stripe Managed Payments.
- **Licenses:**
  - `LICENSE` is now MIT (it was "proprietary, all rights reserved").
  - `LICENSE-ASSETS.md`: CC BY 4.0 for the sprites, sounds and docs, with what it covers and how to credit. Code samples in the docs stay MIT.
  - `TRADEMARKS.md`: the Kaisha name, the 会社 wordmark and the icon aren't licensed; forks rename. It repeats the README's Anthropic disclaimer.
  - `THIRD_PARTY_NOTICES.md`: Sparkle 2.10.1 (its `LICENSE` copied unchanged: MIT, with BSD-2-Clause, MIT and zlib parts) and Swift Argument Parser 1.8.2 (Apache-2.0 with the Runtime Library Exception).
  - `CONTRIBUTING.md`: contributions come in under the same licenses, with a DCO sign-off; private vulnerability reporting.
  - The app's copyright line reads "© 2026 Denis Ian Mapa. MIT License."
- **Billing removed** from the PRD (goal 5, the v2 metric, integrations, tech stack, ASVS V2/V6, data classification, §13.3, §13.8, v2 scope and exit criteria, Open Question 5 answered, new Open Question 9 on going public), ADR-0003, the compliance roadmap (now "before going public"), the README and the docs map.
- **Plan, Phase 2 "Scale / Open source":** the pricing and license-activation steps are gone. New steps: a privacy statement, the notices in the app bundle with an Acknowledgements view, making the repository public after a full-history secrets scan, and optional donations later.
- **Verified:** no billing wording left outside the history and the decision record; docs rebuilt (`--check` clean); lint clean; core tests green. A public repository would also make GitHub Actions minutes free, macOS runners included.

## 2026-11-28 — Time Card: why it stays empty; end-to-end check and snapshots fixed
- **Question (Ian):** is the Time Card actually working? Since Enhanced Mode was installed (2026-11-27 12:11), it has shown only "Waiting for the first status line with plan limits."
- **The Time Card works.** `scripts/e2e-check.sh` sends a status line frame through the real `kaisha-bridge`, and the isolated Debug app shows "5h 63.0 / 7d 21.5". The parser reads `rate_limits.*.resets_at` as Unix epoch seconds, as Claude Code's status line docs specify.
- **Why it's empty on Ian's Mac:** no status line has reached Kaisha since the install.
  - Enhanced Mode is installed correctly: the status line command is the wrapper, all hooks are in place, and the socket is listening. There is no `limits.json`, so no reading with limits has ever arrived.
  - All 8 active sessions run in the desktop app (one in VS Code), and the desktop app doesn't run the `statusLine` command. A 2-minute process watch saw 0 wrapper runs while a desktop session sent dozens of messages. The saved original status line, which the wrapper reads on every run, was last read 2026-11-27 12:29:57, even though the bridge itself runs on every hook (its access time was current).
  - The only terminal session started before the install and has been idle since 2026-11-26 19:07.
  - The status line carries `rate_limits` only for Pro, Max and Ultra plans, and only after the session's first API response. So a terminal session that replies once fills the Time Card. The limits are account-wide; after 15 minutes without a new status line, the card shows "as of".
- **Fixed along the way:**
  - `scripts/e2e-check.sh` failed "no tokens from the transcript" because its fixture is dated 2026-11-16 and Kaisha counts usage only inside an 8-day window. It now moves the fixture's timestamps to the last few minutes. `e2e: OK` again (limits, 1,429,798 session tokens, PR status).
  - The macOS 27 Time Card snapshot references had washed-out bars (5-hour bar 168,124,46; the theme's warning color is 176,122,18), and the "off" card predated the Enable Enhanced Mode link. Re-recorded the four Time Card references; the app tests pass (CI's macOS 26 runner skips them because it has no references).
- **Follow-up (Ian: "Yes, do it"): the Time Card now says why it's empty.**
  - `SessionState.runsStatusLine`: only interactive terminal sessions (`entrypoint` cli, not background) run the status line.
  - A new state, `TimeCard.State.noTerminalSession`: Enhanced Mode is on but no such session is open. The card reads: "Plan limits come from the status line, which only terminal sessions run, not the Desktop app. Send one message in a terminal session to fill this in."
  - The waiting state now reads: "Waiting for a terminal session's next reply. Its status line brings plan limits (Pro, Max and Ultra plans)."
  - `Store.timeCard` builds the card for the menu, and the Debug state reports it as `timeCard`.
- **Tests:**
  - 13 new table cases (7 card states, 6 host kinds). Core: 249 passing.
  - A new snapshot, `time-card-no-terminal`, in light and dark. App tests: 5 passing.
  - `scripts/e2e-check.sh` now starts with Enhanced Mode reading as on (the installer's golden settings) and checks all three states live: desktop session only → `noTerminalSession`; the same session as a terminal one → `waitingForData`; after the status line → `available`.
- **Docs:** the Enhanced Mode guide gains "If the Time card stays empty"; PRD FR-14 notes that only terminal sessions run the status line.

## 2026-11-28 — #30 and #31 merged before CI could run (Ian's call)
- **Why:** GitHub Actions stays blocked until its minutes reset on 2026-12-01. Ian chose to merge #30 (open-source licenses) and #31 (Time Card) after a full local check, rather than wait. #29 (the CI change itself) waits for real CI.
- **How:**
  - Built main + #30 + #31 on a local branch, keeping both progress-log entries in date order.
  - Ran every CI step on it: the lint job (gitleaks 8.30.1, SwiftLint 0.65.1 `--strict`, docs, sprites, sounds, contrast, perf audit logic, appcast tool, Semgrep `p/default` with the local 1.166.0 against CI's 1.185.0) and the macOS job (core tests `--parallel`, a clean unsigned build, app tests, bridge contract, status line wrapper). Also ran the live end-to-end and desk-zones checks. All passed.
  - Merged each PR at its exact tested head (`--match-head-commit`). Main's tree after #31 (`9b4bbdc`) is byte-identical to the tested tree.
- **Not checked:** the UI smoke tests (`KaishaUITests`). They need macOS Automation Mode, which is off on this Mac and needs Ian's password to turn on. Semgrep ran a slightly older version than CI.
- **Still to come:** #29 now includes main, so its CI run after the reset also covers #30 and #31 on GitHub, UI tests included.

## 2026-11-28 — A local gate: every CI check on this Mac
- **Question (Ian):** can Kaisha run its tests locally only and merge when they pass? What's required?
- **Answer:** yes, through Ian's `lean-ci` skill: `local-check.sh` records a pass for the exact commit, `local-attest.sh` posts it as a `local/check` status, and `merge-when-green.sh` merges on it. What it needs is in the new guide `docs/guides/local-verify.md`:
  - Ian turns on Automation Mode once, for the UI smoke tests;
  - Ian adds the repo to the skill's `attest-allowed`;
  - the failed checks a blocked Actions run leaves must not stop the merge: `merge-when-green.sh --local-pass` (added 2026-11-29) lets a `local/check` pass stand in for checks GitHub never started;
  - the merge rule accepts `local/check`.
  Both change the gate, so using a local pass is Ian's call, and the merge rule changes in its own pull request.
- **Built:** `scripts/verify.sh` runs both CI jobs with the commands and tool pins from `ci.yml` (`--job lint|macos|all`).
  - It refuses a branch that doesn't contain `origin/main`, because CI tests a pull request merged with main; until now that was checked by hand.
  - It stops at a clear message when Automation Mode is off, instead of the UI test runner hanging.
- **Verified:**
  - Lint job: 13 steps pass. Semgrep 1.166.0 ran; CI pins 1.185.0, and the script reports that.
  - macOS job: core tests and the build pass, then it stops at "Automation Mode … is off" with the fix.
  - A checkout at `153f33b`, behind main, is refused with `git merge origin/main` as the fix.

## 2026-11-29 — Prompt-cache countdown on the session card
- **Question (Ian):** how does [claude-code-usage-bar](https://github.com/leeguooooo/claude-code-usage-bar) track Claude Code usage, and can Kaisha do the same?
  - It's a status line command. Its 5-hour and weekly bars, context % and cost come from the status line, as Kaisha's Time card and session cards already do; Kaisha's expense slip goes further (per session, 7 days, by model).
  - Its desktop panel reads the Claude desktop app's `plan-usage-history.json`. Not adopted: it's undocumented (ADR-0004 allows plan limits only from the status line), and on Ian's Mac it held 28 readings in 30 days, the newest two days old, with no reset times.
  - Its network extras (relay balance, IP checks, self-update) and its account-id read are out of bounds for Kaisha.
  - Worth adopting: the prompt-cache countdown and a limit forecast. **Ian chose the cache countdown only.**
- **What:** the session card shows "Prompt cache: 52 min left", seconds in the last minute, then "cold" (FR-34). The last 5 minutes (the last minute of a 5-minute cache) are in the warning color; a tooltip says why it matters.
  - `TranscriptSessionTracker` finds the newest main-chain response that read or wrote the cache. Its request went out right after the user line before it, so that line's time is when the cache was refreshed. Lines of the same response don't move it, and subagent turns don't count.
  - The TTL is that of the newest cache write: 1 hour when all its writes are 1-hour ones, else 5 minutes (also with no breakdown, or before any write is seen). This session's own transcript had 3,960 responses with 1-hour writes, 7 with none, and no mixed ones.
  - `PromptCache` on `SessionState`; `CacheCountdown` makes the text and level and says when they next change, so the card's `TimelineView` redraws once a minute, then once a second in the last minute. Debug state gains `cacheTTL` and `cacheExpiresAt`.
  - It comes from the transcript, so desktop-app sessions get it too, unlike plan limits.
- **Fixed along the way:** the office-scene snapshot failed every evening. The test pinned the sky to noon, but the scene's update loop repainted it from the real clock as soon as it rendered. `OfficeScene.pinnedSkyDate` and `skyCalendar` now pin it.
- **Tests:**
  - Core: new suites "Prompt cache" (TTL table, anchor, later responses, subagents, mid-file reads) and "Cache countdown" (text and level table; ticks land exactly where the line changes). The fixture transcript test checks the cache too. 256 passing.
  - App: a new `prompt-cache` snapshot (warm, ending soon, cold) in light and dark. 6 passing, at 20:56 local, which the office scene used to fail.
  - `scripts/e2e-check.sh` gives the fixture's cache writes the 1-hour breakdown and checks the countdown live: "3600 s TTL, cold in 54 min". `e2e: OK`.

## 2026-11-29 — No sprite covers another: office and waiting room re-laid out
- **Goal (Ian):** "make sure that there are no sprites that overlap".
- **Found (on main, 9b4bbdc):**
  - Name plates had no dark background: `setName` sized the plate only when the text changed, and `init` had already set it. White names sat on walls and props: "Payments API" disappeared into the filing cabinet.
  - Desk neighbours stand one tile apart, 32 pt across and 16 pt up the screen, but a 14-character plate is 59 pt wide. Plates and bubbles stacked above heads covered the neighbour up-left: `PR ✓` over "Mobile app", `PR ✗` over "Infra", `!!` over "Analytics", and the "Design system", "Mobile app" and "Infra" plates crowding each other. The two islands also stacked on screen: island 1's front row sat exactly 32 pt above island 2's back row, so any plate above a head landed on the character behind.
  - Stand spots were reused with `index % n` (3 per prop, 4 at the bucho), so a fourth session at the copier stood inside the first. The time-clock spots stood inside island 1's front desks. Bubbles sat only 10 above their character in z, so a desk in front could hide them.
  - Waiting room: benches 1.2 tiles apart with seats 0.85 tiles apart, so plates and "Zzz" covered the sleepers on the bench behind.
  - The new check, run on main, finds 104 overlaps in all-states, 642 in full-house and 58 in the full waiting room.
- **Fix** (positions, plate and bubble placement, z-order; no art resized or renamed):
  - Office (`OfficeLayout`):
    - Two islands in an L. The window island runs along the window wall (columns 4.4–6.4); the wall island runs along the left wall (rows 2.5–4.5), with turned desks and mirrored sprites (the art guide's SW→SE mirror). The islands never stack on screen.
    - `OverlayPlacement`: back rows (facing you) carry plate and bubble above the head, leaning away from the neighbour up-left (up-right on the wall island), so they land on the walls. Front rows (backs to you) carry them on the floor below their feet, with the bubble's tail pointing up. Bubble tails now point at their owner.
    - The filing cabinet, copier and shredder stand on the window wall in the back corner. The time clock sits under the wall clock, and the elevator is beside it on the left wall. The bucho's desk faces the room from the front corner, with "YOU" beside it.
    - One spot per prop and one at the bucho's desk. Anyone else waits at their desk with the same overlay (`AnimationCatalog.seatedClip`: typing, a raised hand with "!", or idle with the clock).
    - Plates and bubbles draw 1,000 above their character, above every desk, prop and character.
    - The elevator is now behind the desks, so arrivals walk out toward you (walk SW, or SE mirrored) and leavers walk away (NE or NW).
  - Waiting room: benches line the walls, two end to end under the windows and one along the left wall (mirrored). The vending machine and water cooler stand on the left wall near the front, the rack by the reception counter, and the plant at the front.
  - The plate background is drawn again (FR-18).
- **The check:**
  - `OfficeOverlapTests` walks the real scenes through every second of `Simulator/full-house.json` and `all-states.json`, and checks the full waiting room. The new timeline has 12 desks, 2 sessions in the break room and 10 waiting, all with 14-character plates; every prop gets crowded and every desk shows every state.
  - `OfficeLayoutOverlapTests` checks every desk and stand spot against every other in every state, with worst-case plates and every bubble measured from real nodes. It also checks feet against furniture, the window zone and the waiting-room seats.
  - Frames are what's painted: the art's opaque pixels, and shape paths plus half the stroke.
- **Snapshots:** `office-all-states` re-recorded, with the sky pinned to noon UTC through `pinnedSkyDate` (the same hunk as #33). New: `office-full-house` (a pending-PR bubble at every desk) and `waiting-room-full`.
- **Verified:**
  - Core: 252 tests. App: 15 tests (`KaishaTests`); the XCUITest smoke suite didn't run because macOS Automation Mode is off.
  - Lint, the sprite check and the contrast check pass; no colours changed.
  - Live Debug renders of full-house (day sky, Reduce Motion) and of the waiting room.
  - `scripts/desk-zones-check.sh` updated for the new window zone (desks 0–5).
- **Left alone:**
  - Walking paths: characters still cross desks and each other while they walk (fixed the same day, next entry).
  - Front-row characters show front-facing frames, because there is no seated NE art.
  - The ink-coloured break-room sign on the dark background (contrast predates this change).
  - The art guide's 2×1-tile final desk, which won't fit 12 desks on this floor.
- **Docs:** PRD FR-18 (no sprite covers another) and §9.5 (one session per spot); art guide §3.9 (waiting-room layout, mirrored bench and desk); waiting-room guide (window zone).

## 2026-11-29 — Walks follow the aisles: nobody walks through a desk or a person
- **Ask (via the coordinating session, for Ian's goal):** "no sprites overlap" includes characters while they walk, so close the gap PR #34 had left alone.
- **Found on PR #34's head (95c5c92):** walks were straight lines (`SKAction.move`), so characters walked through desks, props and each other. A burst of arrivals stacked twelve people in the elevator doorway. Nothing checked frames mid-walk.
- **Fix:**
  - **Aisles.** `OfficeLayout.aisleLinks` is a waypoint graph along the floor's aisles: the corridor in front of the props, the strips behind each back row, the aisles in front of each front row, and across the middle to the bucho's desk. Every seat and stand spot joins it at its own `aisle` point. Every link keeps 0.32 tiles from every spot (two 0.15-tile shadows) and 0.17 from furniture. `Aisles.route` takes the shortest way.
  - **One walker at a time where ways cross.** The scene moves walkers itself, frame by frame (`OfficeScene+Walking`), on a clock that stops while the scene is paused. A walk starts only if its whole way keeps 0.35 tiles from every other walker at every moment, and a spot's clearance from everyone standing still. Otherwise the character waits its turn where it is: an arrival waits in the elevator, out of sight. A character whose goal changes mid-walk finishes the walk, then goes on.
  - **Plates and bubbles.** They hide while a character walks or waits to move on, and show once it's home. A resting character's plate and bubble also hide while a walker, or a leaver in the doorway, passes under them.
  - **Walk strips.** Walkers show the SW or NE walk strip, facing the way they go (mirrored for SE and NW), and their pose returns when they arrive. Leavers walk to the doorway and fade out there. Sessions that leave the office (to the waiting room or home) finish their walk out.
  - **Room changes.** The time clock and the wall clock move up the left wall (row 1.6 → 1.25), so the way behind the wall island stays open. The elevator door narrows (rows 0.05–0.95), the shredder spot moves 0.1 left (3.4 → 3.3), and the aisle to the bucho's desk keeps clear of the 部長 plate.
- **The check:**
  - `OfficeWalkTests` plays full-house and all-states with motion on, stepped 1/15 s (frames run through `SKRenderer`, without a view). Each frame: no footprint enters a desk, prop or another footprint, and the plate and bubble rules hold for everything on screen, leavers included until they fade in the doorway. It also asserts that walks happened (123 in full-house, 99 in all-states) and that nobody waited over 12 s for a clear way (longest: 5.9 s and 7.9 s).
  - `OfficeAisleTests` checks every link's clearance and that every spot reaches every other.
  - `Simulator/full-house.json` gains a leave-and-return phase (four sessions at once). One desk session (o11) is 13 h quiet, so it walks out to the waiting room and back.
  - On 95c5c92 the walk check finds 474 overlaps (full-house) and 403 (all-states); now 0 and 0.
- **Snapshots:** `office-all-states`, `office-full-house` and `waiting-room-full` re-recorded for the moved clock, door and shredder spot. Reviewed, along with live Debug renders with motion on.
- **Verified:** core: 252 tests. App: 18 tests (`KaishaTests`); the XCUITest smoke suite didn't run because Automation Mode is off. Lint, the sprite check and the contrast check pass; `scripts/desk-zones-check.sh` passes live.
- **Still left alone:** front-row characters show front-facing seated frames (no NE seated art); the ink-coloured break-room sign; the art guide's 2×1-tile final desk.

## 2026-11-30 — Docs refreshed, reorganized and moved to Minimal App II
- **Ask (Ian):** "update all of the documentation and organize them. Create a skill for this along side using the minimal app ii design system. Refactor the midjourney artwork prompts to have waiting room and new office. Clean and minimalistic style."
- **Base:** this branch carries PR #33 (prompt-cache countdown) and PR #34 (the re-laid-out office) merged in, so the docs describe the code as it will be once both land.
- **Docs site in Minimal App II:**
  - **Design files:** `scripts/docs/minimal-app/` holds verbatim copies of the design system's `tokens.json`, `bundle.css` and `bundle.js`. `scripts/docs/design.py` turns the tokens into CSS variables: dark by default, light under `data-theme="light"` or from the system setting, light for print. It also draws the system's icons from `bundle.js`.
  - **Layout:** the site layer `style.css` uses `--ma-*` tokens only. Almanac (`almanac.css`) is removed.
  - **Pages:** each reads like a library app:
    - a sidebar of documents by section, with a filter and the current page as an inset pill;
    - a titlebar with breadcrumbs and an Auto, Dark or Light switch;
    - a reading column;
    - an outline on wide screens;
    - a status bar with the doc's ID, source and generator.
  - **Home:** a stat strip (documents, current phase, plan steps) above a filterable documents table and a progress table. The sidebar is a drawer under 860 px.
  - **Checklists:** pages listed in `CHECKLISTS` get a working checklist kept in the reader's browser; the Midjourney prompts page is the first.
  - **Tests:** `test_markdown.py` gains design tests: both themes, aliases resolved, every `--ma-*` variable the stylesheets use is defined, icons from the bundle.
- **Organized:**
  - **Sections:** eight, in reading order: Start here, Guides, Product, Art and design, Decisions, Delivery, Engineering, Open source. The same in `build.py`, the docs map and the README's Docs table.
  - **New guides:**
    - `docs/guides/office.md`: the room, who sits where, poses and bubbles, plates, walking;
    - `docs/guides/settings-and-data.md`: every setting, every file Kaisha keeps, starting fresh;
    - `docs/guides/releasing.md`: the release flow and Ian's one-time setup, moved out of this log's 2026-11-17 entry.
  - **One copy of each fact:**
    - The "builds before 2026-11-27" note now appears once, in the Enhanced Mode guide.
    - The README's pose table links to the office guide.
  - **Skill:** `.claude/skills/kaisha-docs/SKILL.md` holds the routine. Find what changed, update the docs it touches (a table of change → docs), update the art prompts when the office changes, keep the four indexes in step, build and look at the site in both themes and at phone width, refresh the design-system copies, and ship.
- **Brought up to date (from a read-only audit against the code):**
  - **README:**
    - status (Phases 1 and 1.1 built);
    - Close Session is the one exception to read-only;
    - the pose table (rate limit, subagents, the "!!" error bubble);
    - the 2 s poll while a session needs you;
    - tie colour by project folder;
    - debug variables, simulator timelines, test suites, Disable Enhanced Mode.
  - **CLAUDE.md:**
    - the docs design system and the skill;
    - the bridge, e2e and docs commands;
    - the office files;
    - the poller rule;
    - the golden-file re-record command;
    - a gotcha for office layout changes.
  - **Guides:**
    - Enhanced Mode: the Partly on row, which sessions run the status line;
    - waiting room: the real setting labels, 6-hour removal steps, the benches;
    - rebuild and relaunch.
  - **PRD, compliance roadmap, design profile and CONTRIBUTING:** see their diffs.
- **Art:** `docs/art/midjourney-prompts.md` replaces the hand-made `midjourney-guide.html`, so every doc is now Markdown. Its prompts and the prompt guide's style block cover the new office (the L of two islands) and the waiting room in a clean, minimal style, inside the locked spec.

## 2026-11-30 — The macOS checks run on this Mac, not on GitHub
- **Asked (Ian):** take Kaisha's macOS 3-core Actions job off GitHub, because it used most of the account's Actions minutes, and make the CI lean.
- **Why:** lean-ci's `audit.sh` for December, a few hours in:
  - three runs of the macOS job billed 170 of Kaisha's 201 minutes (22 real minutes at the 10× macOS rate);
  - re-running CI on `main` after merges billed 17 more;
  - in November the macOS job was 1,530 of Kaisha's 1,726 billed minutes.
- **CI (`ci.yml`):**
  - GitHub runs only the Linux `lint` job (unchanged) and `ci-ok`. The macOS `core-tests-and-build` job and the `changes` job are gone.
  - `ci-ok` is green when lint passed and, for a pull request that changes code, its head commit has a successful `local/check` status posted by `ramenstack`. It waits up to 3 minutes for the status. The code paths are the old macOS job's filter plus `scripts/verify.sh`.
  - It runs only on pull requests to `main`, or by hand. There's no re-run after a merge, and stacked pull requests run once they target `main`. Concurrency is per pull request.
- **Release (`release.yml`):** the unsigned dry-run job, which ran on macOS from a branch, is gone; the dry run is local (`scripts/release.sh --unsigned`). The signed `package` job stays: it runs only for a version tag, after Ian approves the `release` environment, and it's where the signing keys live.
- **Local gate:** `scripts/verify.sh --job macos` is now the only place the macOS checks run.
  - Every step gets a temp `KAISHA_HOME` and `KAISHA_CLAUDE_ROOT`. The app that hosts the tests gets them too, through the `TEST_RUNNER_` prefix. The runner had no `~/.claude`, but this Mac does.
- **lean-ci (Ian's skill, outside the repo):**
  - `repos/ramenstack__kaisha.sh` now runs `scripts/verify.sh --job macos`, rather than its own copy of the old job;
  - `ramenstack/kaisha` is in `attest-allowed`.
- **Docs:** the `CLAUDE.md` Merge rule (the order of steps for a code pull request) and gotchas; the local-verify guide, rewritten now that the local pass is the normal path; the releasing guide; PRD §8, §15 and §19; README; CONTRIBUTING; the PR template; the `kaisha-docs` skill.
- **Found on the way:** without isolation, the app that hosts `KaishaTests` writes `office-time.json`, `debug-state.json` and `snapshot.json` into the real Application Support. It also binds `~/.kaisha/run/ingest.sock`, the socket of the Kaisha that is running. The isolation above fixes this for the gate, and the `CLAUDE.md` app-test command now says how to isolate a manual run.
- **Verified (2026-11-30, macOS 27.2.1, Xcode 27.2, branch at `5effed0`):**
  - `scripts/verify.sh --job lint`: all 13 steps pass. Semgrep 1.166.0 ran; CI pins 1.185.0.
  - `scripts/verify.sh --job macos`: temp roots, KaishaCore 259 tests, `xcodegen` and the unsigned build pass. It then stops at "Automation Mode … is off", as designed.
  - `KaishaTests`, with the macOS job's isolation: 19 of 19 pass.
    - The test host's environment held the temp `KAISHA_HOME` and `KAISHA_CLAUDE_ROOT`, and its files landed there.
    - No temp folder was left behind.
  - `ci-ok`'s script, run against real pull requests:
    - lint failed: red;
    - a manual run: lint only;
    - code PRs #32 to #35 with no `local/check`: red, naming the commit. #35 counts as code because it edited doc comments in three Swift files;
    - a pull request in another repo whose head has a real `local/check` from `ramenstack`: green;
    - the same status with a different expected owner: red.
  - Both workflow files parse as YAML.
- **Automation Mode:** `automationmodetool enable-automationmode-without-authentication` doesn't switch Automation Mode on; it lets Xcode switch it on for UI tests. `automationmodetool` then reports "disabled" with "DOES NOT REQUIRE user authentication". `verify.sh` had checked only for "enabled", so it now accepts either state.
- **UI test runner killed before connecting:** with Automation Mode allowed, the UI smoke tests still failed: "Test crashed with signal kill before establishing connection".
  - The cause: Xcode makes `KaishaUITests-Runner.app` from Apple's `XCTRunner` and rewrites its `Info.plist`. With `CODE_SIGNING_ALLOWED=NO`, nothing signs it again, so `codesign --verify` fails ("code has no resources but signature indicates they must be present"), and this Mac kills it. GitHub's runners let it run.
  - The fix: the macOS job now builds the test products (`build-for-testing`), signs the runner and its test bundle ad hoc, then runs `test-without-building`. The app, widget and bridge stay unsigned.

## 2026-11-30 — The local check closes your Kaisha for the UI tests and reopens it
- **Asked (Ian):** reopen Kaisha after the local check's tests close it.
- **What we found:**
  - During the checks for #36, the Debug build Ian had open closed without a crash report; the cause wasn't found.
  - A later run showed the tests don't quit an `/Applications` copy. They only terminate the copy they launch.
  - The next two runs failed one UI test, `testOnboardingRunsOnceAndRecordsCompletion`: a click on "Next" didn't reach the welcome window. The test's own log names what covered the button:
    - the test app's own always-on-top "Kaisha Office" panel;
    - a full-screen Claude desktop window.
    The click landed on the panel. The other onboarding test already hides that panel (`KAISHA_PERF_PANEL=hidden`) for this reason; this one didn't. Ian's own Kaisha was closed in the second of those runs, so it wasn't the cause, but its panel is always on top too.
- **Fixed:** `testOnboardingRunsOnceAndRecordsCompletion` hides the office panel on its first launch, and the assertion that failed now says what's on screen.
- **Built:** `scripts/verify.sh --job macos` now:
  - closes the Kaisha you have open (`/Applications` or a Debug build; a test build under `build/` is left alone) right before the app tests;
  - on exit, passed or failed, reopens that same `Kaisha.app` with `open -g`, with the run's temp `KAISHA_*` variables removed so it uses the real data.
- **Docs:** the local-verify guide, and `verify.sh --help`.
- **Verified:** the reopen happens on a failed run too. Kaisha was closed before the tests and reopened from `/Applications` afterwards, with none of the run's `KAISHA_*` variables in its environment.

## 2026-12-01 — Midjourney floor prompts draw a floor, not a room
- **Asked (Ian):** the office carpet prompt gave a whole office (walls, doors, orange desks, copiers, plants) floating on a starfield. It should be a flat carpet texture.
- **Cause:**
  - The prompts page showed the shared style words in a copy box headed "already in every prompt", so they got pasted in front of the carpet prompt.
  - Those words ("isometric", "2:1 dimetric projection", "clear silhouettes", "selective 1-pixel dark outline", "soft even light"), together with "office" in the carpet prompt, describe a room.
  - The floor prompts also leaned on the office concept as a style reference at `--sw 200`, and nothing in their `--no` ruled out a room.
- **Changed (`docs/art/midjourney-prompts.md`):**
  - The four floor prompts (office carpet, lounge carpet, wood, tatami) ask for a top-down flat texture that fills the frame and no longer say "office". Their `--no` adds room, walls, furniture, isometric, perspective, sky and stars, and their style reference drops to `--sw 50`.
  - The style words and the negative list are shown as quotes without a copy button, marked "don't add them". "How to use" says to copy a block whole, parameters included, and add nothing.
  - The Tiles section explains that floors are textures, not rooms, and gives the Aseprite steps from a flat swatch to a 64×32 diamond. The new acceptance check is "a flat texture, no room", with what to do if a room appears.
  - The office, 2F and 3F concepts ask for a plain dark charcoal background and add `stars, outer space` to `--no`.
- **Not verified:** the new prompts haven't been run in Midjourney here.

## 2026-12-02 — Needs-you notifications reach you; the expense slip's calculation written up
- **Asked (Ian):** a notification when a session needs attention, and a detailed document on how the expense slip is calculated.
- **What we found:** the needs-you notification already existed (`AlertCenter`, FR-25), and Ian had it on, but macOS was refusing every one silently:
  - Since 2026-11-30 the installed `/Applications` copy was the unsigned DMG (`release.sh --unsigned`). Its signature names "Kaisha", not `com.ianmapa.kaisha`, so `usernotificationsd` refused it: "Entitlement 'com.apple.private.usernotifications.bundle-identifiers' required", then "addRequest not allowed".
  - Kaisha's log showed `Added notification request: [ hasError: 1 ]` for every needs-you event since. The signed Debug builds before it had `hasError: 0`.
  - With a team-signed build the identity check passes (`matching bundle identifiers`), but macOS still answers "Notifications are not allowed for this application": notifications for Kaisha are turned off in System Settings. Turning them back on is Ian's call.
  - `AlertCenter` dropped every error, so nothing said any of this.
- **Built:**
  - `NotificationHealth` (KaishaCore, Swift Testing table): allowed, not asked, denied, unsigned build, or macOS's last error, with the line Settings shows and the fix it offers.
  - `NotificationStatus` (app):
    - reads macOS's permission;
    - checks that the app's own code signature names its bundle ID;
    - records each delivery error;
    - logs changes (`com.ianmapa.kaisha`, category `ui`).
  - `AlertCenter`:
    - asks for permission at launch while any notification is on, because a new build or install location needs its own;
    - records every result of posting instead of dropping it;
    - can send a test notification.
  - Settings → Alerts, under the toggles:
    - the problem, if there is one, with **Allow Notifications…** or **Open Notification Settings…**;
    - **Send a Test Notification**.
  - `scripts/release.sh --local`: a universal DMG signed with the team in `Config/Local.xcconfig`, checked to be signed as the bundle ID, for installing on this Mac. `/Applications/Kaisha.app` is now this build; the unsigned one is in the Trash.
- **Expense slip:** `docs/guides/expense-slip-calculation.md` gives every rule from a transcript line to the slip, with file references, worked examples and known limits. Checked against the code, it corrected 11 points in the Expense slip guide:
  - only `cache_creation_input_tokens` and the 1-hour part are used, and 5-minute writes are the rest;
  - responses are counted once per transcript file (the last 128 per file), not globally;
  - only transcripts modified in the last 8 days are read;
  - a bad price row is dropped on its own, and the override replaces the bundled table rather than merging with it; new prices don't reprice past usage;
  - session retention follows the last activity;
  - session lines include the waiting room and cover all retained days;
  - the unpriced count is over the 7 days;
  - the report always uses the transcript estimate;
  - the code table was missing the reader, the tailer and the engine.
- **Known limits written down, not fixed:** double counting in edge cases (the same response in two files, rewritten files, rescans, a crash between the two saves); model lines that share a display name; "3 5.sonnet" for old-style ids; `1000K` at 999,950 tokens.

## 2026-12-02 — Expense slip: the known limits fixed
- **Asked:** fix the bugs in section 9 of `docs/guides/expense-slip-calculation.md`, each with a regression test.
- **Built:**
  - **One line per model.** Model lines group by `PriceTable.canonicalId`: the normalized id without a trailing date. `claude-haiku-4-5`, `claude-haiku-4-5-20251001` and `us.anthropic.claude-haiku-4-5-v1:0` are one "Haiku 4.5" line. Lines with the same cost and tokens go by id. Each `ExpenseSlip.Line` has a unique `id` (model id or session id), and `ExpenseSlipView` keys its rows on it instead of the title, so two sessions with one name also draw correctly. Session ties go by tokens, then name, then id.
  - **Rescans count each response once.** A rescan (one of the old two usage files lost) clears only the days after the day the 8-day window starts on, which it recounts in full. It keeps that day and the ones before it, and saves the first recounted day as `keptBefore`: a response dated before it still adds to its session's total but not to the daily totals, which already have it. Before, responses dated before the window in recently modified files were added again, and the window's first day lost what other files had counted.
  - **One save file.** `UsageEngine` saves the ledger and the cursors together in `usage.json` with one atomic write, so a crash can't leave totals ahead of their cursors. The first launch reads the old `usage-ledger.json` and `cursors.json`, saves `usage.json` and deletes them. The engine's header comment now says what is true.
  - **Display:** `ExpenseSlip.tokens(999_950)` is `1M` (a count that rounds to 1000 of a unit moves up); `modelName("claude-3-5-sonnet-20241022")` is "Sonnet 3.5" (old-style ids put the version first).
- **Tests:** `UsageSavingTests` (new; rescans by date, the window's first day, `keptBefore` surviving a save, a crash between saves, migration, and each old file lost or corrupt) and new tables in `UsagePresentationTests` (token rounding, model names, one line per model, ties in any insertion order, unique session ids). With the kept-days check removed, the 3 rescan cases dated on kept days fail, and so do the window's-first-day test, the save test and both lost-cursors cases. `swift test --package-path Packages/KaishaCore`: 272 tests pass.
- **Docs:** the calculation guide (saving, upgrading from the old files, model grouping, ordering, formatting, known limits), the Expense slip guide, Settings and data, and PRD §11.
- **Still open** (section 9): the same response in two files counts twice; a truncated file can recount older responses; a transcript resumed more than 60 days after its last change is read again (only days 60–400 back change); future dates; huge counts.
- **Downgrading** to a build before this one starts the usage count fresh: it doesn't read `usage.json`.

## 2026-12-02 — The Time card works for desktop-app sessions: limit checks
- **Question (Ian):** the Time card still doesn't work; plan a fix. Then "Yes, build it".
- **Why it was empty:**
  - 9 of Ian's 10 sessions run in the desktop app, which never runs the status line. Kaisha's wrapper last ran 2026-11-27, so `limits.json` was never written.
  - The card counted a terminal session idle since 2026-11-26 as open, so it said "Waiting for a terminal session's next reply" for good.
  - Claude Code's docs offer no other source a program can read (no hook field, no telemetry metric, no machine-readable `/usage`).
- **What works:** a headless `claude -p --output-format stream-json` request prints a `rate_limit_event`. With Claude Code 2.1.333 its `unifiedWindows` carries both windows. Three probes with Haiku, hooks off and nothing saved read 27–28% (5-hour) and 11% (weekly). A minimal request is about 2,600 tokens ($0.0005 at API prices); in Claude Code's safe mode, about 1,000 ($0.0002), with no `CLAUDE.md`, skills or plugins and no memory folder.
- **Decision:** [ADR-0007](adr/0007-plan-limits-from-a-headless-check.md) amends ADR-0004 and adds Kaisha's own request as a second source, off by default.
- **Built:**
  - KaishaCore:
    - `RateLimitEvent` parses the event: `unifiedWindows` first, then the documented top-level window; camelCase or snake_case.
    - `PlanLimitsChecker` runs the request as an argv array:
      - Haiku, no tools, no MCP, hooks off, no saved session, a 60 s timeout;
      - the API key variables removed, so it uses the subscription login;
      - in the 0700 `limits-check` folder;
      - it keeps only the numbers, and a failure keeps a short reason of its own.
    - `LimitsCheckSchedule`:
      - only when no reading is newer than 15 min (5 when the menu opens);
      - on its own only while a session worked in the last hour;
      - at most every 15 min, backing off after failures to 4 h.
    - `PlanLimits.source` (`statusLine` or `check`); old `limits.json` files load as status line readings.
    - The pipeline:
      - checks once a minute whether one is due;
      - drops the check's own sessions from the registry and `claude agents`;
      - reports `SourceHealth.limitsCheck`.
    - Checks run only against the standard `~/.claude`; another root needs the `KAISHA_LIMITS_CHECK_BIN` stand-in.
  - Time card states:
    - `noSource` offers **Turn On Limit Checks** (and **Enable Enhanced Mode…** when it's off);
    - `waitingForData`, `checking`, `waitingForCheck` and `checkFailed` explain the rest;
    - bars from a check say "Checked 14:51".
    - A terminal session counts as a source only if it was active in the last hour (`SessionState.isActive(within:now:)`).
  - Settings → Time card: "Check plan limits with a small Claude request", with its cost and the last failure.
  - The menu asks for a check when it opens. Diagnostics shows **Plan-limit checks**. The widget says "No plan limits yet" instead of "Plan limits need Enhanced Mode".
- **Tests:**
  - Core: 278 pass. New suites: the event parser (from a redacted copy of a real probe), the checker with a canned runner (exact argv, environment, failures), the schedule (13 cases), storage compatibility, session activity, and the pipeline (a check fills the snapshot; its own session never shows; a test root never runs a real check).
  - Snapshots: `time-card-off` and `time-card-no-terminal` re-recorded; `time-card-checked` and `time-card-check-failed` added, light and dark.
  - `scripts/e2e-check.sh`: a new step 5 relaunches with checks on and a stand-in `claude` that prints the captured stream. `e2e: OK`, with "5h 28.0 / 7d 11.0 from a check" and the request isolated (no saved session, hooks off).
- **Docs:** ADR-0007, ADR-0004's status, PRD FR-14, the README, the Enhanced Mode guide's "If the Time card stays empty", the settings guide, the agent guide's gotchas.
- **Security review** (`security-reviewer` agent): nothing blocking. The four security rules hold: argv only, nothing kept or logged, no credentials, and tests never touch the real `~/.claude`. Fixed in this change:
  - The README and onboarding no longer say Kaisha sends nothing at all; they name limit checks.
  - The request runs with `--safe-mode`, so your `CLAUDE.md`, skills and plugins no longer go with it: about 1,000 tokens instead of 2,600. A probe confirmed both windows still come back (5-hour 50%, weekly 14%).
  - Reset times that aren't real dates (not finite, not positive, past 2100) are dropped in both parsers, and the countdown clamps instead of trapping. Before, one bad value saved in `limits.json` could crash Kaisha on every launch.
  - Only working sessions count as active however long; waiting on you or a PR counts for an hour, so a permission prompt left overnight doesn't keep checks going.
  - An app hosting XCTest never runs a real check, and the stand-in can't replace the real CLI for the standard root.
  - The `limits-check` folder is set to 0700 even if it already existed.
  - The card's call to action says checks count toward your plan.
  - The e2e check starts with checks off whatever your own Settings say.
- **Not fixed, written down in ADR-0007:** `ProcessRunner` reads a child's whole output before cutting it to size. This predates the change and affects every process Kaisha runs.

## 2026-12-02 — Onboarding UI tests: reliable while Ian works
- **Asked:** make `testOnboardingRunsOnceAndRecordsCompletion` and `testOnboardingOpensEnhancedModeAndEnablesIt` reliable in the local gate. Both failed in `scripts/verify.sh --job macos` at 14:53 and passed on an immediate re-run.
- **Cause**, from the failing run's result bundle, its screen recordings and the unified log:
  - Kaisha is a menu bar app that XCTest launches in the background, and macOS 14+ refuses its `activate()` while you're using another app. The welcome window opened behind Ian's own windows: Firefox on the main display in one test, the Claude app on the left display in the other (he had just clicked it in the Dock).
  - A UI-test click is a real mouse event. XCTest found another app's window over Next and ran its interruption handlers. Against Firefox that took 8 rounds of 10 s before it clicked anyway. In the other test, its alert handler started pressing buttons in Kaisha's menu bar window and failed with "Failed to get matching snapshot".
  - Clicks by hand on the welcome window during the run then stepped through onboarding and closed it (`windows: []`).
  - Not the cause: the notification permission prompt (none appeared), the display the window opened on, or stale snapshots (a symptom).
  - Also found:
    - the welcome window was never centered: `center()` ran before SwiftUI sized it, so it opened at x = −961 on a display spanning −1920…0, where centered is −1240;
    - two sessions' gates ran at once at 15:07–15:12. Both launch the same `com.ianmapa.kaisha` and click the same screen, so each breaks the other's UI tests.
- **Fixed:**
  - App: the welcome window is sized before it's centered, and `orderFrontRegardless()` shows it in front even when activation is refused.
  - UI tests:
    - `click(_:in:)` brings Kaisha to the front again each round, up to 5 rounds, until the element is hittable, then clicks. It also clicks once Kaisha is in front and the element is only below a scroll view's fold: the click scrolls to it.
    - An interruption monitor brings Kaisha forward when another app covers a click. It runs before XCTest's own handlers.
    - Return and Enter in the link test now go to Kaisha, not to whichever app is in front, where the test checked nothing.
  - `scripts/verify.sh`:
    - one macOS app-test run at a time on this Mac: a run waits for `/tmp/kaisha-app-tests.lock`, up to 30 min, and clears a lock whose run died;
    - it closes and reopens every open Kaisha, not only the first.
- **Verified:**
  - A scratch harness app (not committed) jumps in front of every screen 1.3, 3.3 and 5.3 s after each Kaisha launch. Before the fix, the Enhanced Mode test failed under it as on 2026-12-02. After, both tests pass.
  - With the activation in `click` removed, the monitor alone handled each interruption in about 0.2 s.
  - The lock was checked on its own: it takes a free lock, clears a dead run's lock, waits for a live one and takes it once it's released.
  - `scripts/verify.sh --job macos` runs three times in a row before merging; the results are in the pull request.
- **Still open:** clicking Kaisha's own windows or its menu bar icon during a run still breaks the UI tests. The local-verify guide says to leave them alone.

## 2026-12-02 — Expense slip: huge counts and future dates
- **Asked:** fix the two remaining known limits in section 9 of `docs/guides/expense-slip-calculation.md` that have small, safe fixes, each with a regression test.
- **Built:**
  - **Huge counts.** `TranscriptRecord` caps each usage field at 1,000,000,000 per response (`maxTokenCount`); a real response stays near a million at most. `TokenCounts` (`+`, `cacheWrite`, `total`) and `UsageTotals.add` now use `Int64.saturatingAdd`, which stops at the 64-bit limit, so totals loaded from `usage.json` can't overflow either. Before, a line with a count near `Int64.max` trapped in the tailer, and since the cursor is saved only after a batch, Kaisha would have crashed on every launch.
  - **Future dates.** `TranscriptTailer.responseDate` dates a response by its timestamp but never later than its file's last modification: a line can't be written after it. A response dated in the future now counts today instead of on its future day. An unreadable modification date leaves the timestamp alone. Only usage deltas use it: `TranscriptSessionTracker` (the prompt-cache countdown, the in-flight tool) still gets the record's own timestamp, unchanged.
- **Tests:** `UsageLimitsTests` (new): a table of counts from 0 to `Int64.max` per field, a count past 64 bits, a transcript of `Int64.max` lines tailed and totalled, a table of saturating sums, totals at the limit, a table of timestamps before, at and after the file's modification (each case also checks that the line's own date parsed), a future-dated response counting today, and the unreadable-date fallback. With the cap and the date clamp taken out, the capped, end-to-end, after-modification, 3-days-ahead and counts-today cases fail. `swift test --package-path Packages/KaishaCore`: 281 tests pass.
- **Docs:** the calculation guide (the field table, the cap, the date rule, sums, known limits, the code table).
- **Still open** (section 9): the same response in two files counts twice; a truncated file can recount older responses; a transcript resumed more than 60 days after its last change is read again (only days 60–400 back change); kept days after a rescan.

## 2026-12-02 — Time card: the reset time with the time left
- **Asked:** show the time each limit resets as well as how long until then, in hours, minutes and so on.
- **Before:** each bar showed one or the other: "resets in 2h 39m" within a day, "resets Fri 2:00 AM" further out.
- **Built:** `TimeCard.countdown` now gives both, in the user's own time style: "resets 11:10 PM · in 2h 39m", "resets Fri 2:00 AM · in 1d 5h 30m".
  - **When** (`TimeCard.reset(at:)`): the time alone today, with the weekday later this week, with the date a week or more away (so a weekly reset on today's weekday next week isn't mistaken for today).
  - **Time left** (`TimeCard.duration(seconds:)`): days, hours and minutes, rounded down, at least a minute.
  - **Notifications** at 80% and 95% now read "You've used 83% of your 5-hour limit. It resets at 11:10 PM, in 2h 39m." Before, they ended in a lowercase "resets in 2h 14m".
  - VoiceOver reads the bar with a comma for the dot.
- **Tests:** `TimeCardTests` (a table across today, midnight, later this week, the seventh day and beyond; a 12-hour locale; a reset decades away) and a notification body test. The `time-card` and `time-card-checked` snapshots are re-recorded.
- **Docs:** README, PRD FR-14, FR-16 and J5; the expense slip guide no longer says the Time card needs Enhanced Mode.

## 2026-12-03 — Nothing private in the files that go public
- **Asked (Ian):** review every file in the repo and clean up anything that doesn't need to be public, before the repository goes public (ADR-0006).
- **Reviewed:** all 446 tracked files, and gitleaks over the full history (45 commits) and the working tree: no secrets. The test fixtures are redacted (`/Users/fixture`, fake tokens).
- **Removed:** `.mcp.json`, the project's Jira connector. It now lives in Ian's own Claude Code config, so his sessions keep it; the agent guide says a tracker connector is never committed.
- **Scrubbed:**
  - the agent guide (`CLAUDE.md`): the tracker's address, a private design-system link, Actions prices and budget, and this Mac's Automation Mode setting;
  - this log: other projects' names, the tracker's address and ticket numbers, Actions spend, cost figures from real usage, and the private link;
  - the local-verify guide: the opt-in details of Ian's CI tooling, and a generic one-time setup in place of this Mac's;
  - the docs skill and `scripts/docs/design.py`: the private design-system link;
  - the PRD: a personal notes inbox named in FR-9; a test's home folder is now `/Users/fixture`; the art references README no longer says Kaisha is for sale.
- **Kept on purpose:** the deny rule for a personal folder in `.claude/settings.json`. No other settings file has it, so it stays until Ian adds it to his user settings.
- **Also tightened (security review):** `.mcp.json` is git-ignored; the tracker bullet pins the connector to `https://mcp.atlassian.com/v2/mcp`, bans allow rules for its tools in any settings file, and needs Ian's OK for every kind of write; the docs skill checks it has the right design-system artifact; the local-verify guide says what the Automation Mode setting trades away and how to undo it; the expense slip examples use synthetic figures.
- **Kept:** the PRD, ADRs, plan, this log, the compliance roadmap and `.claude/`: nothing private is left in them, and skills and sessions read them at fixed paths. The copyright name stays in `LICENSE`, `TRADEMARKS.md` and the app.
- **Not fixable in files:** the old commits and pull requests go public with the repository and hold the earlier wording (and, in `09e6e90`, a Python bytecode file with a local home path). Rewriting history wouldn't hide them, because GitHub keeps every pull request's commits; a fresh repository would. Ian decides before going public.

## 2026-12-03 — Time card: a refresh button
- **Asked (Ian):** a manual refresh on the Time card, approved as a mini-PRD: re-read every local source at once, and with limit checks on, run one only if the 15-minute minimum has passed; otherwise say when the next one is allowed.
- **What a refresh can re-read:** status line limits arrive only as frames that terminal sessions push as they reply, so there is no file to read again. The card also worked its countdowns out from the last published snapshot, which could be minutes old while sessions were quiet. Only a limit check fetches new numbers on demand.
- **Built:**
  - **Core** (`LimitsCheckSchedule.refreshCheck`): off, running, now, or not before a time. It uses the 15-minute minimum after the last attempt and after the freshest reading, and the back-off after failures, whether or not a session works. It is never looser than the automatic schedule, and stricter than opening the menu (5 minutes).
  - **Pipeline** (`SessionPipeline.refreshLimits`): rescans the session registry, asks `claude agents` for a poll unless one ran within its 10-second interval (`AgentsPoller.refresh`), re-adds the usage totals, then runs a check only when allowed. When it's too soon it records `LimitsCheckStatus.nextCheckAt`. It always publishes, so the countdowns start from the press. `runLimitsCheck` never starts a second check while one runs.
  - **App:** a refresh button (↻) at the top right of the card, labelled "Refresh plan limits" for VoiceOver and on hover, and disabled while a check runs. It also checks again whether Enhanced Mode is installed, and does nothing while the simulator replays. The card says "Next limit check after 15:06" (or "Checked 14:51 · next check after 15:06") until then. No keyboard shortcut: the menu has none, and a lone one would be hard to find.
  - **Unchanged:** the checker itself, so a test root, an app hosting XCTest or a dev run still can't send a real request without the `KAISHA_LIMITS_CHECK_BIN` stand-in.
- **Tests:** `LimitsCheckScheduleTests` gains a table of refresh decisions and three simulations of pressing every 10 seconds for 2 hours:
  - checks that succeed run at 0, 15, 30 … 120 minutes;
  - checks that fail keep the back-off (0, 15, 45, 105);
  - with the menu opening every minute or 5 and status lines arriving, a refresh never checks within 15 minutes of another check or a reading.

  `PipelineLimitsCheckTests` adds:
  - 50 presses in a row send one request, then presses every 10 seconds for 2 hours send at most one per quarter hour;
  - a refresh publishes even when only the time changed, and a refused one carries the next check's time;
  - 5 hours of presses from a test root or an XCTest host send nothing.

  `TimeCardTests` covers the footnote. Loosening the rule to 5 minutes makes the simulations fail. The six Time card snapshots are re-recorded with the button, `time-card-too-soon` is new, and `swift test --package-path Packages/KaishaCore` passes.
- **Docs:** README, PRD FR-14, ADR-0007 (when checks run), the Enhanced Mode guide (what refresh does and the new card message), the settings guide and `CLAUDE.md`.

## 2026-12-04 — The repository is public
- **Asked (Ian):** make the repository public.
- **Checked first:**
  - gitleaks over all 47 commits: clean;
  - commit authors use GitHub noreply addresses only;
  - the workflows are safe for pull requests from forks: `ci.yml` runs on `pull_request` with a read-only token and no secrets, there is no `pull_request_target` and no self-hosted runner, and `release.yml` runs only from version tags.
- **Done:** `ramenstack/kaisha` is public, with its history as is. The old commits and pull requests keep the wording the 2026-12-03 cleanup took out of the tracked files (PRD Open Question 9, answered).
- **What it opens up:**
  - standard GitHub runners are free on a public repo, macOS included;
  - branch protection and required checks are available.

  Neither is used yet. The macOS checks still run on this Mac, and `main` requires no check; both are Ian's call.
- **Not yet:** private vulnerability reporting, which `CONTRIBUTING.md` already points to.
- **Docs:** `CLAUDE.md`, the PRD (repo row, CI, branch protection, appcast host, cost control, Open Question 9), ADR-0006, `CONTRIBUTING.md`, the compliance roadmap, the plan, and the local-verify and releasing guides. The comments in `ci.yml`, `release.yml` and `scripts/verify.sh` still give the private-repo reason; they change with the decision on the macOS checks, which is a code change.

## 2026-12-04 — Private vulnerability reporting, and `ci-ok` required on main
- **Asked (Ian):** turn on both public-repo settings.
- **Private vulnerability reporting:** on. The Security tab's **Report a vulnerability** now works, as `CONTRIBUTING.md` says.
- **Required check:** the ruleset `main: ci-ok required` applies to the default branch.
  - It requires the `ci-ok` check from GitHub Actions (app 15368), so a commit status named `ci-ok` doesn't count.
  - It has no bypass: GitHub refuses a merge without a green `ci-ok`, even Ian's.
  - It doesn't require the branch to be up to date: `scripts/verify.sh` and the Merge rule already handle that.
  - Nothing else changed: force push, linear history and reviews aren't covered.
- **Checked before:**
  - `ci.yml` runs on every pull request to `main`, with no path filter, so docs-only PRs get `ci-ok` too;
  - no workflow pushes to `main`;
  - `merge-when-green.sh` merges with `gh pr merge --match-head-commit`, never `--admin`.
- **One catch:** release-please opens its PR with the Actions token, which starts no CI. Close and reopen that PR to run CI. It changes `project.yml`, so the local check applies too (releasing guide).
- **Docs:** `CLAUDE.md` (Merge rule), the PRD (required check, branch protection), the compliance roadmap, the plan (the public-repo item is done), and the local-verify and releasing guides.

## 2026-12-04 — The macOS checks run on GitHub again
- **Asked (Ian):** now that the repo is public, move the macOS checks back from his Mac to GitHub Actions. Approved as a mini-PRD.
- **Runner: `xcode-27`.**
  - It's GitHub's only image on macOS 27 (27.0.1, with Xcode 27.0 to 27.2; generally available since 2026-11-23). Snapshot references exist only for `macos-27`, so only this image compares them; `macos-latest` is macOS 26.7.2 and would only render them, as it did before 2026-12-01.
  - It's a standard runner, free on a public repo. `xcode-27-xlarge` is billed: not used.
  - The job selects the newest released Xcode (27.2, as on Ian's Mac), skipping betas.
- **`ci.yml`:**
  - `changes` lists the pull request's files (the same code paths as before); a manual or dispatched run counts as code.
  - `macos` runs `scripts/verify.sh --job macos`, the same script as on the Mac, for code changes only, in parallel with `lint`.
  - `ci-ok` keeps its name, as the ruleset `main: ci-ok required` needs. It's green when `changes` and `lint` passed and, for code, `macos` passed. It no longer reads a `local/check` status.
- **`scripts/verify.sh`:** in GitHub Actions it skips the "contains `origin/main`" check (a pull request run already tests the merge with `main`) and doesn't stop at the Automation Mode check. On the Mac nothing changed.
- **release-please:** its PR is opened or updated with the Actions token, which starts no CI. `release-please.yml` now dispatches `ci.yml` on the PR's branch (the Actions token may start a `workflow_dispatch`, as it already does for `release.yml`), so `ci-ok` lands on the PR's head commit. Not run yet: it runs on the next release PR; closing and reopening the PR still works as a fallback.
- **First run on GitHub (this pull request):**
  - Xcode 27.2 on macOS 27.0.1. The Automation Mode check passed on its own, the snapshots were compared against `macos-27` and passed, and the UI smoke tests ran: 136 s of app tests, 328 s for the whole script;
  - the `macos` job took 5 min 52 s and the whole run 6 min 13 s, in parallel with `lint`. GitHub billed nothing for it.
- **Found on this Mac, not fixed here:** the same run on Ian's Mac failed 6 light snapshots (the Time card and the prompt-cache line, 1–4% of pixels). The renders follow the main display's colour profile, and 16 of the 23 references were recorded through a different display's profile than the one in use today, so saturated bars come out a few levels apart. `main` has the same problem; CI didn't hit it. The fix is to render the snapshots in a fixed colour space and record the references again.
- **`local/check` is out of the gate.** lean-ci's `local-check.sh` and `local-attest.sh` drop out of Kaisha's flow: with the ruleset's no-bypass rule, a local pass can't stand in for `ci-ok` even in an outage. `scripts/verify.sh --job macos` stays, recommended before a push.
- **Docs:** `CLAUDE.md` (Merge rule, commands, gotchas), the local-verify guide (now "The macOS checks"), the releasing guide, PRD §8, §14, §15 and the risk table, README, CONTRIBUTING, the PR template, the `kaisha-docs` skill, and the comments in `ci.yml`, `release.yml`, `release-please.yml` and `verify.sh`.

## 2026-12-04 — Snapshots render in sRGB, whatever the display
- **Asked (Ian):** fix the light snapshots that failed on his Mac after the macOS checks moved back to GitHub.
- **Cause:** the SwiftUI snapshots rendered into `bitmapImageRepForCachingDisplay`, which uses the main display's colour space. 16 of the 23 references had been recorded with an external monitor as the main display, 4 on the built-in Display P3 screen and 3 (the SpriteKit office and waiting room) in sRGB. On a different display, saturated colours came out a few levels apart, beyond the tolerance: the Time card's bars and the prompt-cache line failed by 1–4% of pixels.
- **Fix:** `Snapshot.render` draws into an explicit 8-bit sRGB bitmap (`sRGBBitmap(size:)`), so the pixels are the theme's own sRGB values on any display. The 20 SwiftUI references were recorded again; the 3 SpriteKit ones came out byte-identical, as that path was already display-independent. Every reference is now tagged sRGB, and the Time card's warning bar is exactly `0xB07A12`.
- **Verified:** `scripts/verify.sh --job macos` on Ian's Mac (built-in display): 27 of 27 app tests pass, none skipped; CI's `macos` job on `xcode-27` compares the same references.
- **Docs:** the local-verify guide (Limits) and the agent guide's snapshot gotcha.

## 2026-12-05 — Secrets and vulnerability check
- **Asked (Ian):** run a security and vulnerability check, and make sure no secrets, env files or cookies holding keys, passkeys or passcodes are in the repository.
- **Secrets — nothing found:**
  - gitleaks 8.30.1 over all 51 commits on every ref: clean.
  - gitleaks over the working folder, the git-ignored files included (`Config/Local.xcconfig`, `build/`, `.build/`): clean. `Config/Local.xcconfig` holds only the signing team and style, and stays ignored.
  - No env, cookie, key, certificate, keychain, provisioning or `.netrc` file was ever committed. The one ignored-later file in history, `.mcp.json` (added in #23, removed in #45), held only the public tracker MCP URL.
  - A wider search of every added line for passwords, passcodes, tokens, API keys and private keys finds only test fixtures with made-up values.
  - Public GitHub text: every PR and issue body, comment and review comment is clean, and the logs of all 116 Actions runs are clean, with no personal paths or email in them.
  - GitHub holds no Actions secrets, variables, environments, deploy keys, releases or artifacts yet.
- **Code that could touch keys:** no Keychain, cookie or credential reads in the app, bridge, widget or scripts. The limit check strips `ANTHROPIC_API_KEY` and `ANTHROPIC_AUTH_TOKEN` from its child's environment. `release.yml` signs in a temporary keychain that it deletes, only on version tags.
- **Vulnerabilities — nothing found:**
  - osv-scanner 2.7.1 over `Config/Package.resolved` (Sparkle 2.10.1, swift-argument-parser 1.8.2): no known vulnerabilities.
  - Semgrep 1.166.0 with the default, GitHub Actions and secrets rule packs: 0 results over 447 files.
  - Workflows: every action pinned to a commit SHA, read-only default token, no `pull_request_target`, no untrusted event text in `run:` steps, and first-time contributors need approval.
- **Hardening in this change:**
  - `.gitignore` also ignores `*.p8`, `*.pem`, `*.key`, `*.pfx`, keychains, `.netrc`, `*.har` and cookie files. No tracked file matches the new rules.
  - `ci.yml`'s `lint` checkout no longer keeps the token in `.git/config`, where the third-party linter images could read it.
- **GitHub settings (Ian's OK, 2026-12-05):** now on.
  - Secret scanning, with push protection: GitHub refuses a push that contains a known secret format. 0 alerts.
  - Dependabot alerts: 0 alerts. The dependency graph lists Sparkle 2.10.1, Swift Argument Parser 1.8.2 and the two pinned actions, so the alerts cover the app's pins that version updates can't read.
  - Still off: non-provider patterns, validity checks and Dependabot security-update PRs.
