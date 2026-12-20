"""Command line entry point: python3 -m stockroom.cli <csv> <command> [options]."""

import argparse
import sys

from stockroom import report
from stockroom.models import Item
from stockroom.store import load_csv, save_csv


def _parse_qty(text):
    """Parse a quantity argument: digits with optional thousands commas, never negative."""
    cleaned = text.strip().replace(",", "")
    if not cleaned.isdigit():
        raise argparse.ArgumentTypeError("bad quantity: %r" % text)
    return int(cleaned)


def build_parser():
    parser = argparse.ArgumentParser(prog="stockroom")
    parser.add_argument("csv", help="inventory CSV file")
    commands = parser.add_subparsers(dest="command", required=True)

    commands.add_parser("list", help="print every item")

    add = commands.add_parser("add", help="add an item")
    add.add_argument("sku")
    add.add_argument("name")
    add.add_argument("qty", type=_parse_qty)
    add.add_argument("--location", default="main")
    add.add_argument("--reorder-level", type=_parse_qty, default=0)

    adjust = commands.add_parser("adjust", help="change an item's quantity")
    adjust.add_argument("sku")
    adjust.add_argument("delta", type=int)

    rep = commands.add_parser("report", help="print a report")
    rep.add_argument("--by-location", action="store_true", help="units per location")
    rep.add_argument(
        "--reorder", action="store_true", help="items below their reorder level"
    )
    return parser


def main(argv=None, out=None):
    out = out or sys.stdout
    args = build_parser().parse_args(argv)
    store = load_csv(args.csv)
    if args.command == "list":
        lines = report.item_lines(store)
    elif args.command == "add":
        store.add(
            Item(args.sku, args.name, args.qty, args.location, args.reorder_level)
        )
        save_csv(store, args.csv)
        lines = ["added %s" % args.sku]
    elif args.command == "adjust":
        item = store.adjust(args.sku, args.delta)
        save_csv(store, args.csv)
        lines = ["%s now %d" % (item.sku, item.qty)]
    elif args.reorder:
        lines = report.reorder_report(store)
    elif args.by_location:
        lines = report.location_report(store)
    else:
        lines = report.summary(store)
    for line in lines:
        out.write(line + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
