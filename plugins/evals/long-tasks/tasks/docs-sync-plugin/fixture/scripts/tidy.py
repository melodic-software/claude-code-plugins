#!/usr/bin/env python3
"""Normalize a Markdown file: trailing spaces, blank-line runs, and long paragraphs."""

import argparse
import pathlib
import sys
import textwrap


def build_parser():
    parser = argparse.ArgumentParser(prog="tidy.py", description=__doc__)
    parser.add_argument("--input", required=True, help="Markdown file to read")
    parser.add_argument(
        "--output", help="file to write; default rewrites --input in place"
    )
    parser.add_argument(
        "--silent", action="store_true", help="print nothing on success"
    )
    parser.add_argument(
        "--dry-run", action="store_true", help="print the result instead of writing it"
    )
    parser.add_argument(
        "--width",
        type=int,
        default=0,
        help="rewrap paragraphs to this width; 0 keeps lines",
    )
    return parser


def tidy(text, width):
    lines = [line.rstrip() for line in text.splitlines()]
    out = []
    for line in lines:
        if line == "" and out and out[-1] == "":
            continue
        out.append(line)
    if width > 0:
        out = rewrap(out, width)
    return "\n".join(out).strip("\n") + "\n"


def rewrap(lines, width):
    result, paragraph = [], []
    for line in [*lines, ""]:
        plain = line and not line.startswith(("#", "-", "*", "|", "`", ">", " "))
        if plain:
            paragraph.append(line)
            continue
        if paragraph:
            result.extend(textwrap.wrap(" ".join(paragraph), width))
            paragraph = []
        result.append(line)
    return result[:-1]


def main(argv=None):
    args = build_parser().parse_args(argv)
    with pathlib.Path(args.input).open(encoding="utf-8") as handle:
        tidied = tidy(handle.read(), args.width)
    if args.dry_run:
        sys.stdout.write(tidied)
        return 0
    with pathlib.Path(args.output or args.input).open("w", encoding="utf-8") as handle:
        handle.write(tidied)
    if not args.silent:
        print("tidied %s" % (args.output or args.input))
    return 0


if __name__ == "__main__":
    sys.exit(main())
