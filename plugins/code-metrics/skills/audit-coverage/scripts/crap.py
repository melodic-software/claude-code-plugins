#!/usr/bin/env python3
from __future__ import annotations

import argparse
import sys

MIN_PYTHON = (3, 10)


def crap(comp: int, cov: float | None) -> float | None:
    if comp < 0:
        raise ValueError("complexity must not be negative")
    if cov is None:
        return None
    if cov < 0 or cov > 100:
        raise ValueError("coverage must be a percentage between 0 and 100")
    return comp * comp * (1 - cov / 100.0) ** 3 + comp


def render(value: float | None) -> str:
    if value is None:
        return "null"
    rounded = round(value, 3)
    if rounded == int(rounded):
        return str(int(rounded))
    return f"{rounded:.3f}".rstrip("0")


def _coverage(text: str) -> float | None:
    if text.strip().lower() in ("null", "none"):
        return None
    return float(text)


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(prog="crap.py")
    parser.add_argument("--comp", required=True, type=int)
    parser.add_argument("--cov", required=True)
    args = parser.parse_args(argv)
    print(render(crap(args.comp, _coverage(args.cov))))
    return 0


if __name__ == "__main__":
    if sys.version_info < MIN_PYTHON:
        print(
            f"crap.py needs Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or later",
            file=sys.stderr,
        )
        sys.exit(2)
    try:
        sys.exit(main(sys.argv[1:]))
    except ValueError as exc:
        print(f"crap.py: {exc}", file=sys.stderr)
        sys.exit(2)
