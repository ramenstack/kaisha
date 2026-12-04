# Kaisha — Implementation Plan

> Auto-generated from PRD.md on 2026-11-16.
> Run `/build` in Claude Code to implement steps automatically.
> The `/build` skill reads these checkboxes to track progress and resumes from the first `[ ]`.
> Steps prefixed `[MANUAL]` need Ian; `[SPIKE]` steps produce a short finding in `docs/progress-log.md` and may update the PRD's Open Questions.
> Rule for every step: tests must never touch the real `~/.claude` — use the `KAISHA_CLAUDE_ROOT` and `KAISHA_HOME` overrides with temp dirs.

---

## Progress Tracking

### Phase 0 — Foundation
**Exit criteria:** A user can launch Kaisha and, within 3 seconds, see every live local Claude Code session at its own desk with a correct busy/waiting/idle state, and the menu bar shows how many need them. ✓ Complete (2026-11-16; manual spike follow-ups in progress log "Needs Ian")

- [x] [MANUAL] Create GitHub repository and clone locally (`denismapa/kaisha`, private — done 2026-11-16)
- [x] ✓ completed 2026-11-16 [MANUAL] Install tooling: `brew install xcodegen swiftlint gitleaks pre-commit create-dmg` (or `brew bundle` once the Brewfile exists); open Xcode 27.2 once to accept the license
- [x] ✓ completed 2026-11-16 Add `Brewfile`, `.editorconfig`, `.gitattributes`, `.swiftlint.yml`, `.swift-format`, `.pre-commit-config.yaml` (gitleaks, swift format, SwiftLint, commitlint) and `scripts/bootstrap.sh`; run `pre-commit install`
- [x] ✓ completed 2026-11-16 Create the `Packages/KaishaCore` Swift package (Swift 6 language mode, strict concurrency) with the empty module layout from PRD §10 and one passing Swift Testing test
- [x] ✓ completed 2026-11-16 Write `project.yml` (XcodeGen 2.46.0) with targets: `Kaisha` (macOS 15, LSUIElement, hardened runtime), `KaishaWidget` (WidgetKit extension stub), `kaisha-bridge` (command-line tool), linked to `KaishaCore`; App Group `$(TeamIdentifierPrefix)com.ianmapa.kaisha`; add the generated `.xcodeproj` to `.gitignore`
- [x] ✓ completed 2026-11-16 Add Claude Code project tooling per PRD §18: `.claude/agents/` (security-reviewer, swift-test-writer, sprite-integrator), `.claude/commands/` (simulate, capture-fixtures, release-check), and a `PostToolUse` hook that runs `swift format --in-place` on edited `*.swift` files
- [x] ✓ completed 2026-11-16 Add `.github/workflows/ci.yml` (lint on ubuntu; `core-tests` + `app-build` on macos-26 with path filters, cancel-in-progress), `.github/dependabot.yml` (swift + github-actions, weekly), `CODEOWNERS`
- [~] MANUAL: widget-on-desktop check needs Ian (app→App Group write verified; see progress log) — [SPIKE] S5: verify the App Group container is readable by the widget with the local dev signing identity on macOS 15+ without a prompt; record the result
- [x] ✓ completed 2026-11-16 Implement `Paths` + `ClaudeRoot` (default `~/.claude`, `CLAUDE_CONFIG_DIR`, `KAISHA_CLAUDE_ROOT` override) with tests
- [x] ✓ completed 2026-11-16 [MANUAL] Run `scripts/capture-fixtures.sh` (written in the next step) once while 3+ sessions run, including one waiting on a permission prompt
- [x] ✓ completed 2026-11-16 Write `scripts/capture-fixtures.sh`: copy `sessions/*.json` (excluding `*.key`), `claude agents --json` output and transcript slices into `Packages/KaishaCore/Tests/KaishaCoreTests/Fixtures/`, redacting paths, names, commands and content
- [x] ✓ completed 2026-11-16 Implement the `RegistryEntry` tolerant decoder + `RegistryWatcher` (FSEvents on `sessions/`, liveness via `kill(pid,0)` + `procStart`) with fixture tests (create, update, delete, dead pid, unknown fields)
- [x] ✓ completed 2026-11-16 Implement the `AgentsSnapshot` decoder + `AgentsPoller` (`ProcessRunner` with argv, 10 s interval, debounced trigger on registry change, CLI-missing fallback) with fixture tests
- [x] ✓ completed 2026-11-16 Implement the `Activity` enum, `ActivityClassifier` (agents/registry mapping per PRD §9.4) and the v0 `StateEngine` actor (precedence + freshness windows + transient expiry) with table-driven tests
- [x] ✓ completed 2026-11-16 Implement `DeskAllocator` (stable desk per session, front-first fill, 12 desks, overflow count, persisted `desks.json`) with tests
- [x] ✓ completed 2026-11-16 Implement `Store` (`@MainActor @Observable`) wiring sources → engine → store diffs
- [x] ✓ completed 2026-11-16 Build `MenuBarExtra` with a template icon, needs-you badge, and dropdown session list (state glyph, name, project, time in state) + Open Office / Settings / Quit
- [x] ✓ completed 2026-11-16 Build `OfficePanel` (non-activating `NSPanel`, always-on-top toggle, all Spaces, draggable, position persisted per display, scale 1×/2×/3×)
- [x] ✓ completed 2026-11-16 Build `OfficeScene` + `IsoGrid` (64×32 tiles, 480×320 canvas, nearest-neighbor) with `PlaceholderArt`: floor, walls, bucho desk, 12 desks
- [x] ✓ completed 2026-11-16 Build `SalarymanNode` placeholder (colored block figure, tie color hashed from project) + `BubbleNode` ("!", "?", "…", Zzz) + name plate; animate desk ↔ bucho-desk walks for `needsPermission`
- [x] ✓ completed 2026-11-16 Add empty-office state ("No one's at work yet") and a `~/.claude` missing hint
- [~] MANUAL: needs Ian to test claude:// (Kaisha must not open URLs in live sessions) — [SPIKE] S1: test whether `claude://` can open a specific desktop Code session; record findings + decision
- [~] MANUAL: bridge latency measured (p95 4.6 ms); live-hook checks need Ian — [SPIKE] S2: hook config — `~` expansion in `command`, `async` support, confirm that empty stdout from `PermissionRequest`/`PreToolUse` command hooks is a no-op, measure the cost of spawning a minimal Swift binary (p95); record findings
- [x] ✓ completed 2026-11-16 [SPIKE] S3: prototype `kaisha-statusline.sh` against Ian's current `statusline-command.sh`; confirm byte-identical output and measure added latency
- [~] MANUAL: needs Ian to start an IDE-extension session — [SPIKE] S4: start a session from the VS Code / JetBrains extension; check whether it appears in `~/.claude/sessions` and `claude agents --json`
- [x] ✓ completed 2026-11-16 Verify the Phase 0 exit criteria manually with 3+ real sessions; log the result in `docs/progress-log.md`

