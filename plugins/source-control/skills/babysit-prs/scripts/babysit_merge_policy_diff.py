"""Unified diff parsing, net-change equivalence, and base-merge carry checks.

All policy verdicts here delegate to the bundled `merge-holds.mjs` CLI (`eval`
subcommand, synced from `.github/scripts/pr-merge/merge-holds.mjs` via
`scripts/shared-copies.txt`), keeping `.github/scripts/pr-merge/merge-holds.mjs`
as the single hand-written implementation.
"""

from __future__ import annotations

from collections.abc import Collection
from dataclasses import dataclass
from typing import Any

import babysit_merge_holds_cli as _cli
from babysit_util import is_json_array

# https://docs.github.com/en/rest/commits/commits#compare-two-commits
COMPARE_FILES = 300


def same_net_change(decided: Any, current: Any, diffs: Any = None) -> bool:
    """Whether two compare answers (base...head) show the same net change
    (merge-holds.mjs `sameNetChange`)."""
    return bool(
        _cli.merge_holds_eval(
            "same-net-change",
            {
                "decided": decided,
                "current": current,
                "diffs": diffs if is_json_array(diffs) else None,
            },
        )
    )


def diff_covers(compare: Any, files: Any) -> bool:
    """Whether diff files `files` cover every file in `compare`
    (merge-holds.mjs `diffCovers`)."""
    return bool(
        _cli.merge_holds_eval("diff-covers", {"compare": compare, "files": files})
    )


def needs_diff(compare: Any) -> bool:
    """Whether a compare answer's file list stops short of what
    `same_net_change` needs (merge-holds.mjs `needsDiff`)."""
    return bool(_cli.merge_holds_eval("needs-diff", {"compare": compare}))


def diff_files(text: Any) -> list[dict[str, Any]] | None:
    """The files of a unified diff (merge-holds.mjs `diffFiles`)."""
    result: Any = _cli.merge_holds_eval("diff-files", {"text": text})
    return list(result) if is_json_array(result) else None


def merged_parents(then: Any, now: Any) -> list[str]:
    """The non-first parents of each commit `now` lists beyond `then`
    (merge-holds.mjs `mergedParents`)."""
    return list(_cli.merge_holds_eval("merged-parents", {"then": then, "now": now}))


def base_merges_only(
    then: Any, now: Any, start: str, in_base: Collection[str] = frozenset()
) -> bool:
    """Whether every commit `now` lists beyond `then` is a merge of the base
    (merge-holds.mjs `baseMergesOnly`)."""
    return bool(
        _cli.merge_holds_eval(
            "base-merges-only",
            {
                "then": then,
                "now": now,
                "start": start,
                "inBase": list(in_base),
            },
        )
    )


@dataclass(frozen=True)
class _BaseMergeCarryRequest:
    then: Any
    now: Any
    start: str
    in_base: Collection[str] = frozenset()
    diffs: Any = None
    changed: Any = None


def base_merge_carry(*args: Any, **kwargs: Any) -> bool:
    """The one base-merge carry (merge-holds.mjs `baseMergeCarry`)."""
    req = _BaseMergeCarryRequest(*args, **kwargs)
    return bool(
        _cli.merge_holds_eval(
            "base-merge-carry",
            {
                "then": req.then,
                "now": req.now,
                "start": req.start,
                "inBase": list(req.in_base),
                "diffs": req.diffs if is_json_array(req.diffs) else None,
                "changed": req.changed,
            },
        )
    )


def exact_base_carry(
    merges: Any, based: Any, trees: Any = None, diffs: Any = None
) -> bool:
    """Whether the merges brought exactly the base's changes
    (merge-holds.mjs `exactBaseCarry`)."""
    return bool(
        _cli.merge_holds_eval(
            "exact-base-carry",
            {
                "merges": merges,
                "based": based,
                "trees": trees,
                "diffs": diffs if is_json_array(diffs) else None,
            },
        )
    )


__all__ = (
    "COMPARE_FILES",
    "base_merge_carry",
    "base_merges_only",
    "diff_covers",
    "diff_files",
    "exact_base_carry",
    "merged_parents",
    "needs_diff",
    "same_net_change",
)
