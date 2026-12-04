# Kaisha (会社)

> Your coding agents, at their desks. A native macOS menu bar app and desktop widget that shows every running Claude Code session as a salaryman in an isometric Japanese office — plus your plan usage on a time card.

**Status:** pre-alpha.
- Phases 1 and 1.1 are built: the office, opt-in Enhanced Mode, plan limits, tokens and cost, PR status, click to focus, alerts, the widget, Diagnostics, the simulator, and the release pipeline. Only Ian's signing steps remain.
- Phase 2 is under way. Close Session, the waiting room, desks by activity, the prompt-cache countdown and the re-laid-out office have landed.
- The art pipeline is in: script-generated placeholder sprites wait in the atlas for Ian's final art. See [`docs/implementation-plan.md`](docs/implementation-plan.md).

## What it does

- **Office panel**: an always-on-top, animated isometric office. Each live session is an employee at a desk whose pose shows what it is doing:

  | Pose | Meaning |
  |---|---|
  | Typing | Coding |
  | At the copier | Running a command |
  | At the filing cabinet | Reading or searching |
  | Hand on chin, "…" bubble | Thinking |
  | At your desk holding a document for your **hanko** | Needs your permission |
  | Hand raised | Has a question |
  | **Ringi-sho** in the tray, checking watch | Waiting on PR / CI |
  | Sipping tea, or **inemuri** (dozing) | Idle |
  | Bows | Turn done |
  | Red "!!" bubble (a sweat drop in the final art) | Error |
  | At the shredder | Compacting context |
  | At the time clock, ⏱ | Rate-limited |
  | Typing, "×N" bubble | Running N subagents |

  Each prop and your desk take one session at a time; the rest wait at their desks with the same bubble. Sessions in the same project folder wear the same tie colour, and hair and suit vary by session. The city outside the windows follows your local clock: day, dusk, then night. The room, the desks, the bubbles and walking are explained in [`docs/guides/office.md`](docs/guides/office.md).

- **Menu bar**: a badge with how many agents need you, plus a session list. Click a session to go to its window, the same as clicking its salaryman.
- **Desks by activity**: active sessions sit at the window island, the six desks under the windows; sessions quiet for 5 minutes move to the wall island.
- **Waiting room (待合室)**: sessions quiet for 12 hours leave the office for the waiting room, a second floor with its own **Waiting Room** window (menu → **Waiting Room…**): the 2F lounge where they doze, the rules, and a list. After 48 hours there they're removed. Any activity brings them back. Change both thresholds in that window or in Settings → General → Office. See [`docs/guides/waiting-room.md`](docs/guides/waiting-room.md).
- **First run**: a three-page welcome that shows what Kaisha reads, offers Enhanced Mode (nothing is installed until you review and enable it in Settings), and explains which permissions macOS may ask for later and when. Reopen it from the menu's **Welcome Tour…**.
- **Office sounds** (off by default): a chime when a session needs you, and a hanko thump when a permission request is answered. Turn them on in Settings → General → Alerts. The sounds are synthesized by a script; no downloaded audio.
- **Daily office report**: **Export Today's Report…** in the menu writes `kaisha-report-YYYY-MM-DD.csv` and `.md` into a folder you pick. Each session gets hours per state (working, needs you, waiting on PR, idle, blocked), tokens and estimated cost. Hours count only while Kaisha runs. The report holds names, projects, branches and numbers, never prompts or paths.
- **Time card**: 5-hour and weekly plan usage, with when each window resets and how long until then ("resets 11:10 PM · in 2h 39m"). It comes from a terminal session's status line (Enhanced Mode), or, if you work in the desktop app, from a small Claude request Kaisha sends when you turn on **limit checks** (about 1,000 tokens, at most every 15 minutes while you work) ([ADR-0007](docs/adr/0007-plan-limits-from-a-headless-check.md)). The card's refresh button (↻) brings it up to date at once; with limit checks on, it runs one only if 15 minutes have passed since the last, and otherwise says when the next may run.
- **Expense slip (経費)**: click the 会社 icon in the menu bar; it sits under the time card. Today's and the last 7 days' API-equivalent cost and tokens, per model and per session. Where to find it and exactly how it's calculated: [`docs/guides/expense-slip.md`](docs/guides/expense-slip.md).
- **Widget**: small, medium, and large desktop widgets with an office snapshot and usage bars.
- **One click**: jump to the session's terminal tab or the Claude desktop app.

