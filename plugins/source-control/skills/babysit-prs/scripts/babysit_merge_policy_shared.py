from __future__ import annotations

import json
import os
from collections.abc import Callable, Collection, Mapping
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from pathlib import Path
from typing import Any
from urllib.parse import quote

import babysit_merge_policy_carry as _carry
import babysit_merge_policy_config as _config
import babysit_merge_policy_gh as _gh
import babysit_merge_policy_history as _history
import babysit_merge_policy_queue as _queue
import babysit_merge_policy_types as _types
import babysit_run_cache as run_cache
from babysit_merge_policy_demotion import Demotion
from babysit_merge_policy_queue import AutoMerge
from babysit_util import CommandOptions, dig, is_json_array, json_array, json_object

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
    for option in PROMOTION_OPTIONS:
        entry = json_object(options.get(option))
        value, source = entry.get("value"), entry.get("file")
        if not isinstance(value, str) or not isinstance(source, str):
            return f"option-unreported:{option}"
        for label, path in (("evidence", value), ("settings", source)):
            refusal = _check_path_unwritable(label, path, option, writable)
            if refusal:
                return refusal
    for option in PROMOTION_SETTINGS_ONLY_OPTIONS:
        if option not in options:
            continue
        source = json_object(options.get(option)).get("file")
        if not isinstance(source, str):
            return f"option-unreported:{option}"
        refusal = _check_path_unwritable("settings", source, option, writable)
        if refusal:
            return refusal
    return None


def _window_start(at: datetime) -> str:
    at = at.astimezone(UTC)
    if at.microsecond:
        at = at.replace(microsecond=0) + timedelta(seconds=1)
    return _gh.stamp(at)


@dataclass(frozen=True)
class Promotion:
    cells: Mapping[str, str] | None
    reason: str | None

    def promoted(self, rung: str | None) -> bool:
        needed = RUNG_CELLS.get(_config.rung_code(rung) or "")
        return bool(
            self.cells
            and needed
            and all(self.cells.get(cell) == "promoted" for cell in needed)
        )


