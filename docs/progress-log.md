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
  - **Result:** Ian ran `open "claude://code/continue?session=<IBCF-APP hostSessionId>"`, and the app opened **exactly that session**. FR-23 now uses this for desktop sessions, with app activation as the fallback.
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
