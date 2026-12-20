"""Promotion evidence reading and shared post-merge freshness validation."""

from __future__ import annotations

import importlib
import json
import os
import sys
from collections.abc import Callable, Collection, Mapping
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from pathlib import Path
from types import ModuleType
from typing import Any
from urllib.parse import quote

import babysit_run_cache as run_cache
from babysit_merge_policy_demotion import Demotion
from babysit_merge_policy_queue import AutoMerge
from babysit_util import CommandOptions


def _p() -> ModuleType:
    return sys.modules.get("babysit_merge_policy") or importlib.import_module(
        "babysit_merge_policy"
    )


PROMOTION_OPTIONS = (
    "promotion_evidence_binding",
    "promotion_evidence_root",
    "promotion_evidence_source",
    "promotion_evidence_checker",
)


PROMOTION_SETTINGS_ONLY_OPTIONS = (
    "promotion_evidence_credential_roots",
    "promotion_evidence_max_age_hours",
)


PROMOTION_RESOLVER = (
    Path(__file__).resolve().parents[2]
    / "babysit-loop"
    / "scripts"
    / "resolve-promotion-evidence.mjs"
)


PROMOTABLE_CELLS = ("C2-auto-merge", "C3-auto-merge", "C3-ai-review-blocking")


RUNG_CELLS = {
    "C2": ("C2-auto-merge",),
    "C3": PROMOTABLE_CELLS,
}


def _lane_writable(path: Path) -> bool:
    """The lane user can write the path, or replace it through any directory
    above it (written, or owned and so re-permissioned), as given or after
    symlinks resolve. Raises `OSError` when the path does not exist."""
    getuid = getattr(os, "getuid", None)
    for candidate in {path.absolute(), path.resolve(strict=True)}:
        for node in (candidate, *candidate.parents):
            if os.access(node, os.W_OK):
                return True
            if getuid is not None and node.stat().st_uid == getuid():
                return True
    return False


def _check_path_unwritable(
    label: str, path: str, option: str, writable: Callable[[Path], bool]
) -> str | None:
    try:
        if writable(Path(path)):
            return f"{label}-lane-writable:{option}"
    except OSError:
        return f"{label}-unreadable:{option}"
    return None


def _options_refusal(
    options: dict[str, Any], writable: Callable[[Path], bool]
) -> str | None:
    """Why the option values the resolver reports, or the settings files they
    came from, are not trusted: one is unreported, or the lane user can write
    it or replace it through a directory above it. A lane that can rewrite the
    evidence, the checker or the setting naming them decides `promoted`. A
    reported settings-only option checks its settings file alone."""
    for option in _p().PROMOTION_OPTIONS:
        entry = _p().json_object(options.get(option))
        value, source = entry.get("value"), entry.get("file")
        if not isinstance(value, str) or not isinstance(source, str):
            return f"option-unreported:{option}"
        for label, path in (("evidence", value), ("settings", source)):
            refusal = _check_path_unwritable(label, path, option, writable)
            if refusal:
                return refusal
    for option in _p().PROMOTION_SETTINGS_ONLY_OPTIONS:
        if option not in options:
            continue
        source = _p().json_object(options.get(option)).get("file")
        if not isinstance(source, str):
            return f"option-unreported:{option}"
        refusal = _check_path_unwritable("settings", source, option, writable)
        if refusal:
            return refusal
    return None


def _window_start(at: datetime) -> str:
    """`at` in the checker's strict form, whole seconds in UTC, rounded up so
    the restart never lands before the demotion it stands for."""
    at = at.astimezone(UTC)
    if at.microsecond:
        at = at.replace(microsecond=0) + timedelta(seconds=1)
    return _p()._stamp(at)


@dataclass(frozen=True)
class Promotion:
    """Each promotable cell's effective state, or the fail-closed reason."""

    cells: Mapping[str, str] | None
    reason: str | None

    def promoted(self, rung: str | None) -> bool:
        needed = _p().RUNG_CELLS.get(_p().rung_code(rung) or "")
        return bool(
            self.cells
            and needed
            and all(self.cells.get(cell) == "promoted" for cell in needed)
        )


