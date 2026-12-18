#!/usr/bin/env python3
"""Drop pr-merge candidates the gate refuses on their list payload alone.

The merge workflow lists candidates with their labels, then runs the gate once per
candidate; each gate run spends tens of lane-token calls before it refuses a
held pull request. A hold label, the human-gated one included
(`babysit_merge.evaluate`), refuses whatever else the gate finds, so this
drops such a candidate before the gate starts. It makes no API call. The gate still checks every hold itself.

When every candidate is held, one stays, so a gate process still sweeps the
merge queue and dequeues any held entry the identity queued.

`--human-gated` names the tracker's human-gated role label, resolved by the
caller as `babysit_postmerge._role_label` resolves it (default `needs-human`),
and each `--hold-label` one of the tracker binding's `config.merge_hold_labels`,
which hold with the built-in ones (`babysit_merge.hold_labels`).
Reads a JSON array of {number, head, updatedAt, labels} on stdin and
prints {"candidates": [...], "held": [...]}: the kept candidates as {number,
head, updatedAt}, the dropped ones with their `reason` added.
"""

from __future__ import annotations

import argparse
import json
import sys
from typing import Any

from babysit_merge import merge_hold_label
from babysit_merge_policy import MERGE_HOLD_LABELS, merge_hold_labels
from babysit_postmerge import DEFAULT_ROLE_LABEL

FIELDS = ("number", "head", "updatedAt")


def hold(
    candidate: dict[str, Any],
    human_gated: str = DEFAULT_ROLE_LABEL,
    holds: tuple[str, ...] = MERGE_HOLD_LABELS,
) -> str | None:
    """The hold the autonomous gate refuses this candidate on, named as
    `entry_hold` names it, or None."""
    return merge_hold_label(
        candidate.get("labels") or [], human_gated=human_gated, holds=holds
    )


def split(
    candidates: list[dict[str, Any]],
    human_gated: str = DEFAULT_ROLE_LABEL,
    holds: tuple[str, ...] = MERGE_HOLD_LABELS,
) -> dict[str, list[dict[str, Any]]]:
    kept: list[dict[str, Any]] = []
    held: list[dict[str, Any]] = []
    for candidate in candidates:
        row = {k: candidate.get(k) for k in FIELDS}
        if reason := hold(candidate, human_gated, holds):
            held.append({**row, "reason": reason})
        else:
            kept.append(row)
    if not kept and held:
        first = held.pop(0)
        kept.append({k: first[k] for k in FIELDS})
    return {"candidates": kept, "held": held}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument(
        "--human-gated",
        default=DEFAULT_ROLE_LABEL,
        help="the tracker's human-gated role label (default %(default)s)",
    )
    parser.add_argument(
        "--hold-label",
        action="append",
        default=[],
        help="a merge-hold label of the tracker binding (repeatable)",
    )
    args = parser.parse_args(argv)
    human_gated = args.human_gated.strip() or DEFAULT_ROLE_LABEL
    holds = merge_hold_labels(args.hold_label)
    print(json.dumps(split(json.load(sys.stdin), human_gated, holds)))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
