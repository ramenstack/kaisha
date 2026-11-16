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
