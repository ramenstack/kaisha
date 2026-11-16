# Kaisha (会社)

> Your coding agents, at their desks. A native macOS menu bar app and desktop widget that shows every running Claude Code session as a salaryman in an isometric Japanese office — plus your plan usage on a time card.

**Status:** pre-alpha — Phase 0 (foundation) complete: live sessions at desks in a placeholder office, menu bar badge. Phase 1 next. See [`docs/implementation-plan.md`](docs/implementation-plan.md).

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
  | Sweat drop | Error |
  | At the shredder | Compacting context |

- **Menu bar**: a badge with how many agents need you, plus a session list.
- **Time card**: 5-hour and weekly plan usage with reset countdowns, and tokens / estimated cost per session and per day.
- **Widget**: small, medium, and large desktop widgets with an office snapshot and usage bars.
- **One click**: jump to the session's terminal tab or the Claude desktop app.

## Principles

- **Local-only.** Nothing leaves your Mac. No accounts, no analytics.
- **Read-only toward Claude Code.** Kaisha observes; it never approves, sends, or stops anything.
- **Zero-config by default.** Enhanced Mode (per-tool animation + plan limits) is opt-in, shows you the exact `settings.json` diff first, backs it up, and uninstalls cleanly.

## Docs

| Doc | Purpose |
|---|---|
| [`PRD.md`](PRD.md) | Product requirements: architecture, state model, security, roadmap |
| [`docs/implementation-plan.md`](docs/implementation-plan.md) | Phased checklist driven by `/build` |
| [`docs/art/prompt-guide.md`](docs/art/prompt-guide.md) | Art style bible and prompts for producing all sprites and UI |
| [`docs/adr/`](docs/adr/) | Architecture decision records |
| [`docs/compliance-roadmap.md`](docs/compliance-roadmap.md) | What's needed before selling |
| [`docs/progress-log.md`](docs/progress-log.md) | Dated progress notes |

## Requirements (planned)

- macOS 15 Sequoia or later
- Claude Code 2.1.300+ (CLI and/or the Claude desktop app's Code tab)
- Optional: `gh` (GitHub CLI) for PR/CI status

## Development (from Phase 0)

```bash
scripts/bootstrap.sh          # brew bundle, pre-commit install, xcodegen generate
swift test --package-path Packages/KaishaCore
xcodebuild -scheme Kaisha -destination 'platform=macOS' test
```

## Uninstalling Enhanced Mode

In-app: **Settings → Enhanced Mode → Disable**. If the app is already deleted:

```bash
~/.kaisha/bin/kaisha-bridge uninstall
```

Backups of your settings live in `~/Library/Application Support/Kaisha/backups/`.

## License

Proprietary — all rights reserved. See [`LICENSE`](LICENSE).

*Kaisha is an independent project and is not affiliated with or endorsed by Anthropic. "Claude" and "Claude Code" are trademarks of Anthropic, used here only to describe compatibility.*
