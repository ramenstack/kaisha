"""Tests for the perf audit's pure logic: python3 -I -B scripts/perf/test_audit.py"""

import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import audit  # noqa: E402


class PercentileTests(unittest.TestCase):
    def test_nearest_rank(self):
        values = list(range(1, 101))
        self.assertEqual(audit.percentile(values, 0.5), 50)
        self.assertEqual(audit.percentile(values, 0.95), 95)
        self.assertEqual(audit.percentile(values, 0.99), 99)
        self.assertIsNone(audit.percentile([], 0.5))

    def test_misses_push_the_tail(self):
        values = [10] * 98 + [float("inf")] * 2
        self.assertEqual(audit.percentile(values, 0.95), 10)
        self.assertEqual(audit.percentile(values, 0.99), float("inf"))


class MatchTests(unittest.TestCase):
    def test_first_matching_row_before_the_next_same_code(self):
        records = [
            (1_010, "sprite", "a", "coding"),
            (1_120, "sprite", "a", "thinking"),
            (1_250, "sprite", "a", "coding"),
        ]
        events = [("a", "coding", 1_000), ("a", "thinking", 1_100), ("a", "coding", 1_200)]
        latencies, misses = audit.match(records, ["sprite"], events)
        self.assertEqual(latencies, [10, 20, 50])
        self.assertEqual(misses, 0)

    def test_superseded_events_count_as_misses(self):
        records = [(1_300, "sprite", "a", "thinking")]
        events = [("a", "coding", 1_000), ("a", "thinking", 1_100), ("a", "coding", 1_200)]
        latencies, misses = audit.match(records, ["sprite"], events)
        self.assertEqual(misses, 2)
        self.assertEqual(sorted(latencies)[0], 200)

    def test_alternative_codes_and_fallback_kinds(self):
        records = [(1_005, "snapshot", "z", "done"), (1_030, "sprite", "b", "thinking")]
        events = [("z", ("done", "idle"), 1_000), ("b", ("thinking",), 1_000)]
        latencies, misses = audit.match(records, ["sprite", "snapshot"], events)
        self.assertEqual(latencies, [5, 30])
        self.assertEqual(misses, 0)


class SummaryTests(unittest.TestCase):
    def base(self):
        return {
            "hook_to_sprite_ms": [10] * 100, "registry_to_sprite_ms": [20] * 10, "bridge_hook_ms": [7] * 100,
            "statusline_added_ms": [6] * 100, "cold_launch_ms": 400.0, "cpu_visible_pct": 2.0,
            "cpu_hidden_pct": 0.4, "rss_peak_mb": 100.0, "needs_you_dropped": 0,
        }

    def test_all_within_budget(self):
        table, failures = audit.summarize(self.base())
        self.assertEqual(failures, 0)
        self.assertNotIn("FAIL", table)

    def test_a_miss_fails_and_a_string_skips(self):
        results = self.base()
        results["bridge_hook_ms"] = [7] * 90 + [100] * 10
        results["cold_launch_ms"] = "not measured (display asleep)"
        table, failures = audit.summarize(results)
        self.assertEqual(failures, 1)
        self.assertIn("SKIP", table)
        self.assertIn("FAIL", table)


if __name__ == "__main__":
    unittest.main(verbosity=1)