## Principles

- **Local-only.** No data leaves your Mac: no accounts, no analytics. The only network requests are Sparkle's update check, `gh` asking GitHub about your PRs if you have it, and, only if you turn them on, **limit checks**: a one-line Haiku request through your own Claude Code, which carries none of your files or settings.
- **Read-only toward Claude Code.** Kaisha observes; it never approves or sends anything to your sessions. The exceptions are **limit checks**, a separate one-line Haiku request you can turn on for the Time card, and **Close Session…**, which stops a background session with `claude stop` after you confirm ([ADR-0005](docs/adr/0005-close-background-sessions.md)).
- **Zero-config by default.** Enhanced Mode (per-tool animation + plan limits) is opt-in, shows you the exact `settings.json` diff first, backs it up, and uninstalls cleanly.

## Docs

Browse every doc as HTML: open [`docs/html/index.html`](docs/html/index.html). The site is generated from the Markdown below by `scripts/build-docs.sh` and uses Ian's **Minimal App II** design system, in dark or light. [`docs/README.md`](docs/README.md) maps the folder: what lives where, and where a new doc goes. The `kaisha-docs` skill ([`.claude/skills/kaisha-docs/SKILL.md`](.claude/skills/kaisha-docs/SKILL.md)) keeps them current.

| Section | Doc | Purpose |
|---|---|---|
| Guides | [`docs/guides/office.md`](docs/guides/office.md) | **The office**: the two desk islands, your desk, the props, plates and bubbles, walking |
| Guides | [`docs/guides/waiting-room.md`](docs/guides/waiting-room.md) | Waiting room and desks by activity: who moves where, the Waiting Room window, the settings |
| Guides | [`docs/guides/expense-slip.md`](docs/guides/expense-slip.md) | **Expense slip: where to find it and how cost is calculated**, and the prompt-cache countdown |
| Guides | [`docs/guides/expense-slip-calculation.md`](docs/guides/expense-slip-calculation.md) | Every rule of the expense slip's calculation, checked against the code, with worked examples and known limits |
| Guides | [`docs/guides/enhanced-mode.md`](docs/guides/enhanced-mode.md) | Turning on Enhanced Mode, and what to do when it won't |
| Guides | [`docs/guides/settings-and-data.md`](docs/guides/settings-and-data.md) | Every setting, every file Kaisha keeps, and how to start fresh |
| Guides | [`docs/guides/rebuild-and-run.md`](docs/guides/rebuild-and-run.md) | **Rebuild from main and relaunch Kaisha** (`scripts/rebuild-and-run.sh`) |
| Guides | [`docs/guides/releasing.md`](docs/guides/releasing.md) | How a signed release runs, and the one-time setup |
| Guides | [`docs/guides/local-verify.md`](docs/guides/local-verify.md) | The macOS checks: on GitHub for every code PR, and the same script on your Mac before pushing |
| Product | [`PRD.md`](PRD.md) | Product requirements: architecture, state model, security, roadmap |
| Art and design | [`docs/art/prompt-guide.md`](docs/art/prompt-guide.md) | Art style bible, locked spec and prompts for every sprite, tile, prop and UI screen |
| Art and design | [`docs/art/midjourney-prompts.md`](docs/art/midjourney-prompts.md) | The same prompts adapted for Midjourney, with copy buttons and a checklist in the site |
| Art and design | [`docs/art/references/README.md`](docs/art/references/README.md), [`.claude/design-profile.md`](.claude/design-profile.md) | How reference images are named; the app UI's colours, type and components |
| Decisions | [`docs/adr/`](docs/adr/) | Architecture decision records |
| Delivery | [`docs/implementation-plan.md`](docs/implementation-plan.md), [`docs/progress-log.md`](docs/progress-log.md), [`docs/compliance-roadmap.md`](docs/compliance-roadmap.md) | The phased checklist driven by `/build`, dated progress notes, what's needed before going public |
| Engineering | [`CLAUDE.md`](CLAUDE.md), [`CONTRIBUTING.md`](CONTRIBUTING.md) | Commands, rules and security boundaries for coding agents; how to contribute (DCO) |
| Open source | [`LICENSE-ASSETS.md`](LICENSE-ASSETS.md), [`TRADEMARKS.md`](TRADEMARKS.md), [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) | The art and docs license, the name and icon, third-party licenses |

## Requirements

