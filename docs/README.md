# Docs map

Where Kaisha's documentation lives, and where a new doc goes. Markdown is the source for every doc; `docs/html/` is generated from it.

## Layout

| Path | What it holds | Notes |
|---|---|---|
| `README.md` (repo root) | What Kaisha is, setup, using it, development | Start here |
| `PRD.md` (repo root) | Product requirements: architecture, state model, security, roadmap | Source of truth for decisions |
| `CLAUDE.md` (repo root) | Commands, rules and security boundaries for coding agents | |
| `LICENSE`, `LICENSE-ASSETS.md`, `TRADEMARKS.md`, `THIRD_PARTY_NOTICES.md`, `CONTRIBUTING.md` (repo root) | The licenses (MIT code, CC BY 4.0 art and docs), the name and icon, third-party notices, how to contribute | ADR-0006. Update the notices when a dependency changes |
| `docs/guides/` | How-to guides for using and running Kaisha | One task per guide |
| `docs/implementation-plan.md` | The phased checklist `/build` works through | Path is fixed: `/build` and other tools read it |
| `docs/progress-log.md` | What was built, measured and decided, by date | Path is fixed; a new entry for every change |
| `docs/compliance-roadmap.md` | What's needed before Kaisha goes public | |
| `docs/adr/` | Architecture decision records, `NNNN-short-title.md` | Numbered in order; never renumber |
| `docs/art/` | Art spec and prompts (office and the waiting-room floors), the palette, references, the Midjourney guide | Paths are read by the sprite tools |
| `docs/html/` | Generated HTML site (open `docs/html/index.html`) | Never edit by hand |

## Guides

| Guide | For |
|---|---|
| [Rebuild and relaunch Kaisha](guides/rebuild-and-run.md) | Getting a fix onto your Mac: `scripts/rebuild-and-run.sh` |
| [Enhanced Mode](guides/enhanced-mode.md) | Turning it on, and what each problem message means |
| [Expense slip](guides/expense-slip.md) | Where the cost readout is, and how it's calculated |
| [Waiting room](guides/waiting-room.md) | Desks by activity, the waiting room and its window, removal after 48 h, the settings |
| [Merge on a local pass](guides/local-verify.md) | Running CI's checks on this Mac (`scripts/verify.sh`) and merging on the result |

## Adding or changing a doc

1. Write Markdown in the folder from the table. A how-to goes in `docs/guides/`; a decision gets the next ADR number in `docs/adr/`.
2. A new file also needs a line in `documents()` in `scripts/docs/build.py`, so it appears in the HTML site. ADRs are picked up automatically.
3. Run `scripts/build-docs.sh` and commit `docs/html/` with the Markdown. Pre-commit and CI fail when the HTML is stale.
4. Link it from this map and from the README's Docs table.

The HTML uses Ian's Almanac design system (`scripts/docs/almanac.css`, copied verbatim; layout in `scripts/docs/style.css`).
