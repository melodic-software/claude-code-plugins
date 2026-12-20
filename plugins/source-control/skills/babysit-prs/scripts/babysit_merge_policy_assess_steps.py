"""Assessment state model and precheck/post-merge phase helpers."""

from __future__ import annotations

import contextlib
from collections.abc import Callable, Collection, Sequence
from dataclasses import dataclass, field, replace
from datetime import UTC, datetime
from typing import Any

import babysit_merge_policy_carry as _carry
import babysit_merge_policy_config as _config
import babysit_merge_policy_config_read as _config_read
import babysit_merge_policy_controls as _controls
import babysit_merge_policy_demotion as _demotion
import babysit_merge_policy_dependabot_files as _dependabot_files
import babysit_merge_policy_gh as _gh
import babysit_merge_policy_history as _history
import babysit_merge_policy_models as _models
import babysit_merge_policy_room as _room
import babysit_merge_policy_shared as _shared
import babysit_merge_policy_types as _types
import babysit_run_cache as run_cache
from babysit_merge_policy_models import LOCAL_BABYSIT
from babysit_merge_policy_shared import PostMergeGate, Promotion, SharedPostMerge
from babysit_merge_policy_types import UnattendedPolicy
from babysit_util import json_object


def _default_hold_labels() -> tuple[str, ...]:
    import babysit_merge_policy as _policy

    return _policy.MERGE_HOLD_LABELS


@dataclass(frozen=True)
class _AssessOptions:
    acting_login: str | None = None
    self_logins: Collection[str] = frozenset()
    post_merge: Callable[[datetime, str], PostMergeGate] | None = None
    promotion: Callable[[datetime | None], Promotion] | None = None
    authority: str = LOCAL_BABYSIT
    lane_kill_switch: str | None = None
    lane_rung_cap: str | None = None
    shared: SharedPostMerge | None = None
    share: Callable[[SharedPostMerge], object] | None = None
    human_gated: str | None = None
    hold_roles: Collection[str] | None = None
    hold_states: Collection[str] = ()
    seam_hold_labels: Collection[str] | None = None
    stop_when_closed: bool = False
    runs_unchanged: Callable[[SharedPostMerge, str], bool] | None = None
    hold_labels: Sequence[str] | None = field(default_factory=_default_hold_labels)


@dataclass
class _AssessState:
    repo: str
    number: int
    opts: _AssessOptions
    pr: dict[str, Any]
    base_ref: str
    base_sha: str
    history_sha: str
    config: Any
    identity: str | None
    lane: bool
    dependabot_pr: bool
    details: dict[str, Any]
    inputs: dict[str, Any]
    stopped: UnattendedPolicy
    default: str = ""
    login: str = ""
    readers: dict[str, Any] = field(default_factory=dict)
    demotion: Any = None
    floor: datetime | None = None
    gate: Any = None
    head: str | None = None


def _resolve_acting_login(acting_login: str | None, held: str) -> str | None:
    if acting_login is not None:
        return acting_login
    cached = run_cache.get("acting-login", held, None)
    if isinstance(cached, str):
        return cached
    try:
        login = _controls.read_acting_login()
        run_cache.put("acting-login", held, login)
        return login
    except _types.PolicyReadError:
        return None