- macOS 15 Sequoia or later
- Claude Code 2.1.300+ (the CLI and/or the Claude desktop app's Code tab)
- Optional: `gh` (GitHub CLI), signed in, for PR and CI status

## Setup

1. Build and run Kaisha (see Development). A 会社 icon appears in the menu bar and the office panel opens.
2. Every running Claude Code session takes a desk, with no setup.
   - Tokens and cost appear right away for live sessions. The full 7-day history fills in over a few minutes on first launch: Kaisha reads transcripts at 2 MB/s at low priority.
3. Optional: add the **Kaisha Office** widget (right-click the desktop → Edit Widgets) in small, medium or large.

**Getting updates:** Kaisha has no installer yet. After a fix merges, run `scripts/rebuild-and-run.sh`: it pulls `main`, rebuilds and relaunches Kaisha. See [`docs/guides/rebuild-and-run.md`](docs/guides/rebuild-and-run.md).

### Enhanced Mode (optional)

Without it, Kaisha polls `claude agents` every 10 s (every 2 s while a session needs you), so a short permission prompt can still come and go unseen. Enhanced Mode adds background hooks and a status line wrapper. With it:
- you're notified of a permission prompt within a second;
- you see exactly what each session is doing (file, program or host);
- you get your plan limits and live per-session cost.

1. **Settings… → Enhanced Mode** (or **Enable Enhanced Mode…** on the time card), review the exact `settings.json` change, then click **Enable Enhanced Mode**.
2. Restart running sessions so they pick up the hooks.

Won't turn on? See [`docs/guides/enhanced-mode.md`](docs/guides/enhanced-mode.md).

What it changes:
- Every hook is `async: true`, so it can't block, approve or change a session.
- The bridge prints nothing and always exits 0.
- Your own status line still renders exactly as before.
- Your settings are backed up first; backups are kept in `~/Library/Application Support/Kaisha/backups/`.

### Using it

- **Hover** a salaryman for the session card: project, branch, activity, model, context, tokens, cost, how long the prompt cache stays warm, and PR.
- **Click** to jump to the session: its Terminal/iTerm2 tab, its tmux pane, or the exact session in the Claude desktop app.
- **Right-click** for Focus, Open PR, Reveal Project, Copy Session ID, Rename Label and Pin Desk, plus **Close Session…** for a background session.
- **Close a background session** (`claude --bg`): right-click it in the office, or in the menu bar list, and choose **Close Session…**. Kaisha asks first, then runs `claude stop <id>`. The conversation is kept; `claude attach <id>` or `claude --resume` opens it again. Clicking a background session copies `claude attach <id>`. Terminal and Desktop sessions close where they run; Kaisha never stops them.
- **Keyboard:** click the office, then use the arrow keys, Return (focus), Space (card) and Esc (hide the card).
- **Alerts:** notifications, sound and plan-limit alerts are off by default. Turn them on in **Settings → General → Alerts**. A line there tells you when macOS won't show them (permission off, or an unsigned build) and offers the fix, with a test notification.
- **Diagnostics…** in the menu shows each data source's health and recent events. **Copy diagnostics** produces a report with no names, paths or content.

## Uninstalling Enhanced Mode

In-app: **Settings → Enhanced Mode → Disable Enhanced Mode**. That removes exactly Kaisha's hook entries and restores your original status line. If the app is already deleted:

```bash
~/.kaisha/bin/kaisha-bridge uninstall
```

`~/.kaisha/bin/kaisha-bridge doctor` shows what's installed. Backups of your settings live in `~/Library/Application Support/Kaisha/backups/`.

## Development

```bash
scripts/bootstrap.sh                                   # brew bundle, pre-commit install, Config/Local.xcconfig, xcodegen generate
scripts/rebuild-and-run.sh                             # pull main, build Debug, relaunch Kaisha
swift test --package-path Packages/KaishaCore          # Core tests (fast)
xcodegen generate && xcodebuild -scheme Kaisha -destination 'platform=macOS' build
xcodebuild -scheme Kaisha -destination 'platform=macOS' test CODE_SIGNING_ALLOWED=NO -only-testing:KaishaTests
scripts/lint.sh                                        # SwiftLint + swift format lint
scripts/build-docs.sh                                  # rebuild the docs site (docs/html)
scripts/test-bridge-contract.sh <Kaisha.app>/Contents/Helpers/kaisha-bridge
scripts/test-statusline-wrapper.sh <Kaisha.app>/Contents/Helpers/kaisha-bridge
scripts/e2e-check.sh <Debug Kaisha.app>                # isolated end-to-end check (fake session, real bridge)
scripts/desk-zones-check.sh <Debug Kaisha.app> [dir]   # isolated live check: desks by activity, waiting room
scripts/verify.sh [--job lint|macos]                    # CI's checks on your Mac: macOS checks + lint (docs/guides/local-verify.md)
```

Dev and test runs never touch the real `~/.claude`. Set `KAISHA_HOME` and `KAISHA_CLAUDE_ROOT` to temp dirs. Debug-build helpers:
- `KAISHA_SIMULATOR_TIMELINE=$PWD/Simulator/all-states.json` (an absolute path) replays a scripted office: `all-states`, `busy-morning` or `full-house` (every desk full, 2 in the break room, 10 waiting). Or use `/simulate`, the menu's Simulator row, or hold ⌥ in release builds;
- `KAISHA_DEBUG_RENDER=<png>` renders the office offscreen; `KAISHA_DEBUG_RENDER_WAITING=<png>` opens the Waiting Room window and renders its floor;
- `KAISHA_DEBUG_REDUCE_MOTION=1` makes moves instant and poses still, for renders;
- `KAISHA_DEBUG_GALLERY=<dir>` renders the settings, menu, cards and widgets in light and dark;
- `KAISHA_DEBUG_SKY=day|dusk|night` pins the window skyline;
- `KAISHA_DEBUG_ONBOARDING=1` shows the welcome again;
- `KAISHA_DEBUG_REPORT=<dir>` exports today's report into `<dir>` about 20 s after launch.

Quality gates:
- `python3 -I -B scripts/perf/audit.py --app <Release Kaisha.app>` measures every PRD §7 budget. It runs 16 fake sessions at 50 hook events/s through the real bridge, then a typical office and a hidden panel, fully isolated.
- `python3 -I -B scripts/a11y/contrast.py` checks every design-token pairing against WCAG 2.2 AA.
- The `KaishaTests` suite covers SwiftUI surfaces and the office scene in light and dark (snapshots), plus the office checks: no sprite covers another, and walks follow the aisles frame by frame (`OfficeLayoutOverlapTests`, `OfficeOverlapTests`, `OfficeAisleTests`, `OfficeWalkTests`).
- The `KaishaUITests` smoke suite covers onboarding and the office's VoiceOver labels; it runs in CI's macOS job and in `scripts/verify.sh --job macos`, which on your Mac needs macOS Automation Mode.

Art: `scripts/check-sprites.sh` validates `App/Resources/Sprites` against [`docs/art/prompt-guide.md`](docs/art/prompt-guide.md), and `python3 -I -B scripts/sprites/generate_placeholders.py` regenerates the placeholder frames. It never overwrites final art. `python3 -I -B scripts/sounds/synthesize.py` regenerates the office sounds in `App/Resources/Sounds/`.

## Releases

Kaisha ships as a notarized DMG with Sparkle 2 updates (stable and beta channels; Settings → General → Updates).
- `scripts/release.sh --unsigned` does a local dry run: a universal app, a DMG and an appcast entry. An unsigned app can't show notifications or share the widget's App Group, so to install a DMG on your own Mac use `scripts/release.sh --local`, signed with your development team (`Config/Local.xcconfig`).
- Real releases go through release-please (run by hand), then `.github/workflows/release.yml`. That workflow signs with Developer ID, notarizes, staples, signs the appcast (EdDSA) and publishes, gated by the `release` environment's approval.
- The one-time setup (certificates, keys, secrets, the public appcast host) is in [`docs/guides/releasing.md`](docs/guides/releasing.md).

## License

Kaisha is free and open source ([ADR-0006](docs/adr/0006-free-and-open-source.md)):

- **Code:** [MIT](LICENSE).
- **Art, sounds and docs:** [CC BY 4.0](LICENSE-ASSETS.md). Reuse them with credit.
- **The name and icon:** not licensed; forks rename. See [`TRADEMARKS.md`](TRADEMARKS.md).
- **Third-party code:** [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).

There's no price, trial or license key. Contributions are welcome once the repository is public: see [`CONTRIBUTING.md`](CONTRIBUTING.md).

*Kaisha is an independent project and is not affiliated with or endorsed by Anthropic. "Claude" and "Claude Code" are trademarks of Anthropic, used here only to describe compatibility.*
