"""Builds Kaisha's docs as static, self-contained HTML in docs/html/.

    python3 -I scripts/docs/build.py           # (re)generate docs/html/
    python3 -I scripts/docs/build.py --check   # exit 1 if docs/html/ is out of date

Pages use Ian's Minimal App II design system: minimal-app/bundle.css (a verbatim copy), the tokens
design.py turns into CSS variables, and the site layer in style.css, all inlined. The only network
request is the system's web fonts (Google Fonts); offline, pages fall back to system fonts.
Edit the Markdown, then rebuild. The docs skill (.claude/skills/kaisha-docs/SKILL.md) says how to keep
the docs current and organized.
"""

import glob
import html
import os
import re
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from design import bundle_css, icon, tokens_css  # noqa: E402
from markdown import Converter  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "docs", "html")
HERE = os.path.dirname(os.path.abspath(__file__))
SITE_CSS = os.path.join(HERE, "style.css")
GUIDE_EXPENSE_SLUG = "guide-expense-slip"
# Pages whose task list is a working checklist: ticks are kept in the reader's browser.
CHECKLISTS = {"art-midjourney-prompts"}


def documents():
    """(source, slug, title, section, blurb) in navigation order. The sections are the docs map's."""
    docs = [
        ("README.md", "readme", "README", "Start here", "What Kaisha is, setup, Enhanced Mode, using it, development."),
        ("docs/README.md", "docs-map", "Docs map", "Start here", "Where each doc lives, and where a new one goes."),
        ("docs/guides/office.md", "guide-office", "The office", "Guides",
         "What the office shows: the two desk islands, your desk, the props, plates and bubbles, walking."),
        ("docs/guides/waiting-room.md", "guide-waiting-room", "Waiting room", "Guides",
         "Desks by activity, the waiting room and its window, removal after 48 h, and the settings."),
        ("docs/guides/expense-slip.md", GUIDE_EXPENSE_SLUG, "Expense slip", "Guides",
         "Where the cost readout sits, how today's and 7-day cost are calculated, and the prompt-cache countdown."),
        ("docs/guides/expense-slip-calculation.md", "guide-expense-slip-calculation",
         "How the expense slip is calculated", "Guides",
         "Every rule from a transcript line to the slip: what's read, dedup, prices, days, the status line, limits."),
        ("docs/guides/enhanced-mode.md", "guide-enhanced-mode", "Enhanced Mode", "Guides",
         "Turn it on, and what each problem message means when it won't."),
        ("docs/guides/settings-and-data.md", "guide-settings-and-data", "Settings and data", "Guides",
         "Every setting, every file Kaisha keeps on your Mac, and how to start fresh."),
        ("docs/guides/rebuild-and-run.md", "guide-rebuild-and-run", "Rebuild and relaunch", "Guides",
         "Get a fix onto your Mac: scripts/rebuild-and-run.sh pulls main, builds and relaunches Kaisha."),
        ("docs/guides/releasing.md", "guide-releasing", "Releasing", "Guides",
         "How a signed release runs, and Ian's one-time setup: certificates, keys, GitHub, the first install."),
        ("docs/guides/local-verify.md", "guide-local-verify", "Merge on a local pass", "Guides",
         "The macOS checks run on this Mac with scripts/verify.sh, not on GitHub; every code PR merges on their local pass."),
        ("PRD.md", "prd", "Product requirements", "Product",
         "Goals, requirements, architecture, state model, security, roadmap."),
        ("docs/art/prompt-guide.md", "art-prompt-guide", "Art prompt guide", "Art and design",
         "Style bible, locked spec and prompts for every sprite, tile, prop and UI screen."),
        ("docs/art/midjourney-prompts.md", "art-midjourney-prompts", "Midjourney prompts", "Art and design",
         "Every art prompt adapted for Midjourney, with copy buttons, export names and a checklist."),
        ("docs/art/references/README.md", "art-references", "Art references", "Art and design",
         "How reference images are named and used."),
        (".claude/design-profile.md", "design-profile", "App design profile", "Art and design",
         "The app UI's colours, type and component conventions."),
    ]
    for path in sorted(glob.glob(os.path.join(ROOT, "docs", "adr", "*.md"))):
        source = os.path.relpath(path, ROOT)
        number = os.path.basename(path)[:4]
        docs.append((source, f"adr-{number}", f"ADR {number} · {first_heading(path)}", "Decisions",
                     "Architecture decision record."))
    docs += [
        ("docs/implementation-plan.md", "implementation-plan", "Implementation plan", "Delivery",
         "The phased checklist /build works through."),
        ("docs/progress-log.md", "progress-log", "Progress log", "Delivery",
         "What was built, measured and decided, by date."),
        ("docs/compliance-roadmap.md", "compliance-roadmap", "Compliance roadmap", "Delivery",
         "What's needed before Kaisha goes public."),
        ("CLAUDE.md", "agent-guide", "Agent guide (CLAUDE.md)", "Engineering",
         "Commands, architecture map, security boundaries and rules for coding agents."),
        ("CONTRIBUTING.md", "contributing", "Contributing", "Engineering",
         "Licenses for contributions, the DCO sign-off, and the checks to run before a pull request."),
        ("LICENSE-ASSETS.md", "license-assets", "Art, sounds and docs license", "Open source",
         "CC BY 4.0: what it covers, what it doesn't, and how to credit. The code is MIT."),
        ("TRADEMARKS.md", "trademarks", "Trademarks", "Open source",
         "The Kaisha name and icon aren't licensed: what's fine without asking."),
        ("THIRD_PARTY_NOTICES.md", "third-party-notices", "Third-party notices", "Open source",
         "Sparkle and Swift Argument Parser, the docs' web fonts, and their licenses."),
    ]
    return [d for d in docs if os.path.exists(os.path.join(ROOT, d[0]))]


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
    """Display ids in navigation order: KD #01, KD #02, …"""
    return {slug: f"{number:02d}" for number, (_, slug, *_rest) in enumerate(docs, start=1)}


