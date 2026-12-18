import unittest

from textkit.slug import ascii_fold, is_slug, slugify, unique_slug


class SlugTest(unittest.TestCase):
    def test_ascii_fold(self):
        self.assertEqual(ascii_fold("Café"), "Cafe")

    def test_simple(self):
        self.assertEqual(slugify("Hello World"), "hello-world")

    def test_punctuation_runs_collapse(self):
        self.assertEqual(slugify("Hello,  World!"), "hello-world")

    def test_max_length(self):
        self.assertEqual(slugify("a b c d", max_length=3), "a-b")

    def test_is_slug(self):
        self.assertTrue(is_slug("hello-world"))
        self.assertFalse(is_slug("Hello World"))

    def test_unique_slug(self):
        self.assertEqual(unique_slug("Hello", {"hello", "hello-2"}), "hello-3")


if __name__ == "__main__":
    unittest.main()
