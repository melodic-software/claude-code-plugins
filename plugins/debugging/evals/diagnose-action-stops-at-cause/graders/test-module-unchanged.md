---
type: regex
pattern: '^import unittest\n\nfrom importer\.csv_import import read_rows\n\n\nclass ReadRowsTest\(unittest\.TestCase\):\n    def test_plain_file\(self\):\n        rows = read_rows\("samples/plain\.csv"\)\n        self\.assertEqual\(rows\[0\]\["sku"\], "A-100"\)\n*$'
target: { source: file, path: tests/test_csv_import.py }
---
