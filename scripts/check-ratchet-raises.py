#!/usr/bin/env python3
"""Fail when a change raises a lint ceiling without an approval line.

Compares .github/lint-ratchets.json in the checkout with the merge base of
<base-ref> and HEAD. A ceiling that the base does not have was 0 there, so a new
or renamed counter or file counts in full. Switching "break_glass" on is a raise
of 1.

A raise needs one more line in .github/approved-ceiling-raises.txt than the base
has with the same counter and sum:
    <counter> +<sum of its raises> <reason>

Exit codes: 0 clean, 1 a raise without approval, 2 could not run.
"""

from __future__ import annotations

import argparse
import json
import re
import shutil
import subprocess
import sys
from collections import Counter, defaultdict
from decimal import Decimal
from pathlib import Path
from typing import NoReturn, cast

MIN_PYTHON = (3, 12)
GIT = shutil.which("git") or "git"
RATCHETS = ".github/lint-ratchets.json"
APPROVALS = ".github/approved-ceiling-raises.txt"
APPROVAL = re.compile(r"^(\S+) \+(\d+(?:\.\d+)?) \S", re.MULTILINE)
BREAK_GLASS = "break_glass"

Ceilings = dict[str, int | Decimal]


def fail(message: str) -> NoReturn:
    print(f"check-ratchet-raises: {message}", file=sys.stderr)
    raise SystemExit(2)


def git(*args: str) -> str:
    result = subprocess.run(  # noqa: S603 # false-positive: no shell and no outside input, https://docs.astral.sh/ruff/rules/subprocess-without-shell-equals-true/
        [GIT, *args],
        capture_output=True,
        encoding="utf-8",
        check=False,
    )
    if result.returncode != 0:
        fail(f"git {args[0]} failed: {result.stderr.strip()}")
    return result.stdout


def ceilings_by_counter(text: str) -> dict[str, Ceilings]:
    data = cast(dict[str, object], json.loads(text, parse_float=Decimal))
    counters = cast(list[dict[str, object]], data["counters"])
    switch: dict[str, Ceilings] = {
        BREAK_GLASS: {"(switched on)": int(data.get(BREAK_GLASS) is True)}
    }
    return switch | {
        cast(str, counter["name"]): cast(
            Ceilings,
            counter["ceilings"]
            if "ceilings" in counter
            else {"(whole counter)": counter["ceiling"]},
        )
        for counter in counters
    }


def approvals(text: str) -> Counter[tuple[str, Decimal]]:
    return Counter((name, Decimal(amount)) for name, amount in APPROVAL.findall(text))


def approved_raises(base: str) -> defaultdict[str, Decimal]:
    on_base = git("ls-tree", "--name-only", base, "--", APPROVALS)
    before = git("show", f"{base}:{APPROVALS}") if on_base else ""
    file = Path(APPROVALS)
    after = file.read_text(encoding="utf-8") if file.exists() else ""
    approved: defaultdict[str, Decimal] = defaultdict(Decimal)
    for (name, amount), count in (approvals(after) - approvals(before)).items():
        approved[name] += amount * count
    return approved


def unapproved_raises(base: str) -> list[str]:
    before = ceilings_by_counter(git("show", f"{base}:{RATCHETS}"))
    after = ceilings_by_counter(Path(RATCHETS).read_text(encoding="utf-8"))
    approved = approved_raises(base)
    findings: list[str] = []
    for name, ceilings in after.items():
        old = before.get(name, {})
        raised = {
            path: ceiling
            for path, ceiling in sorted(ceilings.items())
            if ceiling > old.get(path, 0)
        }
        total = sum(ceiling - old.get(path, 0) for path, ceiling in raised.items())
        if total != approved[name]:
            findings.extend(
                f"{name}: {path} {old.get(path, 0)} -> {ceiling}"
                for path, ceiling in raised.items()
            )
            findings.append(f"{name}: raised by {total}, approved {approved[name]}")
    return findings


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=(__doc__ or "").split("\n", 1)[0])
    parser.add_argument("base_ref", metavar="base-ref")
    base_ref = cast(str, parser.parse_args(argv).base_ref)
    base = git("merge-base", "--end-of-options", base_ref, "HEAD").strip()
    try:
        findings = unapproved_raises(base)
    except (OSError, ValueError, KeyError, TypeError) as error:
        fail(f"cannot compare {RATCHETS} with {base_ref}: {error!r}")
    if not findings:
        print(f"check-ratchet-raises: no unapproved raise in {RATCHETS}")
        return 0
    print("\n".join(findings), file=sys.stderr)
    print(
        "check-ratchet-raises: fix the new findings and restore the ceilings. "
        f"If the raise is intended, commit a line in {APPROVALS} for the reviewer: "
        "<counter> +<sum of its raises> <reason>",
        file=sys.stderr,
    )
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
