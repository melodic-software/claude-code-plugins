import io
import os
import unittest

from stockroom.cli import main
from stockroom.store import load_csv

from tests.helpers import write_csv


def run(argv):
    out = io.StringIO()
    main(argv, out=out)
    return out.getvalue().splitlines()


class CliTest(unittest.TestCase):
    def setUp(self):
        self.path = write_csv()
        self.addCleanup(os.remove, self.path)

    def test_list(self):
        self.assertEqual(len(run([self.path, "list"])), 3)

    def test_add(self):
        self.assertEqual(
            run([self.path, "add", "D400", "pin", "2,000"]), ["added D400"]
        )
        self.assertEqual(load_csv(self.path).get("D400").qty, 2000)

    def test_adjust(self):
        self.assertEqual(run([self.path, "adjust", "B200", "-5"]), ["B200 now 35"])

    def test_report(self):
        self.assertEqual(run([self.path, "report"]), ["3 skus, 1240 units"])
        self.assertEqual(
            run([self.path, "report", "--by-location"]),
            ["annex: 40 units", "main: 1200 units"],
        )


if __name__ == "__main__":
    unittest.main()
