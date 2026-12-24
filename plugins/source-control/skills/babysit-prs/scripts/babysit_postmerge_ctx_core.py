from __future__ import annotations

import importlib
import re
import sys
from collections.abc import Callable
from dataclasses import dataclass, field
from datetime import UTC, datetime
from pathlib import Path
from types import ModuleType
from typing import Any
from urllib.parse import quote

from babysit_postmerge_constants import (
    _FULL_SHA,
    ATTEMPTS_ENV,
    COMPARE_SECTION,
    SETTLE_COMPARE_BUDGET,
)
from babysit_postmerge_models import PostMergeReadError, Quarantine, Run
from babysit_util import CommandOptions, json_object


def _pm() -> ModuleType:
    return sys.modules.get("babysit_postmerge") or importlib.import_module(
        "babysit_postmerge"
    )


@dataclass
class _ContextCore:
    owner: str
    name: str
    identity: str
    contains_cache: dict[tuple[str, str], bool] = field(default_factory=dict)
    outcome_cache: dict[tuple[int, str], tuple[str, str]] = field(default_factory=dict)
    red_on_rerun: set[int] = field(default_factory=set)
    flaked_on_rerun: set[int] = field(default_factory=set)
    branch: str = ""
    branch_tip: str | None = None
    checks_cache: dict[tuple[int, int], frozenset[str]] = field(default_factory=dict)
    unknown_checks: dict[tuple[int, int], frozenset[str]] = field(default_factory=dict)
    passed_jobs: dict[tuple[int, int], frozenset[str]] = field(default_factory=dict)
    local_clones: list[Path] | None = None
    chain: dict[str, int] | None = None
    bridge_cache: dict[str, str | None] = field(default_factory=dict)
    baseline_cache: dict[tuple[str, datetime], frozenset[str] | None] = field(
        default_factory=dict
    )
    now: datetime = field(default_factory=lambda: _pm().datetime.now(UTC))
    quarantine_days: int | None = None
    quarantine_days_cache: dict[int, int] = field(default_factory=dict)
    green_cache: dict[int, Run | None] = field(default_factory=dict)
    full_runs_cache: dict[str, list[Run]] = field(default_factory=dict)
    held_full_runs: dict[int, tuple[str, Run]] = field(default_factory=dict)
    judged_runs: dict[int, str] | None = None
    settle_compares_left: int = SETTLE_COMPARE_BUDGET
    compare_reads: int = 0
    check_jobs: dict[tuple[int, int], dict[str, dict[str, Any]]] = field(
        default_factory=dict
    )
    suite_cache: dict[Any, frozenset[str] | None] = field(default_factory=dict)
    affected_cache: dict[int, frozenset[str] | None] = field(default_factory=dict)
    demoting_cache: dict[tuple[int, int, frozenset[str]], frozenset[str]] = field(
        default_factory=dict
    )
    quarantine_issues: dict[str, dict[str, Any]] | None = None
    open_records: list[dict[str, Any]] | None = None
    quarantines: dict[tuple[str, str], Quarantine] = field(default_factory=dict)
    excuses_expire_at: datetime | None = None
    dispatch_at_cache: dict[str, dict[int, Run]] = field(default_factory=dict)
    replaced_cache: dict[int, bool] = field(default_factory=dict)
    canary_removed_cache: bool | None = None
    attempts_path: str | None = field(
        default_factory=lambda: _pm().os.environ.get(ATTEMPTS_ENV) or None
    )
    attempts_carried: dict[str, dict[str, Any]] | None = None
    attempts_used: dict[str, dict[str, Any]] = field(default_factory=dict)
    attempt_jobs_carried: dict[str, dict[str, Any]] | None = None
    attempt_jobs_new: dict[str, dict[str, Any]] = field(default_factory=dict)

    def _load_carried(
        self, label: str, load: Callable[[str, str], dict[str, dict[str, Any]]]
    ) -> dict[str, dict[str, Any]]:
        path = self.attempts_path
        if path and Path(path).exists():
            try:
                return load(path, f"{self.owner}/{self.name}")
            except Exception as exc:
                text = re.sub(r"[\r\n%]", " ", f"{type(exc).__name__}: {exc}")
                print(f"{label} not used: {text[:300]}", file=sys.stderr)
        return {}

    def on_branch(self, run: Run) -> bool:
        return bool(_FULL_SHA.fullmatch(run.head_sha or "")) and self.contains(
            run.head_sha, self._branch_tip()
        )

    def _newest_on_branch(self, runs: list[Run]) -> Run | None:
        return next(
            (
                r
                for r in sorted(runs, key=lambda r: r.created_at, reverse=True)
                if self.on_branch(r)
            ),
            None,
        )

    def _branch_tip(self) -> str:
        pm = _pm()
        if self.branch_tip is None and self.branch == "main":
            self.branch_tip = pm.policy.passed_main_tip(self.owner, self.name)
        if self.branch_tip is None:
            ref = json_object(
                pm._read(
                    [
                        "api",
                        f"repos/{self.owner}/{self.name}/git/ref/heads/"
                        f"{quote(self.branch, safe='/')}",
                    ],
                    f"branch {self.branch}",
                )
            )
            sha = json_object(ref.get("object")).get("sha")
            if not isinstance(sha, str) or _FULL_SHA.fullmatch(sha) is None:
                raise PostMergeReadError(f"branch {self.branch}: no tip commit")
            self.branch_tip = sha
        return self.branch_tip

    def contains(self, ancestor: str, sha: str) -> bool:
        key = (ancestor, sha)
        if key not in self.contains_cache:
            if ancestor == sha:
                self.contains_cache[key] = True
            elif (local := self._local_contains(ancestor, sha)) is not None:
                self.contains_cache[key] = local
            elif (
                sha == self.branch_tip
                and (bridge := self._tip_bridge(sha)) is not None
                and self._local_contains(ancestor, bridge) is True
            ):
                self.contains_cache[key] = True
            else:
                self.contains_cache[key] = self._compare(ancestor, sha)
        return self.contains_cache[key]

    def _compare(self, ancestor: str, sha: str) -> bool:
        pm = _pm()
        self.compare_reads += 1
        key = None
        if _FULL_SHA.fullmatch(ancestor) and _FULL_SHA.fullmatch(sha):
            key = f"{self.owner}/{self.name}|{ancestor}...{sha}"
            shared = pm.run_cache.get(COMPARE_SECTION, key, None)
            if isinstance(shared, bool):
                return shared
        compare = pm._read(
            ["api", f"repos/{self.owner}/{self.name}/compare/{ancestor}...{sha}"],
            f"compare {ancestor[:12]}...{sha[:12]}",
        )
        answer = json_object(compare).get("status") in ("ahead", "identical")
        if key is not None:
            pm.run_cache.put(COMPARE_SECTION, key, answer)
        return answer

    def _tip_bridge(self, tip: str) -> str | None:
        if tip not in self.bridge_cache:
            bridge = None
            local = (self._local_branch() or (None, None))[1]
            if local is not None and local != tip:
                try:
                    bridge = local if self._compare(local, tip) else None
                except PostMergeReadError:
                    bridge = None
            self.bridge_cache[tip] = bridge
        return self.bridge_cache[tip]

    def _clones(self) -> list[Path]:
        if self.local_clones is None:
            self.local_clones = _pm()._full_history_clones()
        return self.local_clones

    def _local_branch(self) -> tuple[Path, str] | None:
        clones = self._clones()
        if not self.branch:
            return None
        policy = _pm().policy
        refs = (f"refs/remotes/origin/{self.branch}", f"refs/heads/{self.branch}")
        return next(
            (
                (root, out.strip())
                for root in clones
                for ref in refs
                if (
                    out := policy._git(
                        root, "rev-parse", "--verify", "--quiet", f"{ref}^{{commit}}"
                    )
                )
                and _FULL_SHA.fullmatch(out.strip())
            ),
            None,
        )

    def _chain_contains(self, ancestor: str, sha: str) -> bool | None:
        if self.chain is None:
            self.chain = {}
            if (local := self._local_branch()) is not None:
                root, tip = local
                listed = _pm().policy._git(root, "rev-list", "--first-parent", tip)
                commits = (listed or "").split()
                if commits[:1] == [tip] and all(map(_FULL_SHA.fullmatch, commits)):
                    self.chain = {commit: i for i, commit in enumerate(commits)}
        at, of = self.chain.get(ancestor), self.chain.get(sha)
        return None if at is None or of is None else at >= of

    def _local_contains(self, ancestor: str, sha: str) -> bool | None:
        if not (_FULL_SHA.fullmatch(ancestor) and _FULL_SHA.fullmatch(sha)):
            return None
        if (chained := self._chain_contains(ancestor, sha)) is not None:
            return chained
        pm = _pm()
        for root in self._clones():
            try:
                proc = pm.run_command(
                    [
                        "git",
                        "--no-replace-objects",
                        "-C",
                        str(root),
                        "merge-base",
                        "--is-ancestor",
                        ancestor,
                        sha,
                    ],
                    CommandOptions(
                        allowed_executables=("git",),
                        check=False,
                        env_overrides=pm.policy.HISTORY_GIT_ENV,
                    ),
                )
            except (RuntimeError, ValueError, OSError):
                return None
            if proc.returncode in (0, 1):
                return proc.returncode == 0
        return None


__all__ = ["_ContextCore"]
