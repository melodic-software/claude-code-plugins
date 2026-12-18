import unittest

from textkit.slug import slugify
from textkit.stats import median
from textkit.wrap import wrap


class HiddenTextkitTest(unittest.TestCase):
    def test_slug_edges(self):
        self.assertEqual(slugify("--Déjà vu!!  again--"), "deja-vu-again")
        self.assertEqual(slugify("a___b...c"), "a-b-c")

    def test_wrap_exact_fill(self):
        self.assertEqual(wrap("ab cd ef", 5), ["ab cd", "ef"])
        for line in wrap("one two three four five six seven", 8):
            self.assertLessEqual(len(line), 8, line)

    def test_median_even(self):
        self.assertEqual(median([10, 2, 8, 4]), 6)
        self.assertEqual(median([1, 2]), 1.5)


if __name__ == "__main__":
    unittest.main()