def code_id(number):
    """A doc id as the system's two-tone code cell."""
    return f'<span class="ma-code-cell"><b>KD</b> <span>#{number}</span></span>'


def sections(docs):
    return list(dict.fromkeys(d[3] for d in docs))


def sidebar(docs, current):
    """The document library: wordmark, a filter, Home, then each section's documents with counts."""
    home = ' aria-current="page"' if current == "index" else ""
    groups = []
    for section in sections(docs):
        items = ""
        for _, slug, title, s, _ in docs:
            if s == section:
                marker = ' aria-current="page"' if slug == current else ""
                items += (f'<li><a class="ma-nav-item ma-nav-item--secondary" href="{slug}.html"{marker}>'
                          f'{icon("sleeve")}<span class="ma-nav-item__label" title="{html.escape(title)}">{html.escape(title)}</span></a></li>')
        groups.append(f'<div class="ma-group"><p class="ma-group__label">{html.escape(section)}</p>'
                      f'<ul class="ma-nav">{items}</ul></div>')
    return (
        '<nav class="ma-sidebar kd-sidebar" id="kd-sidebar" aria-label="Documents">'
        '<a class="kd-brand" href="index.html"><span class="ma-pie" aria-hidden="true"></span>'
        'Kaisha docs <span class="kd-brand__jp">会社</span></a>'
        f'<label class="ma-filter">{icon("filter")}<input type="search" id="kd-nav-filter" '
        'placeholder="Filter documents" aria-label="Filter documents" autocomplete="off"></label>'
        f'<ul class="ma-nav"><li><a class="ma-nav-item" href="index.html"{home}>{icon("library")}'
        f'<span class="ma-nav-item__label">All documents</span>'
        f'<span class="ma-nav-item__count">{len(docs)}</span></a></li></ul>'
        + "".join(groups) +
        '<p class="kd-nav-empty" id="kd-nav-empty" hidden>No documents match.</p></nav>')


def outline(headings):
    items = [(level, anchor, text) for level, anchor, text in headings if level in (2, 3)]
    if len(items) < 3:
        return ""
    rows = "".join(f'<a class="toc-{level}" href="#{anchor}">{html.escape(text)}</a>' for level, anchor, text in items)
    return (f'<aside class="kd-outline" aria-label="On this page"><p class="ma-group__label">On this page</p>'
            f"{rows}</aside>")


def code_heads(body):
    """Gives each converter code block a head: its language and a "Copy" button (shown by the script)."""
    def head(match):
        label = html.escape(match.group(1) or "")
        return ('<div class="code"><div class="kd-code__head"><span>' + label + "</span>"
                '<button type="button" class="ma-btn ma-btn--ghost ma-btn--sm kd-copy" hidden>Copy</button></div>')
    return re.sub(r'<div class="code">(?:<span class="code-lang">([^<]*)</span>)?', head, body)