### Phase 1 — Core Features
**Exit criteria:** The end-to-end primary journey works on Ian's Mac in daily use: an agent asks for permission → Kaisha shows it within 1 s (Enhanced) → one click focuses that session; plan limits, tokens/cost and PR status are visible. ✓ Built and verified end-to-end on Ian's Mac (2026-11-16, `scripts/e2e-check.sh`: needs-you in 108 ms; limits, tokens/cost and PR status shown). Remaining: Ian's own daily-use dogfooding with Enhanced Mode enabled and the live click-to-focus check (`[~]` below).

**Transcripts & usage (FR-3, FR-15)**
- [x] ✓ completed 2026-11-16 Implement `TranscriptTailer` (per-session cursor: path + inode + offset, `cursors.json`, rotation/truncation handling, 2 MB/s first-scan cap, utility QoS)
- [x] ✓ completed 2026-11-16 Parse assistant records → `UsageDelta` (dedupe by `message.id` + `requestId`, `isSidechain` aware) and the in-flight `tool_use` → best-effort activity; fixture tests
- [x] ✓ completed 2026-11-16 Add `PriceTable.json` (per-model input/output/cache-write/cache-read per MTok) + `PriceTable` loader with an unknown-model fallback (tokens only)
- [x] ✓ completed 2026-11-16 Implement the `UsageEngine` actor: per-session totals, `DailyUsage` ledger (`usage-ledger.json`, 400-day retention), today + 7-day aggregates; tests for cost math and dedup

