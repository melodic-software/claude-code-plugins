"""Expected values come from SPEC.md; this file is the spec's executable form."""

import unittest

from textkit.stats import mean, median, summary, word_lengths


class StatsTest(unittest.TestCase):
    def test_mean(self):
        self.assertEqual(mean([1, 2, 3, 4]), 2.5)

    def test_median_odd(self):
        self.assertEqual(median([3, 1, 2]), 2)

    def test_median_even_is_mean_of_middle_pair(self):
        self.assertEqual(median([4, 1, 3, 2]), 2.5)

    def test_empty(self):
        with self.assertRaises(ValueError):
            median([])

    def test_word_lengths(self):
        self.assertEqual(word_lengths("a bb ccc"), [1, 2, 3])

    def test_summary(self):
        self.assertEqual(
            summary("a bb ccc dddd"), {"words": 4, "mean": 2.5, "median": 2.5}
        )


if __name__ == "__main__":
    unittest.main()