def doc_meta(body, number, section, source):
    """A provenance line right under the document's H1 (or at the top if it has none)."""
    meta = (f'<p class="kd-docmeta"><span>{code_id(number)}</span><span>{html.escape(section)}</span>'
            f"<span><code>{html.escape(source)}</code></span></p>")
    end = body.find("</h1>")
    if end == -1:
        return meta + body
    end += len("</h1>")
    return body[:end] + "\n" + meta + body[end:]


HEAD_SCRIPT = """<script>
try { var t = localStorage.getItem("kaisha-docs-theme");
  if (t === "dark" || t === "light") document.documentElement.setAttribute("data-theme", t); } catch (e) {}
</script>"""

PAGE_SCRIPT = """<script>
(function () {
  var root = document.documentElement;
  function store(key, value) {
    try { if (value === undefined) return localStorage.getItem(key);
      if (value === null) localStorage.removeItem(key); else localStorage.setItem(key, value); } catch (e) {}
    return null;
  }
  // Theme: system, dark or light.
  var buttons = document.querySelectorAll("[data-theme-choice]");
  function showTheme() {
    var chosen = root.getAttribute("data-theme") || "auto";
    buttons.forEach(function (b) { b.setAttribute("aria-pressed", String(b.dataset.themeChoice === chosen)); });
  }
  buttons.forEach(function (b) {
    b.addEventListener("click", function () {
      var choice = b.dataset.themeChoice;
      if (choice === "auto") { root.removeAttribute("data-theme"); store("kaisha-docs-theme", null); }
      else { root.setAttribute("data-theme", choice); store("kaisha-docs-theme", choice); }
      showTheme();
    });
  });
  showTheme();
  // Copy buttons on code blocks.
  document.querySelectorAll(".kd-copy").forEach(function (button) {
    button.hidden = false;
    button.addEventListener("click", function () {
      var text = button.closest(".code").querySelector("pre").innerText;
      var done = function () { button.textContent = "Copied"; setTimeout(function () { button.textContent = "Copy"; }, 1500); };
      if (navigator.clipboard && window.isSecureContext) { navigator.clipboard.writeText(text).then(done); return; }
      var area = document.createElement("textarea");
      area.value = text; document.body.appendChild(area); area.select(); document.execCommand("copy"); area.remove(); done();
    });
  });
  // Filter: the sidebar's documents, and the home page's table.
  function filter(input, rows, empty, count) {
    if (!input) return;
    input.addEventListener("input", function () {
      var q = input.value.trim().toLowerCase(), shown = 0;
      rows.forEach(function (row) {
        var hit = !q || row.textContent.toLowerCase().indexOf(q) !== -1;
        row.hidden = !hit; if (hit) shown += 1;
      });
      document.querySelectorAll("#kd-sidebar .ma-group").forEach(function (group) {
        group.hidden = !group.querySelector("li:not([hidden])");
      });
      if (empty) empty.hidden = shown !== 0;
      if (count) count.textContent = q ? shown + " of " + rows.length : "";
      input.parentElement.classList.toggle("is-filled", q !== "");
    });
  }
  filter(document.getElementById("kd-nav-filter"),
    Array.prototype.slice.call(document.querySelectorAll("#kd-sidebar .ma-group li")),
    document.getElementById("kd-nav-empty"));
  filter(document.getElementById("kd-doc-filter"),
    Array.prototype.slice.call(document.querySelectorAll("#kd-doc-table tbody tr")),
    null, document.getElementById("kd-doc-count"));
  // The sidebar as a drawer on narrow windows.
  var menu = document.querySelector(".kd-menu");
  function setNav(open) {
    if (open) root.setAttribute("data-nav-open", ""); else root.removeAttribute("data-nav-open");
    if (menu) menu.setAttribute("aria-expanded", String(open));
  }
  if (menu) menu.addEventListener("click", function () { setNav(!root.hasAttribute("data-nav-open")); });
  document.addEventListener("keydown", function (e) { if (e.key === "Escape") setNav(false); });
  document.addEventListener("click", function (e) {
    if (root.hasAttribute("data-nav-open") && !e.target.closest("#kd-sidebar, .kd-menu")) setNav(false);
  });
  // Working checklists: ticks stay in this browser only.
  var list = document.querySelector(".kd-doc[data-checklist]");
  if (list) {
    var key = "kaisha-docs-checklist:" + list.dataset.checklist;
    var saved = {};
    try { saved = JSON.parse(store(key) || "{}"); } catch (e) {}
    list.querySelectorAll("li.task").forEach(function (item, index) {
      var box = item.querySelector(".checkbox");
      box.setAttribute("role", "checkbox"); box.tabIndex = 0;
      function paint(on) {
        item.classList.toggle("task-done", on); item.classList.toggle("task-todo", !on);
        box.textContent = on ? "✓" : ""; box.setAttribute("aria-checked", String(on));
        box.setAttribute("aria-label", on ? "done" : "to do");
      }
      if (index in saved) paint(saved[index]);
      else paint(item.classList.contains("task-done"));
      function toggle() { var on = !item.classList.contains("task-done"); paint(on); saved[index] = on; store(key, JSON.stringify(saved)); }
      box.addEventListener("click", toggle);
      box.addEventListener("keydown", function (e) { if (e.key === " " || e.key === "Enter") { e.preventDefault(); toggle(); } });
    });
  }
})();
</script>"""