def _init_assess_state(repo: str, number: int, opts: _AssessOptions) -> _AssessState:
    pr = _gh.pull_request(repo, number)
    base_ref = str(json_object(pr.get("base")).get("ref"))
    base_sha = str(json_object(pr.get("base")).get("sha"))
    config = _config_read.read_config_at(repo, base_sha)
    fallback = None
    if config.error == "config-parse-error":
        config = _config._default_branch_config(repo)
        fallback = (
            f"{_types.CONFIG_PATH} at {base_sha}: config-parse-error; "
            f"read at the default branch head {config.base_sha}"
        )
    if config.error:
        raise _types.PolicyReadError(
            f"{_types.CONFIG_PATH} at {base_sha}: {config.error}"
        )
    identity = config.agent_identity
    lane = opts.authority == _models.PR_MERGE
    dependabot_pr = lane and _dependabot_files.is_dependabot_pull_request(pr)
    report_only = (
        config.dependabot_mode != "enforce" if dependabot_pr else config.report_only
    )
    details: dict[str, Any] = {"baseSha": base_sha, "reportOnly": report_only}
    if fallback:
        details["baseConfigFallback"] = fallback
    inputs: dict[str, Any] = {
        "pr": pr,
        "config": config,
        "branch": base_ref,
        "authority": opts.authority,
    }
    stopped = _types.UnattendedPolicy(
        _types.AUTHORITY_UNCONFIGURED, identity, details, enabled=False, inputs=inputs
    )
    return _AssessState(
        repo=repo,
        number=number,
        opts=opts,
        pr=pr,
        base_ref=base_ref,
        base_sha=base_sha,
        history_sha=config.base_sha,
        config=config,
        identity=identity,
        lane=lane,
        dependabot_pr=dependabot_pr,
        details=details,
        inputs=inputs,
        stopped=stopped,
    )


def _check_identity_and_switch(state: _AssessState) -> UnattendedPolicy | None:
    opts = state.opts
    if _models.enabled_authority(state.config) != opts.authority:
        return state.stopped
    held = run_cache.credentials()
    acting_login = _resolve_acting_login(opts.acting_login, held)
    resolved = _controls.resolve_identity(
        state.identity, acting_login, opts.self_logins
    )
    state.details["identity"] = resolved.login
    if resolved.reason or resolved.login is None:
        return replace(state.stopped, reason=resolved.reason)
    passed = f"{held}|{resolved.login.casefold()}"
    credentials = (
        None
        if run_cache.get("identity-only", passed, None) is True
        else _controls.credential_refusal(resolved.login)
    )
    if credentials is None:
        run_cache.put("identity-only", passed, True)
    state.details["credentials"] = credentials or "identity-only"
    if credentials:
        return replace(state.stopped, reason=f"credentials:{credentials}")
    state.login = resolved.login
    state.inputs["identity"] = resolved.login
    state.inputs["lane_kill_switch"] = opts.lane_kill_switch
    kill = _controls.kill_switch(
        state.repo, authority=opts.authority, lane_value=opts.lane_kill_switch
    )
    state.details["killSwitch"] = {"proceed": kill.proceed, "reason": kill.reason}
    if not kill.proceed:
        return replace(state.stopped, reason=f"kill-switch:{kill.reason}")
    return None


def _check_default_branch_config(state: _AssessState) -> UnattendedPolicy | None:
    opts = state.opts
    try:
        default = _gh._default_branch(state.repo, shared=True)
    except _types.PolicyReadError:
        return replace(state.stopped, reason=_types.DEFAULT_BRANCH_UNREADABLE)
    state.default = default
    if state.base_ref != default:
        state.inputs["own_refusal"] = f"base-not-default:{state.base_ref}"
        return replace(state.stopped, reason=state.inputs["own_refusal"])
    try:
        state.config = state.inputs["config"] = _config.with_default_branch(
            state.repo, state.config, default
        )
    except _types.StopReadError as exc:
        state.details["defaultBranchConfig"] = str(exc)
        return replace(state.stopped, reason=exc.reason)
    state.details["reportOnly"] = (
        state.config.dependabot_mode != "enforce"
        if state.dependabot_pr
        else state.config.report_only
    )
    if state.config.notes:
        state.details["configNotes"] = list(state.config.notes)
    if _models.enabled_authority(state.config) != opts.authority:
        return replace(state.stopped, reason=_config.AUTHORITY_DIFFERS)
    permission = _gh.permission_reader(state.repo)
    state.readers = {
        "agent_identity": state.identity,
        "self_logins": opts.self_logins,
        "permission": permission,
    }
    state.inputs.update(permission=permission, self_logins=opts.self_logins)
    if (
        opts.stop_when_closed
        and state.pr.get("state") == "closed"
        and state.pr.get("merged") is True
    ):
        return replace(state.stopped, reason=_shared.not_open_refusal("MERGED"))
    return None