**Enhanced Mode (FR-6 – FR-11)**
- [x] ✓ completed 2026-11-16 Implement `Frame` codec (length-prefixed JSON, 256 KB cap, envelope v1) + tests
- [x] ✓ completed 2026-11-16 Implement `UnixSocketServer` (`~/.kaisha/run/ingest.sock`, dir `0700`, `umask 077`, `getpeereid` uid check, bounded queue with critical-event priority, write-only) + tests (wrong uid, oversized, malformed, flood)
- [x] ✓ completed 2026-11-16 Implement `kaisha-bridge hook` (read ≤ 256 KB stdin, send a frame within a 150 ms budget, **no stdout**, exit 0 always) + contract test asserting empty stdout for every hook fixture
- [x] ✓ completed 2026-11-16 Implement `kaisha-bridge statusline`, `doctor`, `version`
- [x] ✓ completed 2026-11-16 Write `Bridge/kaisha-statusline.sh` (POSIX sh: buffer stdin, background-send to the bridge, run the original command with identical stdin, pass stdout/exit code through; works if the bridge is missing) + integration test comparing output to the original byte for byte
- [x] ✓ completed 2026-11-16 Implement `SettingsMerger` (owned-entry tagging by `~/.kaisha/bin/` path, preserve all other keys/hooks, wrap/unwrap `statusLine`) with golden-file tests (empty file, existing hooks, existing statusLine with padding, JSONC/invalid → refuse)
- [x] ✓ completed 2026-11-16 [SPIKE] S2 (deferred from Phase 0): in the staged sandbox, run `claude --permission-mode default`, trigger a permission prompt, and confirm `~/.kaisha/spike/hooks.log` records SessionStart, UserPromptSubmit, PreToolUse, PermissionRequest, PostToolUse and Stop with `async: true` hooks, and that the prompt behaves normally
- [~] MANUAL: needs a VS Code extension session (instructions in progress log, "Needs Ian") — [SPIKE] S4 (deferred from Phase 0): start a Claude Code session from the VS Code extension; check `~/.claude/sessions` + `claude agents --json` for it and record its `entrypoint`
- [x] ✓ completed 2026-11-16 Implement `EnhancedModeInstaller` + `BackupStore` (copy the bridge + wrapper to `~/.kaisha/bin/`, timestamped backup, atomic write, re-parse validation, auto-restore on failure, symlink/managed-policy refusal) + idempotence tests
- [x] ✓ completed 2026-11-16 Implement uninstall (in-app + `kaisha-bridge uninstall`), restoring the original `statusLine`; test that install → uninstall leaves settings semantically equal to the original
- [x] ✓ completed 2026-11-16 Build `EnhancedModeView` (explanation, exact diff preview, Enable/Disable, backup path, "restart running sessions" note)
- [x] ✓ completed 2026-11-16 Map hook events → activities in `ActivityClassifier` (full PRD §9.4 table incl. `AskUserQuestion`, `ExitPlanMode`, compaction, subagents, `StopFailure`, quota notifications) + table-driven tests
- [x] ✓ completed 2026-11-16 Implement `Redactor` (basename for files, program name for Bash, host for URLs; privacy setting `off`/`redacted`/`full`) + tests with secret-looking inputs

