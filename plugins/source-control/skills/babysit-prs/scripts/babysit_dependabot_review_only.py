"""Which Dependabot updates the standards policy sends to review."""

from __future__ import annotations

from collections.abc import Collection, Sequence
from typing import Any

import babysit_dependabot as dependabot
from babysit_util import dig

BRANCH_ECOSYSTEMS = {
    "npm_and_yarn": "npm",
    "github_actions": "github-actions",
    "dotnet_sdk": "dotnet-sdk",
    "go_modules": "gomod",
}
_REVIEW_ONLY_KEYS = ("repository", "ecosystem", "directory", "dependency", "control")


def review_only(
    policy: Any,
    repository: str,
    head_ref: str,
    updates: Sequence[dependabot.Update],
    paths: Collection[str] | None,
) -> tuple[str, ...]:
    entries = dig(policy, "autoMerge", "reviewOnly")
    if not isinstance(entries, list) or not all(
        isinstance(e, dict)
        and all(isinstance(e.get(k), str) for k in _REVIEW_ONLY_KEYS)
        for e in entries
    ):
        return (dependabot.POLICY_UNREADABLE,)
    segment = dependabot.branch_ecosystem(head_ref)
    ecosystem = BRANCH_ECOSYSTEMS.get(segment, segment)
    names = {u.name for u in updates}
    reasons: list[str] = []
    for entry in entries:
        reason = f"review-only:{entry['dependency']}"
        if (
            entry["repository"].casefold() == repository.casefold()
            and entry["ecosystem"] == ecosystem
            and entry["dependency"] in {"*", *names}
            and (paths is None or any(_entry_covers(entry, p) for p in paths))
            and reason not in reasons
        ):
            reasons.append(reason)
    return tuple(reasons)


def _entry_covers(entry: dict[str, str], path: str) -> bool:
    ecosystem, directory = entry["ecosystem"], entry["directory"]
    return dependabot.in_directory(path, directory) or (
        ecosystem == "github-actions"
        and dependabot.is_actions_file(path, [(ecosystem, directory)])
    )