def worktree_roots(checkout: Path) -> list[str] | None:
    """Every worktree of the checkout's repository, or None when git cannot
    list them."""
    try:
        proc = _p().run_command(
            ["git", "-C", str(checkout), "worktree", "list", "--porcelain"],
            CommandOptions(allowed_executables=("git",), check=False),
        )
    except (RuntimeError, ValueError, OSError):
        return None
    if proc.returncode != 0:
        return None
    return [
        line.removeprefix("worktree ")
        for line in proc.stdout.splitlines()
        if line.startswith("worktree ")
    ]


def read_promotion(
    *,
    checkout: Path,
    window_start: datetime | None,
    worktrees: Callable[[Path], list[str] | None] = worktree_roots,
    writable: Callable[[Path], bool] = _lane_writable,
) -> Promotion:
    """Run the babysit-loop promotion resolver, which reads the four option
    values from the operator's managed and user settings itself.

    Every worktree of the checkout is a `--worktree-root`, so a surface in a
    sibling worktree refuses. With a demotion record, `--window-start` is its
    creation: the checker reads the source's events plus one `gate-failure`
    per promotable cell then, so a cell stays unpromoted until the evidence
    holds a `re-earned` event for it counted from that creation or later. A
    value the resolver reports, or the
    settings file it came from, that the lane user can write refuses.
    Anything doubtful is unpromoted."""
    roots = worktrees(checkout)
    if roots is None:
        return _p().Promotion(None, "worktrees-unreadable")
    argv = ["node", str(_p().PROMOTION_RESOLVER), "--checkout", str(checkout)]
    for root in roots:
        argv += ["--worktree-root", root]
    if window_start is not None:
        argv += ["--window-start", _p()._window_start(window_start)]
    try:
        proc = _p().run_command(
            argv, CommandOptions(allowed_executables=("node",), check=False)
        )
        result = _p().json_object(json.loads(proc.stdout))
    except (RuntimeError, ValueError, OSError) as exc:
        return _p().Promotion(None, f"resolver-failed: {exc}")
    if proc.returncode != 0 or result.get("failClosedReason") is not None:
        return _p().Promotion(
            None, str(result.get("failClosedReason") or "resolver-failed")
        )
    refusal = _p()._options_refusal(_p().json_object(result.get("options")), writable)
    if refusal:
        return _p().Promotion(None, refusal)
    cells = {
        cell: str(_p().json_object(state).get("effective"))
        for cell, state in _p().json_object(result.get("cells")).items()
    }
    return _p().Promotion(cells, None)


@dataclass(frozen=True)
class PostMergeGate:
    """The post-merge check's answer, as `assess()` consumes it: a refusal
    (a failure or an unreadable verdict) or None, the verdict's report, and
    the `verified` callable `in_flight` judges each auto-merge with, and the
    floor the check read from when it names one."""

    refusal: str | None
    report: Mapping[str, Any]
    verified: Callable[[AutoMerge], bool] | None
    floor: datetime | None = None

    def floor_from(self, floor: datetime) -> datetime:
        """The floor `in_flight` and a shared answer use with this gate: the
        later of the policy `floor` and the check's own, never lower."""
        return max(floor, self.floor) if self.floor else floor


SHARED_MAX_AGE = timedelta(minutes=30)


SHARED_UNVERIFIED_MAX_AGE = run_cache.MAX_AGE


SHARED_BINDING_REFUSALS = frozenset(
    {
        "identity-differs",
        "self-logins-differ",
        "lane-differs",
        "floor-differs",
        "config-unreadable",
    }
)


SINCE_CLOCK_MARGIN = timedelta(seconds=60)


@dataclass(frozen=True)
class SharedPostMerge:
    """The repo-wide part of `assess` (demotion, floor, post-merge answer),
    computed once per pr-merge run at the default branch head by
    `babysit_postmerge.py` and handed to each candidate, bound to what it was
    computed from (`shared_refusal`)."""

    main_sha: str
    config_sha: str
    identity: str
    self_logins: frozenset[str]
    lane_merges_only: bool
    computed_at: datetime
    demotion: Demotion
    floor: datetime
    gate: PostMergeGate
    policy_floor: datetime | None = None


