#!/usr/bin/env python3
"""Fail when a change raises a lint ceiling of a file that its base already has.

Compares .github/lint-ratchets.json in the checkout with the merge base of
<base-ref> and HEAD. A file that the base has without a ceiling had ceiling 0.
A file that is new since the base is not compared.

A counter may rise only when the change adds a rule to it and its goal states
the new total: "New start <total of its ceilings> with <rule>[, <rule>]".

Exit codes: 0 clean, 1 a raised ceiling, 2 could not run.
"""

from __future__ import annotations

import argparse
import ast
import json
import re
import subprocess
import sys
from collections.abc import Callable
from pathlib import Path
from typing import NoReturn, cast

MIN_PYTHON = (3, 12)
RATCHETS = ".github/lint-ratchets.json"
NEW_START = re.compile(r"New start (\d+) with ([\w/]+(?:, [\w/]+)*)")

Ceilings = dict[str, float]


def fail(message: str) -> NoReturn:
    print(f"check-ratchet-raises: {message}", file=sys.stderr)
    raise SystemExit(2)


def git(*args: str) -> str:
    result = subprocess.run(  # noqa: S603
        ["git", *args],  # noqa: S607
        capture_output=True,
        encoding="utf-8",
        check=False,
    )
    if result.returncode != 0:
        fail(f"git {args[0]} failed: {result.stderr.strip()}")
    return result.stdout


def checkout_text(path: str) -> str:
    return Path(path).read_text(encoding="utf-8")


def biome_rules(text: str) -> set[str]:
    for node in ast.parse(text).body:
        if isinstance(node, ast.Assign) and any(
            isinstance(target, ast.Name) and target.id == "BIOME_BASELINED_RULES"
            for target in node.targets
        ):
            return set(cast(tuple[str, ...], ast.literal_eval(node.value)))
    fail("scripts/lint-ratchet.py has no BIOME_BASELINED_RULES")


def pyright_rules(text: str) -> set[str]:
    config = cast(dict[str, object], json.loads(text))
    return {
        key
        for key, level in config.items()
        if key.startswith("report") and level not in (False, "none")
    }


RULES: dict[str, tuple[str, Callable[[str], set[str]]]] = {
    "biome-violations": ("scripts/lint-ratchet.py", biome_rules),
    "pyright-violations": ("pyrightconfig.json", pyright_rules),
}


def counters(text: str) -> dict[str, tuple[str, Ceilings]]:
    data = cast(dict[str, list[dict[str, object]]], json.loads(text))
    return {
        cast(str, counter["name"]): (
            cast(str, counter["goal"]),
            cast(Ceilings, counter["ceilings"]),
        )
        for counter in data["counters"]
    }


def states_new_start(name: str, goal: str, total: float, base: str) -> bool:
    if name not in RULES:
        return False
    path, parse = RULES[name]
    added = parse(checkout_text(path)) - parse(git("show", f"{base}:{path}"))
    return any(
        int(match[1]) == total and set(match[2].split(", ")) <= added
        for match in NEW_START.finditer(goal)
    )


def raised_ceilings(base: str) -> list[str]:
    base_files = set(git("ls-tree", "-r", "-z", "--name-only", base).split("\0"))
    if RATCHETS not in base_files:
        return []
    before = counters(git("show", f"{base}:{RATCHETS}"))
    findings: list[str] = []
    for name, (goal, ceilings) in counters(checkout_text(RATCHETS)).items():
        if name not in before:
            continue
        old = before[name][1]
        raised = [
            f"{name}: {path} {old.get(path, 0)} -> {ceiling}"
            for path, ceiling in sorted(ceilings.items())
            if path in base_files and ceiling > old.get(path, 0)
        ]
        if raised and not states_new_start(name, goal, sum(ceilings.values()), base):
            findings.extend(raised)
    return findings


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=(__doc__ or "").split("\n", 1)[0])
    parser.add_argument("base_ref", metavar="base-ref")
    base_ref = cast(str, parser.parse_args(argv).base_ref)
    base = git("merge-base", "--end-of-options", base_ref, "HEAD").strip()
    try:
        findings = raised_ceilings(base)
    except (OSError, ValueError, KeyError, TypeError, SyntaxError) as error:
        fail(f"cannot compare {RATCHETS} with {base_ref}: {error!r}")
    if not findings:
        print(f"check-ratchet-raises: no ceiling in {RATCHETS} is above {base_ref}")
        return 0
    print("\n".join(findings), file=sys.stderr)
    print(
        f"check-ratchet-raises: {len(findings)} raised ceiling(s) in {RATCHETS}. "
        "Fix: remove the new findings from each file and restore its ceiling. "
        "Only a change that adds a rule may raise a ceiling: its counter's goal "
        'then says "New start <total> with <rule>".',
        file=sys.stderr,
    )
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
