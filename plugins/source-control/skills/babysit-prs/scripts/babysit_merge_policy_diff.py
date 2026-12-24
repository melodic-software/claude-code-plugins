from __future__ import annotations

from collections.abc import Collection
from dataclasses import dataclass
from typing import Any

import babysit_merge_holds_cli as _cli
from babysit_util import is_json_array


def same_net_change(decided: Any, current: Any, diffs: Any = None) -> bool:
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
    return bool(
        _cli.merge_holds_eval("diff-covers", {"compare": compare, "files": files})
    )


def needs_diff(compare: Any) -> bool:
    return bool(_cli.merge_holds_eval("needs-diff", {"compare": compare}))


def diff_files(text: Any) -> list[dict[str, Any]] | None:
    result: Any = _cli.merge_holds_eval("diff-files", {"text": text})
    return list(result) if is_json_array(result) else None


def merged_parents(then: Any, now: Any) -> list[str]:
    return list(_cli.merge_holds_eval("merged-parents", {"then": then, "now": now}))


def base_merges_only(
    then: Any, now: Any, start: str, in_base: Collection[str] = frozenset()
) -> bool:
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


__all__ = (
    "base_merge_carry",
    "base_merges_only",
    "diff_covers",
    "diff_files",
    "merged_parents",
    "needs_diff",
    "same_net_change",
)