def newest_config_commit(repo: str, sha: str) -> str:
    """The newest commit at or before `sha` that changed the pipeline file,
    where `enabled_since` starts its walk: two SHAs on the (linear, merge
    queue) default branch that share it share the floor. Read from the same
    source: a local clone (`_local_history`), else the commits API. Raises
    `PolicyReadError`."""
    local = _p()._local_history(sha)
    if local is not None:
        newest = local[1][0][0] if local[1] else ""
    else:
        owner, name = _p()._split_repo(repo)
        status, commits = _p()._get(
            f"repos/{owner}/{name}/commits?sha={sha}"
            f"&path={quote(_p().CONFIG_PATH, safe='')}&per_page=1"
        )
        newest = (
            str(_p().json_object(commits[0]).get("sha"))
            if status == 200 and _p().is_json_array(commits) and commits
            else ""
        )
    if not _p().SHA_RE.fullmatch(newest):
        raise _p().PolicyReadError(
            f"{_p().CONFIG_PATH} history at {sha} could not be read"
        )
    return newest


def _demotion_changed(
    owner: str, name: str, shared: SharedPostMerge, identity: str
) -> bool:
    """Whether anything `read_demotion` reads may differ from the shared
    answer, in one REST call: an issue updated since the answer was computed
    (which precedes its demotion read), less `SINCE_CLOCK_MARGIN`, that is a
    known record, or that a record filer opened and `read_demotion` could
    count as one: its body carries the marker now, or it may have been edited
    since it was opened (`updated_at` differs from `created_at`, or either is
    unreadable), so an earlier revision could. Creating, editing, closing or
    reopening an issue updates it. REST timestamps are whole seconds, so a
    marker stripped within the second its issue was opened escapes until the
    next fresh `read_demotion`; no code here edits a record's body. A full
    page or an unreadable one counts as changed."""
    since = _p()._stamp(shared.computed_at - _p().SINCE_CLOCK_MARGIN)
    status, issues = _p()._get(
        f"repos/{owner}/{name}/issues?state=all&since={since}&per_page=100"
    )
    if status != 200 or not _p().is_json_array(issues) or len(issues) >= 100:
        return True
    filers = {_p()._login_key(_p().DEMOTION_FILER), _p()._login_key(identity)}
    for issue in map(_p().json_object, issues):
        if "pull_request" in issue:
            continue
        if issue.get("number") in shared.demotion.records:
            return True
        if (
            _p()._login_key(_p().json_object(issue.get("user")).get("login"))
            not in filers
        ):
            continue
        if _p().DEMOTION_MARKER in str(issue.get("body") or ""):
            return True
        try:
            if _p()._time(issue.get("updated_at")) != _p()._time(
                issue.get("created_at")
            ):
                return True
        except _p().PolicyReadError:
            return True
    return False


def _shared_age_refusal(shared: SharedPostMerge, age: timedelta) -> str | None:
    """`stale` past `SHARED_MAX_AGE` (or from the future), `excuse-expired`
    once a quarantine that excused a failing suite has expired
    (`excusesExpireAt`, or one that cannot be read), after which the same
    red run demotes, `unverified-stale` past `SHARED_UNVERIFIED_MAX_AGE`
    while it passes with a merge unverified, else None."""
    if not timedelta(0) <= age <= _p().SHARED_MAX_AGE:
        return "stale"
    excuse = shared.gate.report.get("excusesExpireAt")
    try:
        if excuse is not None and shared.computed_at + age >= _p()._time(excuse):
            return "excuse-expired"
    except _p().PolicyReadError:
        return "excuse-expired"
    if (
        age > _p().SHARED_UNVERIFIED_MAX_AGE
        and shared.gate.refusal is None
        and any(
            _p().json_object(m).get("verified") is not True
            for m in _p().json_array(shared.gate.report.get("autoMerges"))
        )
    ):
        return "unverified-stale"
    return None


@dataclass(frozen=True)
class _SharedRefusalOptions:
    branch: str
    base_sha: str
    identity: str
    self_logins: Collection[str]
    lane: bool
    authority: str | None = None
    now: datetime | None = None


def _shared_merge_refusal(
    owner: str,
    name: str,
    shared: SharedPostMerge,
    opts: _SharedRefusalOptions,
) -> str | None:
    try:
        head: str | None = _p().base_tip(owner, name, opts.branch)
    except _p().PolicyReadError:
        head = None
    if head == shared.main_sha:
        return None
    counted = {
        _p().json_object(m).get("number")
        for m in _p().json_array(shared.gate.report.get("autoMerges"))
    }
    try:
        merges = _p()._merged_since(owner, name, opts.branch, shared.floor)
        if merges is None:
            return "merged-history-truncated"
        for pr in merges:
            merge = _p().derive_auto_merge(
                pr,
                lambda actor: False,
                opts.identity,
                lane_merges_only=shared.lane_merges_only,
            )
            if isinstance(merge, _p().AutoMerge) and merge.number not in counted:
                return f"new-merge:#{merge.number}"
    except _p().PolicyReadError:
        return "merged-unreadable"
    return None


