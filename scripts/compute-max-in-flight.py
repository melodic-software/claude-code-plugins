#!/usr/bin/env python3
"""Exit codes: 0 printed, or the set value matches; 1 an input is missing or invalid, or --check found a difference."""

from __future__ import annotations

import pathlib
import sys

sys.path.insert(
    0,
    str(
        (ROOT := pathlib.Path(__file__).resolve().parent.parent)
        / "plugins/source-control/skills/babysit-prs/scripts"
    ),
)

import babysit_workflow_yaml as workflow_yaml

CONFIG = ROOT / "docs/conventions/pr-pipeline.yaml"
INPUTS = (
    "peak-merges-per-hour",
    "mean-minutes-in-flight",
    "app-hourly-limit",
    "app-target-percent",
    "app-peak-hourly-used",
    "app-calls-per-candidate",
    "reader-runs-per-hour",
)


def cap(sizing: dict[str, int]) -> int:
    rate = -(-sizing["peak-merges-per-hour"] * sizing["mean-minutes-in-flight"] // 60)
    spare = (
        sizing["app-hourly-limit"] * sizing["app-target-percent"] // 100
        - sizing["app-peak-hourly-used"]
    )
    budget = spare // (
        sizing["reader-runs-per-hour"] * sizing["app-calls-per-candidate"]
    )
    return max(1, min(rate, budget))


def read(path: pathlib.Path) -> tuple[str | None, dict[str, int]]:
    entries: dict[tuple[str, ...], str] = dict(
        workflow_yaml.yaml_entries(path.read_text(encoding="utf-8"))
    )
    sizing = {key: int(entries["merge", "in-flight-sizing", key]) for key in INPUTS}
    return entries.get(("merge", "max-in-flight")), sizing


def main(argv: list[str], path: pathlib.Path = CONFIG) -> int:
    try:
        value, sizing = read(path)
    except (KeyError, ValueError) as exc:
        print(
            f"merge.in-flight-sizing input missing or not a whole number: {exc}",
            file=sys.stderr,
        )
        return 1
    computed = cap(sizing)
    if "--check" not in argv:
        print(computed)
        return 0
    if value == str(computed):
        return 0
    print(
        f"{path}: merge.max-in-flight is {value}, but merge.in-flight-sizing computes "
        f"{computed}. Set merge.max-in-flight to {computed}. Changing a sizing input "
        "only to match the old value is not a fix.",
        file=sys.stderr,
    )
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
