"""Builds Kaisha's docs as static, self-contained HTML in docs/html/.

    python3 -I scripts/docs/build.py           # (re)generate docs/html/
    python3 -I scripts/docs/build.py --check   # exit 1 if docs/html/ is out of date

Every page inlines its CSS and loads nothing from the network. Edit the Markdown, then rebuild.
"""

import glob
import html
import os
import re
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from markdown import Converter  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "docs", "html")
STYLE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "style.css")


def documents():
    """(source, slug, title, group, blurb) in navigation order."""
    docs = [
        ("README.md", "readme", "README", "Overview", "What Kaisha is, setup, Enhanced Mode, using it, development."),
        ("PRD.md", "prd", "Product requirements", "Product",
         "Goals, requirements, architecture, state model, security, roadmap."),
        ("docs/implementation-plan.md", "implementation-plan", "Implementation plan", "Delivery",
         "The phased checklist /build works through."),
        ("docs/progress-log.md", "progress-log", "Progress log", "Delivery",
         "What was built, measured and decided, by date."),
        ("docs/compliance-roadmap.md", "compliance-roadmap", "Compliance roadmap", "Delivery",
         "What's needed before selling Kaisha."),
        ("docs/art/prompt-guide.md", "art-prompt-guide", "Art prompt guide", "Design",
         "Style bible and prompts for every sprite and UI screen."),
        ("docs/art/references/README.md", "art-references", "Art references", "Design",
         "How reference images are named and used."),
        (".claude/design-profile.md", "design-profile", "Design profile", "Design", "Colors, type and UI conventions."),
    ]
    for path in sorted(glob.glob(os.path.join(ROOT, "docs", "adr", "*.md"))):
        source = os.path.relpath(path, ROOT)
        number = os.path.basename(path)[:4]
        docs.append((source, f"adr-{number}", f"ADR {number} · {first_heading(path)}", "Decisions",
                     "Architecture decision record."))
    docs.append(("CLAUDE.md", "agent-guide", "Agent guide (CLAUDE.md)", "Engineering",
                 "Commands, architecture map, security boundaries and rules for coding agents."))
    return [d for d in docs if os.path.exists(os.path.join(ROOT, d[0]))]


def pages():
    """Hand-made HTML pages that live next to their Markdown (not generated): (path, title, group,
    blurb). They appear in every sidebar and on the home page, linked in place."""
    extra = [
        ("docs/art/midjourney-guide.html", "Midjourney prompts", "Design",
         "Every art prompt adapted for Midjourney: copy buttons, export names and a progress checklist."),
    ]
    return [page for page in extra if os.path.exists(os.path.join(ROOT, page[0]))]


def page_href(path):
    return os.path.relpath(os.path.join(ROOT, path), OUT)


def first_heading(path):
    with open(path, encoding="utf-8") as handle:
        for line in handle:
            if line.startswith("# "):
                title = re.sub(r"^#\s+", "", line).strip()
                return re.sub(r"^ADR[- ]?\d+[:.]?\s*[—-]?\s*", "", title)
    return os.path.basename(path)


def linker(source, slugs):
    """Rewrites a Markdown link target found in `source` for docs/html/."""
    source_dir = os.path.dirname(source)

    def link(url):
        if url.startswith(("http://", "https://", "mailto:", "#")):
            return url
        path, _, anchor = url.partition("#")
        resolved = os.path.normpath(os.path.join(source_dir, path))
        if resolved in slugs:
            return f"{slugs[resolved]}.html" + (f"#{anchor}" if anchor else "")
        relative = os.path.relpath(os.path.join(ROOT, resolved), OUT)
        return relative + (f"#{anchor}" if anchor else "")

    return link


def plan_progress():
    """Per phase: (name, done, manual, open) from the implementation plan's checkboxes."""
    path = os.path.join(ROOT, "docs", "implementation-plan.md")
    phases = []
    with open(path, encoding="utf-8") as handle:
        for line in handle:
            heading = re.match(r"^### (Phase [\d.]+ — .+?)\s*$", line)
            if heading:
                phases.append([heading.group(1), 0, 0, 0])
                continue
            box = re.match(r"^\s*- \[([ xX~])\]", line)
            if box and phases:
                index = {"x": 1, "X": 1, "~": 2, " ": 3}[box.group(1)]
                phases[-1][index] += 1
    return phases


def nav(docs, current):
    groups = []
    for group in dict.fromkeys(d[3] for d in docs):
        current_attr = ' aria-current="page"'
        links = "".join(
            f'<li><a href="{slug}.html"{current_attr if slug == current else ""}>{html.escape(title)}</a></li>'
            for _, slug, title, g, _ in docs if g == group)
        links += "".join(
            f'<li><a href="{html.escape(page_href(path))}">{html.escape(title)} <span class="muted">↗</span></a></li>'
            for path, title, g, _ in pages() if g == group)
        groups.append(f'<p class="nav-group">{html.escape(group)}</p><ul>{links}</ul>')
    return "".join(groups)


def toc(headings):
    items = [(level, anchor, text) for level, anchor, text in headings if level in (2, 3)]
    if len(items) < 3:
        return ""
    rows = "".join(f'<li class="toc-{level}"><a href="#{anchor}">{html.escape(text)}</a></li>'
                   for level, anchor, text in items)
    return f'<aside class="toc" aria-label="On this page"><p class="toc-title">On this page</p><ul>{rows}</ul></aside>'