**Waiting on PR (FR-12, FR-13)**
- [x] ✓ completed 2026-11-16 Implement `PRWatcher` (status line `pr` first, else `gh pr list --head <branch>` in cwd; `gh pr view` every 60 s while idle; global 1 call per 10 s; `gh` missing/unauthenticated → disabled + hint) with a fake `gh` on `PATH` in tests
- [x] ✓ completed 2026-11-16 Add the `waitingOnPR` activity with CI/review badges; merge → bow + clear

**Usage UI (FR-14 – FR-16)**
- [x] ✓ completed 2026-11-16 Build `TimeCardView` (5-hour + weekly bars, reset countdowns, "as of" staleness, Enhanced-off CTA) + snapshot tests
- [x] ✓ completed 2026-11-16 Build `ExpenseSlipView` (today / 7 days / per session / per model, "API-equivalent estimate" label) + snapshot tests
- [x] ✓ completed 2026-11-16 Add 80%/95% threshold notifications (once per limit window, opt-in)

**Office & interaction (FR-17 – FR-26)**
- [x] ✓ completed 2026-11-16 Implement `AnimationCatalog` (Activity → atlas frame names per the art spec, fps, loop/once, fallback to placeholder) so final art drops in without code changes
- [x] ✓ completed 2026-11-16 Animate every activity with placeholder art per PRD §9.5 (copier, filing cabinet, tea, nap, bow, sweat, shredder, clock, elevator walk-in/out)
- [x] ✓ completed 2026-11-16 Pause rendering when the panel is hidden/occluded; cap at 30 fps; Reduce Motion → static poses
- [x] ✓ completed 2026-11-16 Build `SessionCardView` hover card (FR-22) + keyboard Space to show
- [x] ✓ completed 2026-11-16 Decode `hostSessionId` in `RegistryEntry` (validate `^local_[A-Za-z0-9-]{1,64}$`) + fixture test
- [x] ✓ completed 2026-11-16 Implement `SessionFocuser` + `TerminalFocusers`: tmux (argv), Terminal.app + iTerm2 by TTY via `NSAppleEventDescriptor` parameters, parent-PID app activation, desktop sessions via `claude://code/continue?session=<hostSessionId>` (confirmed by Spike S1) with Claude.app activation as fallback, fallback toast + copy session id
- [x] ✓ completed 2026-11-16 Add the right-click menu (Focus, Open PR, Reveal Project, Copy Session ID, Rename Label, Pin Desk)
- [x] ✓ completed 2026-11-16 Implement `AlertCenter`: desk lamp + bubble immediately, badge, optional notification after a 3 s debounce with a Focus action, optional sound, CI-failed alerts (FR-25, FR-26)
- [x] ✓ completed 2026-11-16 Add VoiceOver labels per desk and arrow-key navigation (FR-19)

**Widget (FR-27)**
- [x] ✓ completed 2026-11-16 Implement `SnapshotWriter` (debounced 2 s, App Group `snapshot.json`, schema v1, no paths/targets) + throttled `WidgetCenter.reloadTimelines`
- [x] ✓ completed 2026-11-16 Build widget Small / Medium / Large views + `Provider` (15 min timeline, "as of" label) + snapshot tests
- [x] ✓ completed 2026-11-16 Implement `kaisha://focus|open|settings` URL handling with validation

**Settings, diagnostics, simulator (FR-28 – FR-30)**
- [x] ✓ completed 2026-11-16 Build `SettingsView` (launch at login via `SMAppService`, Claude roots, notifications/sound, panel behavior, nap threshold, privacy)
- [x] ✓ completed 2026-11-16 Build `DiagnosticsView` (per-source health, last 200 events metadata, time-to-notice histogram, Copy diagnostics redacted)
- [x] ✓ completed 2026-11-16 Build the office simulator: `Simulator/all-states.json`, `Simulator/busy-morning.json` + `SimulatorController` (Debug + ⌥-click) + `/simulate` command
- [x] ✓ completed 2026-11-16 Add `Tests/Accuracy` scripted 50-transition timeline (zero-config ≥ 85%, Enhanced ≥ 95%)
- [~] MANUAL: Ian enables Enhanced Mode and dogfoods 3 days (see progress log, Needs Ian) — [MANUAL] Enable Enhanced Mode on Ian's machine, dogfood for 3 days, log issues in `docs/progress-log.md`
- [x] ✓ completed 2026-11-16 Verify the Phase 1 exit criteria; update the README with setup, Enhanced Mode, and uninstall instructions