def worktree_roots(checkout: Path) -> list[str] | None:
    try:
        proc = _gh.run_command(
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
    roots = worktrees(checkout)
    if roots is None:
        return Promotion(None, "worktrees-unreadable")
    argv = ["node", str(PROMOTION_RESOLVER), "--checkout", str(checkout)]
    for root in roots:
        argv += ["--worktree-root", root]
    if window_start is not None:
        argv += ["--window-start", _window_start(window_start)]
    try:
        proc = _gh.run_command(
            argv, CommandOptions(allowed_executables=("node",), check=False)
        )
        result = json_object(json.loads(proc.stdout))
    except (RuntimeError, ValueError, OSError) as exc:
        return Promotion(None, f"resolver-failed: {exc}")
    if proc.returncode != 0 or result.get("failClosedReason") is not None:
        return Promotion(None, str(result.get("failClosedReason") or "resolver-failed"))
    refusal = _options_refusal(json_object(result.get("options")), writable)
    if refusal:
        return Promotion(None, refusal)
    cells = {
        cell: str(json_object(state).get("effective"))
        for cell, state in json_object(result.get("cells")).items()
    }
    return Promotion(cells, None)


@dataclass(frozen=True)
class PostMergeGate:
    refusal: str | None
    report: Mapping[str, Any]
    verified: Callable[[AutoMerge], bool] | None
    floor: datetime | None = None

    def floor_from(self, floor: datetime) -> datetime:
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
    local = _history._local_history(sha)
    if local is None:
        owner, name = _gh.split_repo(repo)
        found: list[tuple[str, str]] = []
        for cfg_path in _types.CONFIG_PATHS:
            status, commits = _gh.get(
                f"repos/{owner}/{name}/commits?sha={sha}"
                f"&path={quote(cfg_path, safe='')}&per_page=1"
            )
            if status != 200 or not is_json_array(commits):
                raise _types.PolicyReadError(
                    f"{cfg_path} history at {sha} could not be read"
                )
            if commits:
                commit = json_object(commits[0])
                c_sha = str(commit.get("sha"))
                c_date = str(dig(commit, "commit", "committer", "date") or "")
                if _types.SHA_RE.fullmatch(c_sha):
                    found.append((c_sha, c_date))
        if found:
            found.sort(
                key=lambda item: (
                    _gh.parse_time(item[1].replace("Z", "+00:00"))
                    if item[1]
                    else _gh.parse_time("1970-01-01T00:00:00+00:00")
                ),
                reverse=True,
            )
            newest = found[0][0]
        else:
            newest = ""
    else:
        newest = local[1][0][0] if local[1] else ""
    if not _types.SHA_RE.fullmatch(newest):
        raise _types.PolicyReadError(
            f"{_types.CONFIG_PATH} history at {sha} could not be read"
        )
    return newest


def _demotion_changed(
    owner: str, name: str, shared: SharedPostMerge, identity: str
) -> bool:
    since = _gh.stamp(shared.computed_at - SINCE_CLOCK_MARGIN)
    status, issues = _gh.get(
        f"repos/{owner}/{name}/issues?state=all&since={since}&per_page=100"
    )
    if status != 200 or not is_json_array(issues) or len(issues) >= 100:
        return True
    filers = {_gh.login_key(_types.DEMOTION_FILER), _gh.login_key(identity)}
    for issue in map(json_object, issues):
        if "pull_request" in issue:
            continue
        if issue.get("number") in shared.demotion.records:
            return True
        if _gh.login_key(json_object(issue.get("user")).get("login")) not in filers:
            continue
        if _types.DEMOTION_MARKER in str(issue.get("body") or ""):
            return True
        try:
            if _gh.parse_time(issue.get("updated_at")) != _gh.parse_time(
                issue.get("created_at")
            ):
                return True
        except _types.PolicyReadError:
            return True
    return False


def _shared_age_refusal(shared: SharedPostMerge, age: timedelta) -> str | None:
    if not timedelta(0) <= age <= SHARED_MAX_AGE:
        return "stale"
    excuse = shared.gate.report.get("excusesExpireAt")
    try:
        if excuse is not None and shared.computed_at + age >= _gh.parse_time(excuse):
            return "excuse-expired"
    except _types.PolicyReadError:
        return "excuse-expired"
    if (
        age > SHARED_UNVERIFIED_MAX_AGE
        and shared.gate.refusal is None
        and any(
            json_object(m).get("verified") is not True
            for m in json_array(shared.gate.report.get("autoMerges"))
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
        head: str | None = _carry.base_tip(owner, name, opts.branch)
    except _types.PolicyReadError:
        head = None
    if head == shared.main_sha:
        return None
    counted = {
        json_object(m).get("number")
        for m in json_array(shared.gate.report.get("autoMerges"))
    }
    try:
        merges = _queue._merged_since(owner, name, opts.branch, shared.floor)
        if merges is None:
            return "merged-history-truncated"
        for pr in merges:
            merge = _queue.derive_auto_merge(
                pr,
                lambda _actor: False,
                opts.identity,
                lane_merges_only=shared.lane_merges_only,
            )
            if isinstance(merge, _queue.AutoMerge) and merge.number not in counted:
                return f"new-merge:#{merge.number}"
    except _types.PolicyReadError:
        return "merged-unreadable"
    return None


def shared_refusal(repo: str, shared: SharedPostMerge, **kwargs: Any) -> str | None:
    opts = _SharedRefusalOptions(**kwargs)
    age = (opts.now or datetime.now(UTC)) - shared.computed_at
    owner, name = _gh.split_repo(repo)
    binding = (
        (
            _gh.login_key(shared.identity) != _gh.login_key(opts.identity),
            "identity-differs",
        ),
        (
            {_gh.login_key(s) for s in shared.self_logins}
            != {_gh.login_key(s) for s in opts.self_logins},
            "self-logins-differ",
        ),
        (shared.lane_merges_only != opts.lane, "lane-differs"),
    )
    refusal = next((text for refused, text in binding if refused), None)
    if refusal:
        return refusal
    try:
        if newest_config_commit(repo, opts.base_sha) != shared.config_sha and (
            shared.policy_floor or shared.floor
        ) != _history.merged_since_floor(
            repo, opts.base_sha, shared.demotion, opts.authority
        ):
            return "floor-differs"
    except _types.PolicyReadError:
        return "config-unreadable"
    refusal = _shared_age_refusal(shared, age) or _shared_merge_refusal(
        owner, name, shared, opts
    )
    if refusal:
        return refusal
    if (
        not shared.demotion.active or shared.demotion.cleared_at is not None
    ) and _demotion_changed(owner, name, shared, opts.identity):
        return "demotion-changed"
    return None


def not_open_refusal(state: object) -> str:
    return f"state={state} (not OPEN)"


__all__ = (
    "PROMOTABLE_CELLS",
    "PROMOTION_OPTIONS",
    "PROMOTION_RESOLVER",
    "PROMOTION_SETTINGS_ONLY_OPTIONS",
    "RUNG_CELLS",
    "SHARED_BINDING_REFUSALS",
    "SHARED_MAX_AGE",
    "SHARED_UNVERIFIED_MAX_AGE",
    "SINCE_CLOCK_MARGIN",
    "PostMergeGate",
    "Promotion",
    "SharedPostMerge",
    "_demotion_changed",
    "_lane_writable",
    "_options_refusal",
    "_shared_age_refusal",
    "_window_start",
    "newest_config_commit",
    "not_open_refusal",
    "read_promotion",
    "shared_refusal",
    "worktree_roots",
)