def page(title, body, sidebar, outline, source, css):
    footer = (f'Generated from <code>{html.escape(source)}</code> by <code>scripts/build-docs.sh</code>. '
              "Edit the Markdown, not this file." if source else
              "Generated by <code>scripts/build-docs.sh</code> from the repository's Markdown.")
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="light dark">
<title>{html.escape(title)} — Kaisha docs</title>
<style>
{css}
</style>
</head>
<body>
<a class="skip" href="#content">Skip to content</a>
<header class="topbar"><a class="brand" href="index.html"><span class="kanji">会社</span> Kaisha <span class="muted">docs</span></a></header>
<div class="layout{' with-toc' if outline else ''}">
<nav class="sidebar" aria-label="Documents">{sidebar}</nav>
<main id="content" class="doc">
<article>
{body}
</article>
<footer class="page-footer">{footer}</footer>
</main>
{outline}
</div>
</body>
</html>
"""


def index_body(docs):
    cards = []
    for group in dict.fromkeys(d[3] for d in docs):
        items = "".join(
            f'<a class="card" href="{slug}.html"><span class="card-title">{html.escape(title)}</span>'
            f'<span class="card-blurb">{html.escape(blurb)}</span></a>'
            for _, slug, title, g, blurb in docs if g == group)
        items += "".join(
            f'<a class="card" href="{html.escape(page_href(path))}"><span class="card-title">{html.escape(title)}</span>'
            f'<span class="card-blurb">{html.escape(blurb)}</span></a>'
            for path, title, g, blurb in pages() if g == group)
        cards.append(f'<h2 id="{group.lower()}">{html.escape(group)}</h2><div class="cards">{items}</div>')
    rows = []
    for name, done, manual, open_ in plan_progress():
        total = done + manual + open_
        share = (done + manual) / total if total else 0
        state = "complete" if total and open_ == 0 else "in progress" if done + manual else "not started"
        if manual and state == "complete":
            state += f" · {manual} manual"
        rows.append(
            f'<tr><td>{html.escape(name)}</td><td><span class="bar" role="img" aria-label="{int(share * 100)}% done">'
            f'<span style="width:{share * 100:.0f}%"></span></span></td>'
            f'<td class="num">{done}</td><td class="num">{manual}</td><td class="num">{open_}</td>'
            f'<td>{state}</td></tr>')
    progress = ('<h2 id="progress">Progress</h2><div class="table"><table><thead><tr><th>Phase</th><th>Progress</th>'
                '<th style="text-align:right">Done</th><th style="text-align:right">Manual</th>'
                '<th style="text-align:right">Open</th><th>Status</th></tr></thead><tbody>'
                + "".join(rows) + '</tbody></table></div><p class="muted small">From the checkboxes in '
                '<a href="implementation-plan.html">the implementation plan</a>. "Manual" steps need Ian.</p>')
    return ('<h1 id="kaisha-docs">Kaisha docs</h1><p class="lede">Kaisha (会社) shows every live Claude Code '
            'session as a salaryman in an isometric Japanese office, with plan usage on a time card. '
            'These pages are generated from the Markdown in the repository.</p>' + progress + "".join(cards))


def build(out_dir):
    docs = documents()
    slugs = {source: slug for source, slug, *_ in docs}
    with open(STYLE, encoding="utf-8") as handle:
        css = handle.read().strip()
    os.makedirs(out_dir, exist_ok=True)
    written = set()
    for source, slug, title, _group, _blurb in docs:
        with open(os.path.join(ROOT, source), encoding="utf-8") as handle:
            text = handle.read()
        converter = Converter(link=linker(source, slugs))
        body = converter.convert(text)
        content = page(title, body, nav(docs, slug), toc(converter.headings), source, css)
        write(os.path.join(out_dir, f"{slug}.html"), content)
        written.add(f"{slug}.html")
    write(os.path.join(out_dir, "index.html"), page("Home", index_body(docs), nav(docs, "index"), "", "", css))
    written.add("index.html")
    for stale in set(os.listdir(out_dir)) - written:
        if stale.endswith(".html"):
            os.remove(os.path.join(out_dir, stale))


def write(path, content):
    with open(path, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(content)


def check():
    with tempfile.TemporaryDirectory() as temp:
        build(temp)
        expected = {name: open(os.path.join(temp, name), encoding="utf-8").read() for name in os.listdir(temp)}
    actual = {}
    if os.path.isdir(OUT):
        actual = {name: open(os.path.join(OUT, name), encoding="utf-8").read()
                  for name in os.listdir(OUT) if name.endswith(".html")}
    stale = sorted(name for name in expected.keys() | actual.keys() if expected.get(name) != actual.get(name))
    if stale:
        print("docs/html is out of date: " + ", ".join(stale))
        print("Run scripts/build-docs.sh and commit docs/html.")
        return 1
    return 0


if __name__ == "__main__":
    if "--check" in sys.argv:
        sys.exit(check())
    build(OUT)
    print(f"Wrote {len(os.listdir(OUT))} pages to {os.path.relpath(OUT, ROOT)}/")
