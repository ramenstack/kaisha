"""Unit tests for the docs converter: python3 -I scripts/docs/test_markdown.py"""

import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from markdown import Converter, slug  # noqa: E402


def convert(text, link=lambda url: url):
    return Converter(link=link).convert(text)


class BlockTests(unittest.TestCase):
    def test_headings_get_github_ids_and_are_deduplicated(self):
        converter = Converter()
        out = converter.convert("## 9.4 State model\n\n## Notes\n\n## Notes")
        self.assertIn('<h2 id="94-state-model">', out)
        self.assertIn('id="notes-1"', out)
        self.assertEqual(converter.headings[0], (2, "94-state-model", "9.4 State model"))

    def test_nested_lists_and_ordered_start(self):
        out = convert("- a\n  - b\n    1. c\n- d\n\n3. three\n4. four")
        self.assertIn("<ul>\n<li>a\n<ul>\n<li>b\n<ol>\n<li>c</li>\n</ol></li>\n</ul></li>\n<li>d</li>", out)
        self.assertIn('<ol start="3">', out)

    def test_task_lists_cover_done_manual_and_open(self):
        out = convert("- [x] done\n- [~] MANUAL: later\n- [ ] open")
        self.assertIn('class="tasks"', out)
        self.assertIn('class="task task-done"', out)
        self.assertIn('class="task task-manual"', out)
        self.assertIn('class="task task-todo"', out)
        self.assertNotIn("[x]", out)

    def test_tables_with_alignment_pipes_in_code_and_escaped_pipes(self):
        out = convert("| A | B |\n|:--|--:|\n| `a|b` | c \\| d |")
        self.assertIn('<th style="text-align:left">A</th>', out)
        self.assertIn('<td style="text-align:right">c | d</td>', out)
        self.assertIn("<code>a|b</code>", out)

    def test_fenced_code_is_literal_and_labeled(self):
        out = convert("```swift\nlet x = \"<b>\" ** 2\n```")
        self.assertIn('<span class="code-lang">swift</span>', out)
        self.assertIn("&lt;b&gt;", out)
        self.assertNotIn("<strong>", out)

    def test_fence_inside_list_item(self):
        out = convert("1. Run:\n\n   ```bash\n   make\n   ```\n2. Done")
        self.assertIn("<li><p>Run:</p>\n<div class=\"code\">", out)
        self.assertIn("<li>Done</li>", out)

    def test_blockquote_rule_and_paragraph(self):
        out = convert("> **Note** here\n\n---\n\ntext")
        self.assertIn("<blockquote>\n<p><strong>Note</strong> here</p>\n</blockquote>", out)
        self.assertIn("<hr>", out)


class InlineTests(unittest.TestCase):
    def test_emphasis_code_strike_and_snake_case(self):
        out = Converter().inline("**bold** *it* _em_ ~~old~~ `a*b*c` snake_case_name")
        self.assertEqual(
            out, "<strong>bold</strong> <em>it</em> <em>em</em> <del>old</del> <code>a*b*c</code> snake_case_name")

    def test_links_are_rewritten_and_labels_keep_code(self):
        converter = Converter(link=lambda url: url.replace(".md", ".html"))
        out = converter.inline("See [`PRD.md`](PRD.md#goals) and <https://example.com>.")
        self.assertIn('<a href="PRD.html#goals"><code>PRD.md</code></a>', out)
        self.assertIn('<a href="https://example.com" rel="noopener noreferrer">https://example.com</a>', out)

    def test_raw_html_is_escaped(self):
        self.assertEqual(Converter().inline("<script>x</script>"), "&lt;script&gt;x&lt;/script&gt;")

    def test_javascript_urls_are_not_special(self):
        out = Converter().inline("[x](javascript:alert)")
        self.assertIn('href="javascript:alert"', out)  # link() decides; the builder only maps docs


class SlugTests(unittest.TestCase):
    def test_slug(self):
        self.assertEqual(slug("6. Functional Requirements"), "6-functional-requirements")
        self.assertEqual(slug("Phase 1 — Core Features"), "phase-1--core-features")


if __name__ == "__main__":
    unittest.main(verbosity=1)
