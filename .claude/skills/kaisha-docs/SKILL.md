---
name: kaisha-docs
description: Update and organize Kaisha's documentation and publish it as the docs site in Ian's Minimal App II design system. Use after any change that alters what Kaisha does, how it's run, the office layout or the art, and whenever Ian says "update the docs", "organize the docs", "refresh the docs site", "rebuild docs/html" or "docs in Minimal App II", even without the word skill. When the office or waiting room changes, it also updates the art prompts and Midjourney prompts.
---

# Kaisha docs: keep them true, organized and published

Markdown in the repo is the source of every doc. `scripts/build-docs.sh` turns it into the static site in `docs/html/`, which uses Ian's **Minimal App II** design system. Pre-commit and CI fail when `docs/html/` is stale.

## 1. Find what changed

- Run `git diff --stat main...HEAD` and read the newest entries in `docs/progress-log.md`.
- List every user-visible change: features, settings, commands, scripts and flags, file paths, the office or waiting-room layout, art. Check each one in the code (`App/`, `Packages/KaishaCore/`, `Bridge/`, `Widget/`, `scripts/`, `project.yml`, `.github/workflows/`), never from memory.

## 2. Update the docs it touches

| A change to… | Update |
|---|---|
| What the office shows (desks, props, poses, plates, bubbles, walking) | `docs/guides/office.md`, README "What it does", PRD §9.5 and its FR, `docs/art/` (step 3) |
| The waiting room or desks by activity | `docs/guides/waiting-room.md`, README, PRD FR-32/FR-33, `docs/art/` (step 3) |
| Cost, tokens or the prompt cache | `docs/guides/expense-slip.md`, README, PRD FR-15/FR-34 |
| Enhanced Mode, the installer, hooks, the status line | `docs/guides/enhanced-mode.md`, README Enhanced Mode, PRD |
| A command, script or flag | README Development, `CLAUDE.md` Key commands, the guide that uses it |
| A dependency | `THIRD_PARTY_NOTICES.md` (same PR) |
| A decision with lasting consequences | a new ADR in `docs/adr/` (next number; never renumber) |
| Any code change | a new entry at the end of `docs/progress-log.md`; tick `docs/implementation-plan.md` |

Writing rules:
- Plain words and short sentences.
- Sentence-case headings.
- Dates as YYYY-MM-DD.
- No emoji.
- Say where numbers come from.
- One task per guide.
- Never put prompts, transcript content, secrets or local paths with user names in a doc.

## 3. Art: when the office or waiting room changes

- **`docs/art/prompt-guide.md`:** update §3.1 (full office), §3.3 (props), §3.9 (waiting-room floors) and the §8 asset checklist.
- **`docs/art/midjourney-prompts.md`:** update the matching prompts, so both rooms always match the code (`App/Office/OfficeLayout.swift`, `App/WaitingRoom/`).
- **Style:** clean and minimal. Flat colour, few props, empty floor, soft even light, inside the locked spec (§1.1).
- **Never change** asset names, pixel sizes, frame counts or the `swap-*` palette keys: `AnimationCatalog`, `scripts/check-sprites.sh` and `scripts/sprites/` read them.
- **Check:** run `scripts/check-sprites.sh` and `python3 -I -B scripts/sprites/test_sprites.py`.

## 4. Keep them organized

`docs/README.md` (the docs map) says where each kind of doc lives. When you add, move or remove a doc, update all four:
1. the file, in the folder the map gives (how-tos in `docs/guides/`);
2. `documents()` in `scripts/docs/build.py`: source, slug, title, section and a one-line blurb, in reading order;
3. the map's tables;
4. the README's Docs table.

Fixed paths (tools read them): `docs/implementation-plan.md`, `docs/progress-log.md`, `docs/art/`, `docs/adr/`.

The site's sections, in order:
1. Start here
2. Guides
3. Product
4. Art and design
5. Decisions
6. Delivery
7. Engineering
8. Open source

A new section needs a reason: prefer an existing one.

## 5. Build and look at it

```bash
scripts/build-docs.sh
scripts/build-docs.sh --check
python3 -I -B scripts/docs/test_markdown.py
```

Open `docs/html/index.html` and two or three changed pages in the browser pane. Check:
- dark and light (the titlebar's Auto/Dark/Light switch);
- 1280 px and 390 px wide: no sideways scroll, and the sidebar is a drawer behind the menu button;
- the sidebar filter and the home table filter work;
- code blocks show Copy;
- on `art-midjourney-prompts.html` the checklist ticks and keeps its ticks after a reload.

## 6. The design system: Minimal App II

Source: Ian's "Minimal App II" Design System artifact (find it with `list_artifacts`, type "Design System"). `scripts/docs/minimal-app/` holds verbatim copies of its `project/tokens.json`, `project/components/bundle.css` and `project/components/bundle.js`.

- **Refresh, never edit:** confirm the artifact is titled "Minimal App II" and is Ian's, read those three paths with the Artifact tool's `read` action and copy them over unchanged. Review the diff of the three files before committing, then rebuild and look at the pages again.
- **`scripts/docs/design.py`:**
  - turns the tokens into CSS variables: dark in `:root`; light under `[data-theme="light"]`, and from the reader's system setting when no theme is chosen; print is always light;
  - draws the icons from `bundle.js`'s paths.
- **`scripts/docs/style.css`:** the site layer. It uses `--ma-*` tokens only: no hex colours, radii or shadows of its own.
- **The look is a library app:**
  - a sidebar of documents with section labels, a filter and the selected item as an inset pill;
  - a titlebar with breadcrumbs and the theme switch;
  - a reading column with a hairline under the title;
  - a status bar that says where the page comes from.
- **System rules:**
  - planes, not boxes; no shadows inside the window;
  - sentence case, no uppercase labels;
  - the accent only for links, the current item and focus;
  - every number tabular and right-aligned in tables.
- **Contrast:** text stays at 4.5:1 or more in both themes. Any new colour pair must use the system's tokens, which already pass.
- **Working checklists:** a page listed in `CHECKLISTS` in `build.py` gets a checklist the reader can tick. Ticks are stored in that browser only.

## 7. Ship

- Put the Markdown, `docs/html/`, the progress-log entry and any plan tick in the same commit as the change they describe.
- Follow Ian's ship-it flow: branch, commit, PR, and merge only on a green `ci-ok` (see `CLAUDE.md` Merge rule; a docs-only change needs only the lint, a code change also the `local/check` pass from this Mac).
- No Claude attribution anywhere in git or GitHub.
