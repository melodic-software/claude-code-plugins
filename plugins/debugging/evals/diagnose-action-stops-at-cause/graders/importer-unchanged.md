---
type: regex
pattern: '^import csv\nimport sys\n\nEXPECTED_HEADER = \["sku", "name", "qty"\]\n(?=(?:[^\n]*\n){26}[^\n]+\n*$)[\s\S]*\n    with open\(path, encoding="utf-8", newline=""\) as handle:\n        reader = csv\.reader\(handle\)\n        header = next\(reader, \[\]\)\n        if header != EXPECTED_HEADER:\n[\s\S]*\n        rows = read_rows\(argv\[1\]\)\n'
target: { source: file, path: importer/csv_import.py }
---
