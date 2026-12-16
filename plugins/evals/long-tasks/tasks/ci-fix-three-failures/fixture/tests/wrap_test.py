import unittest

from textkit.wrap import fill, indent, wrap


class WrapTest(unittest.TestCase):
    def test_fits_on_one_line(self):
        self.assertEqual(wrap("one two", 7), ["one two"])

    def test_breaks_at_width(self):
        self.assertEqual(wrap("aaa bbb ccc", 7), ["aaa bbb", "ccc"])

    def test_no_line_exceeds_width(self):
        for line in wrap("the quick brown fox jumps over the lazy dog", 9):
            self.assertLessEqual(len(line), 9, line)

    def test_long_word(self):
        self.assertEqual(
            wrap("supercalifragilistic x", 5), ["supercalifragilistic", "x"]
        )

    def test_fill(self):
        self.assertEqual(fill("aa bb", 2), "aa\nbb")

    def test_indent(self):
        self.assertEqual(indent(["a", "", "b"], "> "), ["> a", "", "> b"])

    def test_bad_width(self):
        with self.assertRaises(ValueError):
            wrap("x", 0)


if __name__ == "__main__":
    unittest.main()
