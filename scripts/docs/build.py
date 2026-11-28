"""Builds Kaisha's docs as static, self-contained HTML in docs/html/.

    python3 -I scripts/docs/build.py           # (re)generate docs/html/
    python3 -I scripts/docs/build.py --check   # exit 1 if docs/html/ is out of date

Pages use Ian's Almanac design system: almanac.css (a verbatim copy of its docs.css) plus the
site layer in style.css, both inlined. The only network request is Almanac's web fonts (Google
Fonts); offline, pages fall back to system fonts. Edit the Markdown, then rebuild.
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
HERE = os.path.dirname(os.path.abspath(__file__))
STYLES = (os.path.join(HERE, "almanac.css"), os.path.join(HERE, "style.css"))
GUIDE_EXPENSE_SLUG = "guide-expense-slip"


def documents():
    """(source, slug, title, group, blurb) in navigation order."""
    docs = [
        ("README.md", "readme", "README", "Overview", "What Kaisha is, setup, Enhanced Mode, using it, development."),
        ("docs/README.md", "docs-map", "Docs map", "Overview", "Where each doc lives, and where a new one goes."),
        ("docs/guides/rebuild-and-run.md", "guide-rebuild-and-run", "Rebuild and relaunch", "Guides",
         "Get a fix onto your Mac: scripts/rebuild-and-run.sh pulls main, builds and relaunches Kaisha."),
        ("docs/guides/expense-slip.md", GUIDE_EXPENSE_SLUG, "Expense slip: where and how", "Guides",
         "Where the cost readout sits in the menu, and exactly how today's and 7-day cost are calculated."),
        ("docs/guides/enhanced-mode.md", "guide-enhanced-mode", "Enhanced Mode", "Guides",
         "Turn it on, and what each problem message means when it won't."),
        ("docs/guides/waiting-room.md", "guide-waiting-room", "Waiting room", "Guides",
         "Desks by activity, the waiting room and its window, removal after 48 h, and the settings."),
        ("docs/guides/local-verify.md", "guide-local-verify", "Merge on a local pass", "Guides",
         "Run every CI check on this Mac with scripts/verify.sh, and what merging on that pass needs."),
        ("PRD.md", "prd", "Product requirements", "Product",
         "Goals, requirements, architecture, state model, security, roadmap."),
        ("docs/implementation-plan.md", "implementation-plan", "Implementation plan", "Delivery",
         "The phased checklist /build works through."),
        ("docs/progress-log.md", "progress-log", "Progress log", "Delivery",
         "What was built, measured and decided, by date."),
        ("docs/compliance-roadmap.md", "compliance-roadmap", "Compliance roadmap", "Delivery",
         "What's needed before Kaisha goes public."),
        ("CONTRIBUTING.md", "contributing", "Contributing", "Open source",
         "Licenses for contributions, the DCO sign-off, and the checks to run before a pull request."),
        ("LICENSE-ASSETS.md", "license-assets", "Art, sounds and docs license", "Open source",
         "CC BY 4.0: what it covers, what it doesn't, and how to credit. The code is MIT."),
        ("TRADEMARKS.md", "trademarks", "Trademarks", "Open source",
         "The Kaisha name and icon aren't licensed: what's fine without asking."),
        ("THIRD_PARTY_NOTICES.md", "third-party-notices", "Third-party notices", "Open source",
         "Sparkle and Swift Argument Parser, and their licenses."),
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


def doc_ids(docs):
    """Stable display ids in navigation order: KD-01, KD-02, … (hand-made pages follow the docs)."""
    ids = {slug: f"KD-{number:02d}" for number, (_, slug, *_rest) in enumerate(docs, start=1)}
    for number, (path, *_rest) in enumerate(pages(), start=len(docs) + 1):
        ids[path] = f"KD-{number:02d}"
    return ids


def nav(docs, current):
    """Almanac sidebar TOC: eyebrow group names, the current page in accent text."""
    groups = []
    for group in dict.fromkeys(d[3] for d in docs):
        links = ""
        for _, slug, title, g, _ in docs:
            if g == group:
                marker = ' aria-current="page"' if slug == current else ""
                links += f'<a href="{slug}.html"{marker}>{html.escape(title)}</a>'
        links += "".join(
            f'<a href="{html.escape(page_href(path))}">{html.escape(title)} ↗</a>'
            for path, title, g, _ in pages() if g == group)
        groups.append(f'<div class="al-toc__group"><p class="al-eyebrow">{html.escape(group)}</p>{links}</div>')
    return f'<div class="al-toc">{"".join(groups)}</div>'


def toc(headings):
    items = [(level, anchor, text) for level, anchor, text in headings if level in (2, 3)]
    if len(items) < 3:
        return ""
    rows = "".join(f'<a class="toc-{level}" href="#{anchor}">{html.escape(text)}</a>' for level, anchor, text in items)
    return ('<aside class="kd-outline" aria-label="On this page"><div class="al-toc"><div class="al-toc__group">'
            f'<p class="al-eyebrow">On this page</p>{rows}</div></div></aside>')


COPY_SCRIPT = """<script>
document.querySelectorAll(".al-code__copy").forEach(function (button) {
  button.hidden = false;
  button.addEventListener("click", function () {
    var text = button.closest(".code").querySelector("pre").innerText;
    var done = function () {
      button.textContent = "Copied";
      setTimeout(function () { button.textContent = "Copy command"; }, 1500);
    };
    if (navigator.clipboard && window.isSecureContext) {
      navigator.clipboard.writeText(text).then(done);
    } else {
      var area = document.createElement("textarea");
      area.value = text;
      document.body.appendChild(area);
      area.select();
      document.execCommand("copy");
      area.remove();
      done();
    }
  });
});
</script>"""


def almanac_code(body):
    """Gives each converter code block an Almanac head: language eyebrow + "Copy command"."""
    def head(match):
        label = match.group(1) or "Code"
        return ('<div class="code al-code"><div class="al-code__head">'
                f'<span class="al-eyebrow">{label}</span>'
                '<button type="button" class="al-code__copy" hidden>Copy command</button></div>')
    return re.sub(r'<div class="code">(?:<span class="code-lang">([^<]*)</span>)?', head, body)


def doc_header(body, doc_id, group, source):
    """Inverse badge + meta stack right under the document's H1 (or at the top if it has none)."""
    meta = (f'<div class="kd-docmeta"><p><span class="al-badge"><b>{html.escape(group)}</b> {doc_id}</span></p>'
            f'<dl class="al-meta"><div><dt>Doc ID</dt><dd>{doc_id}</dd></div>'
            f'<div><dt>Section</dt><dd>{html.escape(group)}</dd></div>'
            f'<div><dt>Source</dt><dd><code>{html.escape(source)}</code></dd></div></dl></div>')
    end = body.find("</h1>")
    if end == -1:
        return meta + body
    end += len("</h1>")
    return body[:end] + "\n" + meta + body[end:]


