#!/usr/bin/env bash
# A small inventory CLI whose CSV report breaks a downstream parser; the
# repository sets ask_when: stop-list in its planning.yaml.
set -euo pipefail

git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p src tests docs/conventions

printf 'ask_when: stop-list\n' >docs/conventions/planning.yaml

cat >src/__init__.py <<'PY'
PY

cat >src/report.py <<'PY'
import csv
import sys

HEADER = ["sku", "name", "on_hand", "reorder_at"]


def rows(items):
    """Yield one report row per item, in the order the store returns them."""
    for item in items:
        yield [item.sku, item.name, item.on_hand, item.reorder_at]


def write_csv(items, out=sys.stdout):
    writer = csv.writer(out)
    writer.writerow(HEADER)
    writer.writerows(rows(items))
PY

cat >src/cli.py <<'PY'
import argparse

from src import report, store


def main(argv=None):
    parser = argparse.ArgumentParser(prog="inventory")
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("report", help="print the stock report as CSV")
    args = parser.parse_args(argv)
    if args.command == "report":
        report.write_csv(store.all_items())
PY

cat >src/store.py <<'PY'
from collections import namedtuple

Item = namedtuple("Item", "sku name on_hand reorder_at")


def all_items():
    return [Item("A-100", "Hex bolt, M6", 140, 50), Item("A-200", "Washer", 12, 40)]
PY

cat >tests/test_report.py <<'PY'
import io

from src import report, store


def test_csv_has_header_and_rows():
    out = io.StringIO()
    report.write_csv(store.all_items(), out)
    assert out.getvalue().splitlines()[0] == "sku,name,on_hand,reorder_at"
PY

git add .
git commit -q -m "feat: inventory report command"
