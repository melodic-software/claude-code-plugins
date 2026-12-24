#!/usr/bin/env python3
"""Fail when a change loosens a lint ratchet without an approval line.

Compares .github/lint-ratchets.json in the checkout with the merge base of
<base-ref> and HEAD. A ceiling that the base does not have was 0 there, so a new
or renamed counter or file counts in full. A removed counter, a changed "command"
or "field", and switching "break_glass" on are each a raise of 1.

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

MEASURED_BY = ("command", "field")

Number = int | Decimal
Ceilings = dict[str, Number]
RatchetCounter = dict[str, object]
Raises = dict[str, tuple[Number, Number]]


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


def counters_by_name(text: str) -> dict[str, RatchetCounter]:
    data = cast(dict[str, object], json.loads(text, parse_float=Decimal))
    counters = cast(list[RatchetCounter], data["counters"])
    switch: dict[str, RatchetCounter] = {
        BREAK_GLASS: {"ceilings": {"(switched on)": int(data.get(BREAK_GLASS) is True)}}
    }
    return switch | {cast(str, counter["name"]): counter for counter in counters}


def ceilings_of(counter: RatchetCounter) -> Ceilings:
    if "ceilings" in counter:
        return cast(Ceilings, counter["ceilings"])
    return {"(whole counter)": cast(Number, counter["ceiling"])}


def raises_between(old: RatchetCounter | None, new: RatchetCounter | None) -> Raises:
    if new is None:
        return {"(counter removed)": (0, 1)}
    raises: Raises = {}
    before: Ceilings = {}
    if old is not None:
        before = ceilings_of(old)
        raises = {
            f"({key} changed)": (0, 1)
            for key in MEASURED_BY
            if old.get(key) != new.get(key)
        }
    for path, ceiling in sorted(ceilings_of(new).items()):
        if ceiling > before.get(path, 0):
            raises[path] = (before.get(path, 0), ceiling)
    return raises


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
    before = counters_by_name(git("show", f"{base}:{RATCHETS}"))
    after = counters_by_name(Path(RATCHETS).read_text(encoding="utf-8"))
    approved = approved_raises(base)
    findings: list[str] = []
    for name in after | before:
        raises = raises_between(before.get(name), after.get(name))
        total = sum(new - old for old, new in raises.values())
        if total != approved[name]:
            findings.extend(
                f"{name}: {what} {old} -> {new}" for what, (old, new) in raises.items()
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
        f"FIX    in {RATCHETS}, restore what the merge base with {base_ref} has, and "
        "fix the new findings in the code.\n"
        "       Not a fix: renaming a counter, or moving a finding to another file.\n"
        "       Only when the change is intended, tell the reviewer why: commit a line "
        f"in {APPROVALS}, <counter> +<sum of its raises> <reason>\n"
        "       The lines that this change adds for a counter must add up to its raise. "
        "Correct a line with a wrong sum. Remove a line for a counter that is not "
        "raised.",
        file=sys.stderr,
    )
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