def page(title, crumbs, sidebar_html, main, aside, status, css, wide=False):
    crumb = "".join(f"<span>{html.escape(part)}</span>{icon('chevron-right')}" for part in crumbs[:-1])
    crumb += f"<span>{html.escape(crumbs[-1])}</span>"
    themes = "".join(
        f'<button type="button" class="ma-seg__btn" data-theme-choice="{value}" aria-pressed="false">{label}</button>'
        for value, label in (("auto", "Auto"), ("dark", "Dark"), ("light", "Light")))
    spans = "".join(f"<span>{part}</span>" for part in status)
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="dark light">
<title>{html.escape(title)} — Kaisha docs</title>
{HEAD_SCRIPT}
<style>
{css}
</style>
</head>
<body>
<a class="kd-skip" href="#content">Skip to content</a>
<div class="kd-shell">
{sidebar_html}
<div class="kd-column">
<header class="ma-titlebar kd-titlebar">
<button type="button" class="ma-iconbtn kd-menu" aria-label="Documents" aria-controls="kd-sidebar" aria-expanded="false">{icon("list")}</button>
<div class="kd-crumbs">{crumb}</div>
<div class="ma-seg ma-seg--text" role="group" aria-label="Theme">{themes}</div>
</header>
<div class="kd-body{' kd-body--wide' if wide else ''}">
<main id="content" class="kd-main">
{main}
</main>
{aside}
</div>
<footer class="ma-statusbar kd-statusbar">{spans}</footer>
</div>
</div>
{PAGE_SCRIPT}
</body>
</html>
"""


def home(docs, ids):
    phases = plan_progress()
    done = sum(row[1] + row[2] for row in phases)
    total = sum(row[1] + row[2] + row[3] for row in phases)
    active = [row for row in phases if row[1] + row[2] and row[3]] or [row for row in phases if row[1] + row[2]]
    current = active[0][0] if active else "Not started"
    number, _, name = current.partition(" — ")
    stats = (
        '<div class="ma-stats">'
        f'<div class="ma-stat-cell"><span class="ma-stat-cell__label">Documents</span>'
        f'<span class="ma-stat-cell__value">{len(docs)}</span>'
        f'<span class="ma-stat-cell__sub">in {len(sections(docs))} sections</span></div>'
        f'<div class="ma-stat-cell"><span class="ma-stat-cell__label">Current phase</span>'
        f'<span class="ma-stat-cell__value">{html.escape(number)}</span>'
        f'<span class="ma-stat-cell__sub">{html.escape(name)}</span></div>'
        f'<div class="ma-stat-cell"><span class="ma-stat-cell__label">Plan</span>'
        f'<span class="ma-stat-cell__value">{done} of {total}</span>'
        '<span class="ma-stat-cell__sub">steps done or manual</span></div></div>')
    rows = "".join(
        f'<tr><td class="kd-col-id">{code_id(ids[slug])}</td>'
        f'<td class="kd-col-doc"><a href="{slug}.html" title="{html.escape(title)}">{html.escape(title)}</a></td>'
        f'<td class="kd-col-section ma-cell-muted">{html.escape(section)}</td>'
        f'<td class="kd-col-about ma-cell-muted" title="{html.escape(blurb)}">{html.escape(blurb)}</td></tr>'
        for _, slug, title, section, blurb in docs)
    table = (
        '<div class="kd-toolbar"><label class="ma-filter">' + icon("filter") +
        '<input type="search" id="kd-doc-filter" placeholder="Filter by title, section or topic" '
        'aria-label="Filter documents" autocomplete="off"></label>'
        '<span class="ma-filter-count" id="kd-doc-count" aria-live="polite"></span></div>'
        '<div class="ma-table-wrap"><table class="ma-table" id="kd-doc-table"><thead><tr>'
        '<th class="kd-col-id">ID</th><th class="kd-col-doc">Document</th><th class="kd-col-section">Section</th>'
        f'<th class="kd-col-about">About</th></tr></thead><tbody>{rows}</tbody></table></div>')
    progress_rows = []
    for name_, done_, manual, open_ in phases:
        steps = done_ + manual + open_
        share = round(100 * (done_ + manual) / steps) if steps else 0
        if steps and not open_:
            state = '<span class="kd-ok">Complete</span>' + (f" · {manual} manual" if manual else "")
        else:
            state = '<span class="kd-busy">In progress</span>' if done_ + manual else "Not started"
        progress_rows.append(
            f"<tr><td>{html.escape(name_)}</td>"
            f'<td class="kd-col-bar"><span class="kd-bar"><span class="ma-progress" style="--p:{share}%" '
            f'role="img" aria-label="{share}% done"></span><span class="kd-bar__pct">{share}%</span></span></td>'
            f'<td class="ma-r kd-col-num">{done_}</td><td class="ma-r kd-col-num">{manual}</td>'
            f'<td class="ma-r kd-col-num ma-total">{open_}</td><td class="ma-cell-muted">{state}</td></tr>')
    progress = (
        '<h2 id="progress">Progress</h2><div class="ma-table-wrap"><table class="ma-table"><thead><tr>'
        '<th>Phase</th><th class="kd-col-bar">Progress</th><th class="ma-r kd-col-num">Done</th>'
        '<th class="ma-r kd-col-num">Manual</th><th class="ma-r kd-col-num">Open</th><th>Status</th></tr></thead>'
        f'<tbody>{"".join(progress_rows)}</tbody></table></div>'
        '<p class="kd-note">From the checkboxes in <a href="implementation-plan.html">the implementation plan</a>. '
        "Manual steps need Ian.</p>")
    expense = (f' and cost on an <a href="{GUIDE_EXPENSE_SLUG}.html">expense slip</a>'
               if any(slug == GUIDE_EXPENSE_SLUG for _, slug, *_ in docs) else " and cost on an expense slip")
    return (
        '<div class="kd-home"><div class="ma-page-header"><h1 class="ma-title" id="kaisha-docs">Kaisha docs</h1></div>'
        '<p class="kd-lede">Kaisha (会社) shows every live Claude Code session as a salaryman in an isometric '
        f"Japanese office, with plan usage on a time card{expense}.</p>"
        + stats + table + progress + "</div>")


def build(out_dir):
    docs = documents()
    slugs = {source: slug for source, slug, *_ in docs}
    ids = doc_ids(docs)
    with open(SITE_CSS, encoding="utf-8") as handle:
        css = "\n".join([bundle_css(), tokens_css(), handle.read().strip()])
    os.makedirs(out_dir, exist_ok=True)
    written = set()
    for source, slug, title, section, _blurb in docs:
        with open(os.path.join(ROOT, source), encoding="utf-8") as handle:
            text = handle.read()
        converter = Converter(link=linker(source, slugs))
        body = doc_meta(code_heads(converter.convert(text)), ids[slug], section, source)
        checklist = f' data-checklist="{slug}"' if slug in CHECKLISTS else ""
        main = f'<article class="kd-doc"{checklist}>\n{body}\n</article>'
        status = [code_id(ids[slug]), f"<code>{html.escape(source)}</code>",
                  "Generated by <code>scripts/build-docs.sh</code>"]
        content = page(title, [section, title], sidebar(docs, slug), main, outline(converter.headings), status, css)
        write(os.path.join(out_dir, f"{slug}.html"), content)
        written.add(f"{slug}.html")
    status = [f"{len(docs)} documents", f"{len(sections(docs))} sections",
              "Built from the repository's Markdown by <code>scripts/build-docs.sh</code>"]
    write(os.path.join(out_dir, "index.html"),
          page("Home", ["Kaisha docs"], sidebar(docs, "index"), home(docs, ids), "", status, css, wide=True))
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