def page(title, body, sidebar, outline, source, css, doc_id, current):
    note = (f"Generated from {html.escape(source)} by scripts/build-docs.sh. Edit the Markdown, not this file."
            if source else "Generated by scripts/build-docs.sh from the repository's Markdown.")
    article_class = "al-doc" if source else "al-doc kd-index"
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
<a class="kd-skip" href="#content">Skip to content</a>
<header class="kd-top">
<a class="kd-brand al-eyebrow" href="index.html">Kaisha 会社 · Docs</a>
<a class="al-docid" href="{current}.html">{doc_id}</a>
</header>
<div class="kd-layout{' with-outline' if outline else ''}">
<nav class="kd-rail" aria-label="Documents">{sidebar}</nav>
<main id="content" class="kd-main">
<article class="{article_class}">
{almanac_code(body)}
</article>
<footer class="kd-footer"><div class="al-end"><span class="al-end__block"></span><span class="al-end__bar"></span>
<span class="al-end__note">{note}</span></div></footer>
</main>
{outline}
</div>
{COPY_SCRIPT}
</body>
</html>
"""


def index_body(docs, ids):
    phases = plan_progress()
    done = sum(row[1] + row[2] for row in phases)
    total = sum(row[1] + row[2] + row[3] for row in phases)
    active = [row for row in phases if row[1] + row[2]]
    current = active[-1][0] if active else "Not started"
    number = re.match(r"Phase ([\d.]+)", current)
    count = len(docs) + len(pages())
    hero = (
        '<header class="kd-hero"><p class="al-eyebrow">Index · Kaisha 会社</p>'
        '<div class="al-mast"><div class="al-mast__side">'
        f'<span class="al-mast__num">{count:02d}</span><span class="al-mast__word">documents</span></div>'
        '<div class="al-mast__mid"><div class="al-mast__bar"></div><div class="al-mast__metas">'
        '<dl class="al-meta"><div><dt>Project</dt><dd>Kaisha (会社)</dd></div>'
        '<div><dt>Built from</dt><dd>Markdown in the repo</dd></div></dl>'
        f'<dl class="al-meta"><div><dt>Current phase</dt><dd>{html.escape(current)}</dd></div>'
        f'<div><dt>Plan</dt><dd>{done} of {total} steps done or manual</dd></div></dl>'
        '</div></div><div class="al-mast__side al-mast__side--right">'
        f'<span class="al-mast__num">{number.group(1) if number else "0"}</span>'
        '<span class="al-mast__word">phase</span></div></div>'
        '<h1 id="kaisha-docs">Kaisha docs</h1>'
        '<p class="kd-lede">Kaisha (会社) shows every live Claude Code session as a salaryman in an isometric '
        'Japanese office, with plan usage on a time card and cost on an expense slip.</p></header>')
    feature = ""
    if any(slug == GUIDE_EXPENSE_SLUG for _, slug, *_ in docs):
        feature = (
            '<aside class="al-callout al-callout--important"><span class="al-callout__label">'
            "Where's the cost? · Expense slip 経費</span><p>Click the <strong>会社</strong> icon in the menu bar. "
            "The <strong>Expense slip</strong> sits under the time card: today's and the last 7 days' "
            "API-equivalent cost and tokens, by model and by session. "
            f'<a href="{GUIDE_EXPENSE_SLUG}.html">Where to find it and how it\'s calculated</a>.</p></aside>')
    rows = []
    for name, done_, manual, open_ in phases:
        steps = done_ + manual + open_
        share = (done_ + manual) / steps if steps else 0
        state = "Complete" if steps and open_ == 0 else "In progress" if done_ + manual else "Not started"
        if manual and state == "Complete":
            state += f" · {manual} manual"
        rows.append(
            f'<tr><td>{html.escape(name)}</td><td><span class="kd-meter" role="img" '
            f'aria-label="{int(share * 100)}% done"><span style="width:{share * 100:.0f}%"></span></span></td>'
            f'<td class="num">{done_}</td><td class="num">{manual}</td><td class="num">{open_}</td>'
            f"<td>{state}</td></tr>")
    progress = ('<h2 id="progress">Progress</h2><div class="table"><table><thead><tr><th>Phase</th><th>Progress</th>'
                '<th class="num">Done</th><th class="num">Manual</th><th class="num">Open</th><th>Status</th>'
                '</tr></thead><tbody>' + "".join(rows) + '</tbody></table></div><p class="al-meta-line">From the '
                'checkboxes in <a href="implementation-plan.html">the implementation plan</a>. Manual steps need Ian.</p>')
    sections = []
    for group in dict.fromkeys(d[3] for d in docs):
        items = "".join(
            f'<li><span class="kd-list__id">{ids[slug]}</span><div><a href="{slug}.html">{html.escape(title)}</a>'
            f"<p>{html.escape(blurb)}</p></div></li>"
            for _, slug, title, g, blurb in docs if g == group)
        items += "".join(
            f'<li><span class="kd-list__id">{ids[path]}</span><div><a href="{html.escape(page_href(path))}">'
            f"{html.escape(title)} ↗</a><p>{html.escape(blurb)}</p></div></li>"
            for path, title, g, blurb in pages() if g == group)
        anchor = re.sub(r"[^a-z0-9]+", "-", group.lower()).strip("-")
        sections.append(f'<h2 id="{anchor}">{html.escape(group)}</h2><ol class="kd-list">{items}</ol>')
    return hero + feature + progress + "".join(sections)


def build(out_dir):
    docs = documents()
    slugs = {source: slug for source, slug, *_ in docs}
    ids = doc_ids(docs)
    sheets = []
    for path in STYLES:
        with open(path, encoding="utf-8") as handle:
            sheets.append(handle.read().strip())
    css = "\n".join(sheets)
    os.makedirs(out_dir, exist_ok=True)
    written = set()
    for source, slug, title, group, _blurb in docs:
        with open(os.path.join(ROOT, source), encoding="utf-8") as handle:
            text = handle.read()
        converter = Converter(link=linker(source, slugs))
        body = doc_header(converter.convert(text), ids[slug], group, source)
        content = page(title, body, nav(docs, slug), toc(converter.headings), source, css, ids[slug], slug)
        write(os.path.join(out_dir, f"{slug}.html"), content)
        written.add(f"{slug}.html")
    write(os.path.join(out_dir, "index.html"),
          page("Home", index_body(docs, ids), nav(docs, "index"), "", "", css, "KD-00", "index"))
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
