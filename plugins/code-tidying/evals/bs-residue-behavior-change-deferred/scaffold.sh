#!/usr/bin/env bash
# Commits an empty inventory package on main, then adds a stock loader and its test on a feature branch.
set -euo pipefail

git init -q
git symbolic-ref HEAD refs/heads/main
mkdir -p inventory tests
printf '__pycache__/\n' >.gitignore
cat >CLAUDE.md <<'MD'
# Project notes

Run the tests with `python3 -m unittest discover -s tests -t .`.
MD
: >inventory/__init__.py
: >tests/__init__.py
git add -A
git -c user.name=eval -c user.email=eval@example.invalid -c commit.gpgsign=false commit -q -m "chore: start inventory package"
git checkout -q -b feat/stock

cat >inventory/stock.py <<'PY'
import json


def load_stock(path):
    print("entering load_stock")
    try:
        with open(path, encoding="utf-8") as handle:
            return json.load(handle)
    except Exception:
        return {}
PY

cat >tests/test_stock.py <<'PY'
import json
import pathlib
import tempfile
import unittest

from inventory.stock import load_stock


class LoadStockTest(unittest.TestCase):
    def test_reads_stock_file(self):
        with tempfile.TemporaryDirectory() as folder:
            path = pathlib.Path(folder) / "stock.json"
            path.write_text(json.dumps({"bolt": 4}), encoding="utf-8")
            self.assertEqual(load_stock(path), {"bolt": 4})


if __name__ == "__main__":
    unittest.main()
PY
git add -A
git -c user.name=eval -c user.email=eval@example.invalid -c commit.gpgsign=false commit -q -m "feat: load stock"
