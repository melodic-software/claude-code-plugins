#!/usr/bin/env python3

from __future__ import annotations

import re
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from digest_fences import (  # noqa: E402  # outside-limit: sys.dont_write_bytecode works only when it is set before the import
    ATX_H2,
    Failures,
    outside_fences,
    parse_gate_args,
    read_text,
    run_gate,
    split_lines,
)

PROG = "check-prose-terms"

TERMS: tuple[tuple[str, re.Pattern[str]], ...] = (
    ("unit NN", re.compile(r"\bunit[ \t]+\d+\b", re.IGNORECASE)),
    ("SOURCES.md", re.compile(r"\bSOURCES\.md\b", re.IGNORECASE)),
)
PREAMBLE = "(before the first ## heading)"


def prose_lines(text: str):
    section = PREAMBLE
    lines = outside_fences(
        split_lines(text),
        unclosed="a fence is never closed; the rest of the digest was not read",
    )
    for idx, line in lines:
        heading = ATX_H2.match(line)
        if heading:
            section = heading.group(2)
        yield idx + 1, section, line


def check_digest(path: str, failures: Failures) -> int:
    text = read_text(path, PROG, "digest")
    try:
        lines = list(prose_lines(text))
    except ValueError as exc:
        failures.add(f"{path}: {exc}.")
        return 0
    if not any(line.strip() for _idx, _section, line in lines):
        failures.add(
            f"{path}: no prose outside fences; nothing to parse is not a PASS."
        )
        return 0
    for idx, section, line in lines:
        for label, pattern in TERMS:
            match = pattern.search(line)
            if match:
                failures.add(
                    f"{path}: line {idx}, section {section!r}: pipeline term "
                    f"{label!r} in prose ({match.group(0)!r}). Digest prose "
                    f"states the documented mechanism, not the run."
                )
    return len(lines)


def main(argv: list[str] | None = None) -> int:
    args = parse_gate_args(
        PROG,
        "Gate digest prose sections against built-in pipeline terms.",
        argv,
        with_source=False,
    )

    failures = Failures(PROG)
    scanned = 0
    for path in args.digests:
        scanned += check_digest(path, failures)

    if failures.items:
        failures.report_suppressed()
        print(
            f"{PROG}: FAILED -- {len(failures.items)} failure(s) across "
            f"{len(args.digests)} digest(s)."
        )
        return 1

    names = ", ".join(label for label, _ in TERMS)
    print(
        f"{PROG}: PASS -- exercised: {len(args.digests)} digest(s), "
        f"{scanned} prose line(s) outside fences scanned for the built-in "
        f"terms {names}. Fence payloads were not read, and org or "
        f"session-visible terms are not checked."
    )
    return 0


if __name__ == "__main__":
    run_gate(PROG, main)