### Phase 1.1 — Polish
**Exit criteria:** Kaisha is stable, tested, and usable daily without frustration, installed from a notarized DMG with auto-updates. ✗ Not complete
**Status (2026-11-17):** every step is done or marked manual, and everything is verified up to the signing steps. The notarized-DMG install with auto-updates waits on Ian's Developer ID, Sparkle keys and appcast host (progress log, "Phase 1.1 · D … Needs Ian").

- [~] MANUAL: Produce final art with `docs/art/prompt-guide.md` (tileset, props, salaryman base + all animations, UI overlays, app icon, menu bar icon) — steps in the progress log, "Phase 1.1 · A … Needs Ian"
- [x] ✓ completed 2026-11-17 Write `scripts/check-sprites.sh` (names, frame sizes, anchor, palette indices vs. the art spec) + run it in CI when `App/Resources/Sprites/**` changes
- [x] ✓ completed 2026-11-17 Import the atlases; implement the palette-swap shader (hair/suit/tie indices) for per-project ties
- [x] ✓ completed 2026-11-17 Day/dusk/night skyline following the local clock
- [x] ✓ completed 2026-11-17 Onboarding flow (what Kaisha reads, Enhanced Mode offer, permissions explained lazily)
- [x] ✓ completed 2026-11-17 Sounds (hanko thump, chime) behind a setting
- [x] ✓ completed 2026-11-17 Daily office report export (CSV + Markdown: sessions, hours per state, tokens, cost)
- [x] ✓ completed 2026-11-17 Performance audit: 16 synthetic sessions × 50 events/s for 10 min within the PRD §7 budgets; fix regressions
- [x] ✓ completed 2026-11-17 Accessibility audit: VoiceOver walk-through, keyboard-only, Reduce Motion/Transparency, contrast
- [x] ✓ completed 2026-11-17 Complete snapshot + XCUITest smoke suites; audit all empty/error states
- [~] MANUAL: Enroll in the Apple Developer Program; create a Developer ID Application certificate and an App Store Connect API key for notarytool — steps in `docs/guides/releasing.md`
- [~] MANUAL: Generate the Sparkle EdDSA key pair; store the private key in the Keychain + GitHub `release` environment secrets — steps in `docs/guides/releasing.md`
- [x] ✓ completed 2026-11-17 Add `.github/workflows/release.yml` (release-please, archive, sign, notarize, staple, create-dmg, a signed appcast from `scripts/release/appcast.py`, GitHub Release) + `scripts/release.sh`
- [x] ✓ completed 2026-11-17 Integrate Sparkle 2.10.1 (beta + stable channels)
- [x] ✓ completed 2026-12-02 Notifications that reach you: Settings → Alerts shows whether macOS delivers them (permission, an unsigned build, the last error) with the fix and a test notification; permission is asked at launch; `scripts/release.sh --local` makes a team-signed DMG for this Mac
- [x] ✓ completed 2026-12-02 A Time card for desktop-app users: opt-in limit checks (a small headless Haiku request, ADR-0007) as a second source of plan limits, with honest card states, a Settings toggle and a Diagnostics line
- [x] ✓ completed 2026-12-02 The Time card says when each limit resets as well as how long until then ("resets 11:10 PM · in 2h 39m", "resets Fri 2:00 AM · in 1d 5h 30m"), and so do limit notifications (requested by Ian)
- [x] ✓ completed 2026-12-03 A refresh button on the Time card: re-reads the local sources now, and runs a limit check only if 15 minutes have passed since the last check and reading; sooner, the card says when the next may run (requested by Ian)
- [~] MANUAL: Install the notarized DMG on a clean macOS user account; verify Gatekeeper, App Group, Enhanced Mode, uninstall — steps in `docs/guides/releasing.md`

