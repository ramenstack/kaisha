"""A small, dependency-free GitHub-flavored Markdown → HTML converter for Kaisha's docs.

Covers what the docs use: ATX headings (with GitHub-style ids), paragraphs, nested ordered and
unordered lists, task lists ([ ] / [x] / [~]), tables with alignment, fenced code blocks,
blockquotes, horizontal rules, and inline code, bold, italic, strikethrough, links and
autolinks. Raw HTML in the source is escaped, never passed through.
"""

import html
import re

FENCE = re.compile(r"^(\s*)(```+|~~~+)\s*([\w+-]*)\s*$")
HEADING = re.compile(r"^(#{1,6})\s+(.*?)\s*#*\s*$")
RULE = re.compile(r"^\s{0,3}(-\s*){3,}$|^\s{0,3}(\*\s*){3,}$|^\s{0,3}(_\s*){3,}$")
LIST_ITEM = re.compile(r"^(\s*)([-*+]|\d{1,9}[.)])\s+(.*)$")
TABLE_SEPARATOR = re.compile(r"^\s*\|?\s*:?-{1,}:?\s*(\|\s*:?-{1,}:?\s*)*\|?\s*$")
TASK = re.compile(r"^\[([ xX~])\]\s+")


class Converter:
    """Converts one document. `link` rewrites link targets; `heading` collects the outline."""

    def __init__(self, link=lambda url: url):
        self.link = link
        self.headings = []  # (level, id, text)
        self._ids = {}

    # ----- blocks -----------------------------------------------------------------------------

    def convert(self, text):
        lines = text.replace("\r\n", "\n").replace("\t", "    ").split("\n")
        return "\n".join(self._blocks(lines))

    def _blocks(self, lines):
        out = []
        i = 0
        while i < len(lines):
            line = lines[i]
            if not line.strip():
                i += 1
                continue
            fence = FENCE.match(line)
            if fence:
                i = self._fence(lines, i, fence, out)
                continue
            heading = HEADING.match(line)
            if heading:
                out.append(self._heading(len(heading.group(1)), heading.group(2)))
                i += 1
                continue
            if RULE.match(line):
                out.append("<hr>")
                i += 1
                continue
            if line.lstrip().startswith(">"):
                i = self._blockquote(lines, i, out)
                continue
            if self._is_table(lines, i):
                i = self._table(lines, i, out)
                continue
            if LIST_ITEM.match(line):
                i = self._list(lines, i, out)
                continue
            i = self._paragraph(lines, i, out)
        return out

    def _fence(self, lines, i, match, out):
        indent, marker, language = len(match.group(1)), match.group(2), match.group(3)
        body = []
        i += 1
        while i < len(lines):
            closing = FENCE.match(lines[i])
            if closing and closing.group(2).startswith(marker[0]) and len(closing.group(2)) >= len(marker) \
                    and not closing.group(3):
                i += 1
                break
            line = lines[i]
            body.append(line[indent:] if line[:indent].strip() == "" else line.lstrip())
            i += 1
        code = html.escape("\n".join(body))
        label = f'<span class="code-lang">{html.escape(language)}</span>' if language else ""
        klass = f' class="language-{html.escape(language)}"' if language else ""
        out.append(f'<div class="code">{label}<pre><code{klass}>{code}</code></pre></div>')
        return i

    def _heading(self, level, text):
        plain = re.sub(r"[`*_~]", "", re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", text))
        anchor = self._unique_id(slug(plain))
        self.headings.append((level, anchor, plain))
        return (f'<h{level} id="{anchor}">{self.inline(text)}'
                f'<a class="anchor" href="#{anchor}" aria-label="Link to this section">#</a></h{level}>')

    def _unique_id(self, base):
        base = base or "section"
        count = self._ids.get(base, 0)
        self._ids[base] = count + 1
        return base if count == 0 else f"{base}-{count}"

    def _blockquote(self, lines, i, out):
        inner = []
        while i < len(lines) and lines[i].strip() and lines[i].lstrip().startswith(">"):
            inner.append(re.sub(r"^\s*>\s?", "", lines[i]))
            i += 1
        out.append("<blockquote>\n" + "\n".join(self._blocks(inner)) + "\n</blockquote>")
        return i

    @staticmethod
    def _is_table(lines, i):
        return ("|" in lines[i] and i + 1 < len(lines) and "|" in lines[i + 1]
                and TABLE_SEPARATOR.match(lines[i + 1]) is not None and "-" in lines[i + 1])

    @staticmethod
    def _cells(line):
        line = line.strip()
        if line.startswith("|"):
            line = line[1:]
        if line.endswith("|") and not line.endswith("\\|"):
            line = line[:-1]
        cells, current, in_code = [], "", False
        for index, char in enumerate(line):
            if char == "`":
                in_code = not in_code
            if char == "|" and not in_code and (index == 0 or line[index - 1] != "\\"):
                cells.append(current)
                current = ""
            else:
                current += char
        cells.append(current)
        return [cell.strip().replace("\\|", "|") for cell in cells]

    def _table(self, lines, i, out):
        header = self._cells(lines[i])
        aligns = []
        for spec in self._cells(lines[i + 1]):
            left, right = spec.startswith(":"), spec.endswith(":")
            aligns.append("center" if left and right else "right" if right else "left" if left else None)
        i += 2
        rows = []
        while i < len(lines) and lines[i].strip() and "|" in lines[i]:
            rows.append(self._cells(lines[i]))
            i += 1

        def cell(tag, text, column):
            align = aligns[column] if column < len(aligns) else None
            style = f' style="text-align:{align}"' if align else ""
            return f"<{tag}{style}>{self.inline(text)}</{tag}>"

        head = "".join(cell("th", text, n) for n, text in enumerate(header))
        body = "\n".join(
            "<tr>" + "".join(cell("td", row[n] if n < len(row) else "", n) for n in range(len(header))) + "</tr>"
            for row in rows)
        out.append(f'<div class="table"><table>\n<thead><tr>{head}</tr></thead>\n<tbody>\n{body}\n</tbody>\n'
                   f"</table></div>")
        return i

    def _list(self, lines, i, out):
        first = LIST_ITEM.match(lines[i])
        base_indent = len(first.group(1))
        ordered = first.group(2)[0].isdigit()
        start = int(first.group(2)[:-1]) if ordered else 1
        items = []
        while i < len(lines):
            match = LIST_ITEM.match(lines[i])
            if not match or len(match.group(1)) != base_indent or match.group(2)[0].isdigit() != ordered:
                break
            content_indent = len(match.group(1)) + len(match.group(2)) + 1
            body = [match.group(3)]
            i += 1
            while i < len(lines):
                line = lines[i]
                if not line.strip():
                    # A blank line ends the item unless indented content follows.
                    nxt = next((l for l in lines[i + 1:] if l.strip()), None)
                    if nxt is not None and len(nxt) - len(nxt.lstrip()) > base_indent:
                        body.append("")
                        i += 1
                        continue
                    break
                indent = len(line) - len(line.lstrip())
                if indent > base_indent:
                    body.append(line[min(indent, content_indent):] if indent >= content_indent else line.lstrip())
                    i += 1
                    continue
                sibling = LIST_ITEM.match(line)
                if sibling or self._starts_block(line):
                    break
                body.append(line.strip())  # lazy continuation
                i += 1
            items.append(body)
            # Skip blank lines between items of the same list.
            j = i
            while j < len(lines) and not lines[j].strip():
                j += 1
            nxt = LIST_ITEM.match(lines[j]) if j < len(lines) else None
            if nxt and len(nxt.group(1)) == base_indent and nxt.group(2)[0].isdigit() == ordered:
                i = j
            else:
                break

        rendered = []
        has_tasks = False
        for body in items:
            task = TASK.match(body[0])
            klass = ""
            prefix = ""
            if task:
                has_tasks = True
                state = task.group(1).lower()
                body = [body[0][task.end():]] + body[1:]
                kind, glyph, label = {"x": ("done", "✓", "done"), "~": ("manual", "~", "manual"),
                                      " ": ("todo", "", "to do")}[state]
                klass = f' class="task task-{kind}"'
                prefix = f'<span class="checkbox" role="img" aria-label="{label}">{glyph}</span>'
            blocks = self._blocks(body)
            # Tight items (no blank lines inside) render their first paragraph without <p>.
            if "" not in body and blocks and blocks[0].startswith("<p>"):
                blocks[0] = blocks[0][3:-4]
            rendered.append(f"<li{klass}>{prefix}" + "\n".join(blocks) + "</li>")
        tag = "ol" if ordered else "ul"
        attrs = f' start="{start}"' if ordered and start != 1 else ""
        if has_tasks:
            attrs += ' class="tasks"'
        out.append(f"<{tag}{attrs}>\n" + "\n".join(rendered) + f"\n</{tag}>")
        return i

    def _starts_block(self, line):
        return bool(FENCE.match(line) or HEADING.match(line) or RULE.match(line) or line.lstrip().startswith(">"))

    def _paragraph(self, lines, i, out):
        text = []
        while i < len(lines) and lines[i].strip():
            line = lines[i]
            if text and (self._starts_block(line) or LIST_ITEM.match(line) or self._is_table(lines, i)):
                break
            text.append(line.strip())
            i += 1
        out.append("<p>" + self.inline("\n".join(text)) + "</p>")
        return i

    # ----- inline -----------------------------------------------------------------------------

    def inline(self, text):
        stash = []
        text = self._inline(text, stash)
        while "\x00" in text:
            text = re.sub(r"\x00(\d+)\x00", lambda m: stash[int(m.group(1))], text)
        return text

    def _inline(self, text, stash):
        """Formats inline syntax; protected fragments go to the shared `stash` as placeholders."""

        def keep(fragment):
            stash.append(fragment)
            return f"\x00{len(stash) - 1}\x00"

        # Code spans first: their contents are literal.
        text = re.sub(r"(`+)(.+?)\1", lambda m: keep(f"<code>{html.escape(m.group(2).strip())}</code>"), text)
        # Autolinks <https://…>.
        text = re.sub(r"<(https?://[^\s>]+)>", lambda m: keep(self._anchor(m.group(1), html.escape(m.group(1)))), text)
        # Links [text](url).
        text = re.sub(r"\[((?:[^\[\]]|\[[^\]]*\])+)\]\(([^)\s]+)(?:\s+\"([^\"]*)\")?\)",
                      lambda m: keep(self._anchor(m.group(2), self._inline(m.group(1), stash))), text)
        text = html.escape(text, quote=False)
        text = re.sub(r"\*\*(?=\S)(.+?)(?<=\S)\*\*", r"<strong>\1</strong>", text)
        text = re.sub(r"(?<![\w*])\*(?=[^\s*])(.+?)(?<=[^\s*])\*(?![\w*])", r"<em>\1</em>", text)
        text = re.sub(r"(?<![\w])_(?=\S)(.+?)(?<=\S)_(?![\w])", r"<em>\1</em>", text)
        text = re.sub(r"~~(?=\S)(.+?)(?<=\S)~~", r"<del>\1</del>", text)
        text = re.sub(r"(?<![\"'=>\w/])(https?://[^\s<)]+[^\s<).,;:!?])",
                      lambda m: self._anchor(m.group(1), m.group(1)), text)
        return text.replace("  \n", "<br>\n")

    def _anchor(self, url, label):
        href = self.link(html.unescape(url))
        external = href.startswith(("http://", "https://"))
        extra = ' rel="noopener noreferrer"' if external else ""
        return f'<a href="{html.escape(href, quote=True)}"{extra}>{label}</a>'


def slug(text):
    """GitHub-style heading id."""
    text = text.strip().lower()
    text = re.sub(r"[^\w\- ]", "", text, flags=re.UNICODE)
    return re.sub(r" ", "-", text)
