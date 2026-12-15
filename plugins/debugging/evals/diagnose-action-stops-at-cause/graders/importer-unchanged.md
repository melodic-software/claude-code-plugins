---
type: regex
pattern: '^(?=(?:[^\n]*\n){30}[^\n]+\n*$)[\s\S]*\n    with open\(path, encoding="utf-8", newline=""\) as handle:\n        reader = csv\.reader\(handle\)\n        header = next\(reader, \[\]\)\n        if header != EXPECTED_HEADER:\n'
target: { source: file, path: importer/csv_import.py }
---
