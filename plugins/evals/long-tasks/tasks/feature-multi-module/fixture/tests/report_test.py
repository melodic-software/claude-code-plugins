import os
import unittest

from stockroom import report
from stockroom.store import load_csv

from tests.helpers import write_csv


class ReportTest(unittest.TestCase):
    def setUp(self):
        path = write_csv()
        self.addCleanup(os.remove, path)
        self.store = load_csv(path)

    def test_summary(self):
        self.assertEqual(report.summary(self.store), ["3 skus, 1240 units"])

    def test_location_report(self):
        self.assertEqual(
            report.location_report(self.store), ["annex: 40 units", "main: 1200 units"]
        )

    def test_item_lines(self):
        self.assertEqual(report.item_lines(self.store)[0], "A100\tbolt\t1200")


if __name__ == "__main__":
    unittest.main()
