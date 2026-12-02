# Docs map

Where Kaisha's documentation lives, and where a new doc goes. Markdown is the source of every doc; `docs/html/` is the site generated from it (open `docs/html/index.html`).

## Sections

The site's sidebar groups the docs into these sections, in this order.

| Section | Docs | What they're for |
|---|---|---|
| Start here | [README](../README.md), this map | What Kaisha is, setup, using it, development; where things are |
| Guides | [The office](guides/office.md), [Waiting room](guides/waiting-room.md), [Expense slip](guides/expense-slip.md), [How the expense slip is calculated](guides/expense-slip-calculation.md), [Enhanced Mode](guides/enhanced-mode.md), [Settings and data](guides/settings-and-data.md), [Rebuild and relaunch](guides/rebuild-and-run.md), [Releasing](guides/releasing.md), [Merge on a local pass](guides/local-verify.md) | One task or feature per guide |
| Product | [PRD](../PRD.md) | Requirements, architecture, state model, security, roadmap. The source of truth for decisions |
| Art and design | [Art prompt guide](art/prompt-guide.md), [Midjourney prompts](art/midjourney-prompts.md), [Art references](art/references/README.md), [App design profile](../.claude/design-profile.md) | The art spec and its prompts, and the app UI's look |
| Decisions | [`adr/`](adr/) | Architecture decision records, `NNNN-short-title.md` |
| Delivery | [Implementation plan](implementation-plan.md), [Progress log](progress-log.md), [Compliance roadmap](compliance-roadmap.md) | What's planned, what was done, and what's needed before going public |
| Engineering | [Agent guide (CLAUDE.md)](../CLAUDE.md), [Contributing](../CONTRIBUTING.md) | Commands, rules and security boundaries; how to contribute |
| Open source | [Art, sounds and docs license](../LICENSE-ASSETS.md), [Trademarks](../TRADEMARKS.md), [Third-party notices](../THIRD_PARTY_NOTICES.md) | ADR-0006: MIT code, CC BY 4.0 art and docs, the name and icon reserved |

## Folders

| Path | Holds | Rules |
|---|---|---|
| `docs/guides/` | How-to guides | One task per guide |
| `docs/adr/` | Decision records | Next number in order; never renumber |
| `docs/art/` | Art spec, prompts, palette (`kaisha-palette.gpl`), references | Path is fixed: the sprite tools read it |
| `docs/implementation-plan.md` | The phased checklist `/build` works through | Path is fixed |
| `docs/progress-log.md` | What was built, measured and decided, by date | Path is fixed; a new entry for every change |
| `docs/html/` | The generated site | Never edit by hand |
| `scripts/docs/` | The site builder, its Markdown converter, the design system copy | See below |
| `.claude/skills/kaisha-docs/` | The docs skill: how to keep the docs true, organized and published | Use it after any change |

## Adding or changing a doc

The [docs skill](../.claude/skills/kaisha-docs/SKILL.md) has the full routine. In short:

1. Write Markdown in the folder from the tables above.
2. Add a line to `documents()` in `scripts/docs/build.py` so it appears in the site: source, slug, title, section, one-line blurb. ADRs are picked up automatically.
3. Link it from this map and from the README's Docs table.
4. Run `scripts/build-docs.sh` and commit `docs/html/` with the Markdown. Pre-commit and CI fail when the HTML is stale.

## The site's design

The site uses Ian's **Minimal App II** design system and reads like a library app:
- a sidebar of documents by section, with a filter;
- a titlebar with breadcrumbs and an Auto, Dark or Light switch;
- a reading column;
- a status bar that says where each page comes from.

The parts:
- `scripts/docs/minimal-app/` holds verbatim copies of the system's tokens, stylesheet and icons. Refresh them from the design system; never edit them.
- `scripts/docs/design.py` turns the tokens into CSS variables.
- `scripts/docs/style.css` is the site layer, in the system's tokens only.

The only network request is the system's web fonts (Inter and JetBrains Mono, from Google Fonts). Offline, pages fall back to system fonts.