def shared_refusal(repo: str, shared: SharedPostMerge, **kwargs: Any) -> str | None:
    """Why `shared` may not stand in for this pull request's own reads, or
    None: it must name the same identity, self logins and lane, give this
    base the floor its own read would (`merged_since_floor` with the shared
    demotion), be no older than `SHARED_MAX_AGE` (`SHARED_UNVERIFIED_MAX_AGE`
    while it passes with a merge unverified, a refusal its callers may
    overrule on run evidence: `_moved`) nor past a quarantine excuse's
    end (`_shared_age_refusal`), have no demotion record filed
    or changed since (`_demotion_changed`), and judge every merge the
    post-merge check would judge now. The demotion comes last, so
    `demotion-changed` means nothing else refused (`lane_room` keeps such an
    answer only when a fresh demotion read equals the shared one in every
    field: the records, the newest record's creation and the newest clear
    move the floor and the evidence window too). The binding comes before the
    age, so a candidate bound elsewhere reports `SHARED_BINDING_REFUSALS` and
    does not replace the run's answer. The floor is compared under the
    shared answer's demotion, which may be out of date; that changes only the
    reason and the write-back, since any refusal reads afresh.

    The check judges `branch` from the floor, never the base, so the answer
    holds for any base with that floor. A newer default-branch head changes
    the answer only through a merge the check counts (`derive_auto_merge`);
    one that is not in the answer makes this pull request read its own.
    Later runs on already-counted merges are not re-read: an unverified one
    still refuses through `in_flight`, and a verified one counts no run
    created after it verified."""
    opts = _SharedRefusalOptions(**kwargs)
    age = (opts.now or datetime.now(UTC)) - shared.computed_at
    owner, name = _p()._split_repo(repo)
    binding = (
        (
            _p()._login_key(shared.identity) != _p()._login_key(opts.identity),
            "identity-differs",
        ),
        (
            {_p()._login_key(s) for s in shared.self_logins}
            != {_p()._login_key(s) for s in opts.self_logins},
            "self-logins-differ",
        ),
        (shared.lane_merges_only != opts.lane, "lane-differs"),
    )
    refusal = next((text for refused, text in binding if refused), None)
    if refusal:
        return refusal
    try:
        if _p().newest_config_commit(repo, opts.base_sha) != shared.config_sha and (
            shared.policy_floor or shared.floor
        ) != _p().merged_since_floor(
            repo, opts.base_sha, shared.demotion, opts.authority
        ):
            return "floor-differs"
    except _p().PolicyReadError:
        return "config-unreadable"
    refusal = _p()._shared_age_refusal(shared, age) or _shared_merge_refusal(
        owner, name, shared, opts
    )
    if refusal:
        return refusal
    if (
        not shared.demotion.active or shared.demotion.cleared_at is not None
    ) and _p()._demotion_changed(owner, name, shared, opts.identity):
        return "demotion-changed"
    return None


def not_open_refusal(state: object) -> str:
    """The gate's blocker for a pull request whose GraphQL state is not OPEN."""
    return f"state={state} (not OPEN)"


__all__ = (
    "PROMOTION_OPTIONS",
    "PROMOTION_SETTINGS_ONLY_OPTIONS",
    "PROMOTION_RESOLVER",
    "PROMOTABLE_CELLS",
    "RUNG_CELLS",
    "_lane_writable",
    "_options_refusal",
    "_window_start",
    "Promotion",
    "worktree_roots",
    "read_promotion",
    "PostMergeGate",
    "SHARED_MAX_AGE",
    "SHARED_UNVERIFIED_MAX_AGE",
    "SHARED_BINDING_REFUSALS",
    "SINCE_CLOCK_MARGIN",
    "SharedPostMerge",
    "newest_config_commit",
    "_demotion_changed",
    "_shared_age_refusal",
    "shared_refusal",
    "not_open_refusal",
)