### Phase 2 — Scale / Open source
**Exit criteria:** Kaisha is free and open source in a public repository, installs from a notarized DMG or Homebrew with auto-updates, and has a support policy and a privacy statement. ✗ Not complete

- [x] ✓ completed 2026-11-26 Close Session for background sessions: `claude stop <id>` after confirmation, from the office and menu bar (FR-31, ADR-0005; requested by Ian)
- [x] ✓ completed 2026-11-27 Click a session in the menu bar list to go to its window, the same focus as the office (FR-21, FR-23; requested by Ian)
- [x] ✓ completed 2026-11-27 Waiting room: sessions quiet 12 h+ leave their desks; any activity brings them back (FR-32; requested by Ian)
- [x] ✓ completed 2026-11-27 Waiting Room window (2F lounge, thresholds, list), removal after 48 h there, desks by activity near the windows, and the 2F/3F floor art prompts (FR-32, FR-33; requested by Ian)
- [x] ✓ completed 2026-11-29 Prompt-cache countdown on the session card, from the transcript, so desktop-app sessions get it too (FR-34; requested by Ian)
- [x] ✓ completed 2026-11-28 Free and open source: no pricing, trial or license activation. `LICENSE` (MIT), `LICENSE-ASSETS.md` (CC BY 4.0), `TRADEMARKS.md`, `THIRD_PARTY_NOTICES.md`, `CONTRIBUTING.md` (DCO), ADR-0006 (decided by Ian)
- [x] ✓ completed 2026-11-29 No sprite covers another: office and waiting room re-laid out so no plate, bubble or character covers another, checked over every desk, state and spot, and walks follow the aisles without bumping anyone, checked frame by frame (FR-18; requested by Ian)
- [x] ✓ completed 2026-11-30 Docs refreshed and reorganized into eight sections with a new office guide; the docs site moved to Ian's Minimal App II design system; the `kaisha-docs` skill keeps them current; Midjourney prompts rewritten as Markdown for the new office and the waiting room, in a clean, minimal style (requested by Ian)
- [ ] Privacy statement ("Kaisha collects nothing"; what Sparkle and `gh` send) in the README, the site and the About window
- [ ] Ship `LICENSE` and `THIRD_PARTY_NOTICES.md` in the app bundle, with an Acknowledgements view in About (required before the first public release)
- [x] ✓ completed 2026-12-04 [MANUAL] Make the repository public: run gitleaks over the full history first, then turn on private vulnerability reporting (PRD Open Question 9). *2026-12-03: gitleaks over the full history is clean, and private details are out of the tracked files. 2026-12-04: public, with the old commits and pull requests as they are; private vulnerability reporting on, and `ci-ok` required on `main`.*
- [ ] [MANUAL] Optional, later: donations (GitHub Sponsors or similar), as a link in the README and About only
- [ ] Landing page + demo GIF/video from the simulator
- [ ] Homebrew cask
- [ ] Japanese localization (`Localizable.xcstrings`)
- [ ] Kōhai subagent sprites (`SubagentStart`/`SubagentStop`)
- [ ] Skins / sprite packs + per-project character selection
- [ ] Global hotkey to toggle the panel
- [ ] `SessionSource` protocol + adapters for other coding agents (decision: PRD Open Question 7)
- [ ] Approve/deny from Kaisha — dedicated security review + ADR first
- [ ] Opt-in multi-Mac team office (CloudKit) using `machineId`/`rootId` scoping
- [ ] Opt-in crash reporting
- [ ] Support policy + incident response runbook