def _resolve_shared_reuse(
    state: _AssessState,
) -> tuple[SharedPostMerge | None, Callable[[SharedPostMerge], object] | None]:
    opts = state.opts
    share = opts.share
    if opts.shared is None:
        return None, share
    unusable = _shared.shared_refusal(
        state.repo,
        opts.shared,
        branch=state.default,
        base_sha=state.history_sha,
        identity=state.login,
        self_logins=opts.self_logins,
        lane=state.lane,
        authority=opts.authority,
    )
    if _room._kept_unverified(
        state.repo,
        state.default,
        state.login,
        opts.shared,
        unusable,
        opts.runs_unchanged,
    ):
        unusable = None
        state.details["postMergeShared"] = "kept:unverified-stale"
    else:
        state.details["postMergeShared"] = f"unused:{unusable}" if unusable else "used"
    if unusable in _shared.SHARED_BINDING_REFUSALS:
        share = None
    return (None if unusable else opts.shared), share


def _publish_shared(
    state: _AssessState,
    share: Callable[[SharedPostMerge], object] | None,
    computed_at: datetime,
    policy_floor: datetime | None,
) -> None:
    if not (
        share is not None
        and isinstance(state.head, str)
        and _types.SHA_RE.fullmatch(state.head)
        and state.gate.report.get("readable") is True
    ):
        return
    try:
        config_sha = _shared.newest_config_commit(state.repo, state.history_sha)
    except _types.PolicyReadError:
        config_sha = None
    if config_sha and state.floor is not None:
        share(
            _shared.SharedPostMerge(
                main_sha=state.head,
                config_sha=config_sha,
                identity=state.login,
                self_logins=frozenset(state.opts.self_logins),
                lane_merges_only=state.lane,
                computed_at=computed_at,
                demotion=state.demotion,
                floor=state.floor,
                gate=state.gate,
                policy_floor=policy_floor,
            )
        )


def _check_post_merge(state: _AssessState) -> UnattendedPolicy | None:
    reuse, share = _resolve_shared_reuse(state)
    computed_at = datetime.now(UTC)
    owner, name = _gh._split_repo(state.repo)
    if share is not None and reuse is None:
        with contextlib.suppress(_types.PolicyReadError):
            state.head = _carry.base_tip(owner, name, state.default)
    state.demotion = (
        reuse.demotion
        if reuse
        else _demotion.read_demotion(state.repo, **state.readers)
    )
    state.details["demotion"] = {
        "active": state.demotion.active,
        "reason": state.demotion.reason,
        "records": list(state.demotion.records),
    }
    policy_floor: datetime | None = None
    if reuse:
        state.floor, state.gate = reuse.floor, reuse.gate
    else:
        try:
            policy_floor = _history.merged_since_floor(
                state.repo, state.history_sha, state.demotion, state.opts.authority
            )
        except _types.PolicyReadError as exc:
            return replace(state.stopped, reason=f"post-merge:floor-unreadable: {exc}")
        state.gate = (
            state.opts.post_merge(policy_floor, state.login)
            if state.opts.post_merge is not None
            else _shared.PostMergeGate("unchecked", {}, None)
        )
        state.floor = state.gate.floor_from(policy_floor)
    state.details["mergedSince"] = state.floor.isoformat()
    state.details["postMerge"] = dict(state.gate.report)
    _publish_shared(state, share, computed_at, policy_floor)
    if state.gate.refusal:
        return replace(state.stopped, reason=f"post-merge:{state.gate.refusal}")
    return None


__all__ = ()
