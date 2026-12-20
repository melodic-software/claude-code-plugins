"""Assessment state model and precheck/post-merge phase helpers."""

from __future__ import annotations

import contextlib
import importlib
import sys
from collections.abc import Callable, Collection, Sequence
from dataclasses import dataclass, field
from datetime import UTC, datetime
from types import ModuleType
from typing import Any

from babysit_merge_policy_models import LOCAL_BABYSIT
from babysit_merge_policy_shared import PostMergeGate, Promotion, SharedPostMerge
from babysit_merge_policy_types import UnattendedPolicy


def _p() -> ModuleType:
    return sys.modules.get("babysit_merge_policy") or importlib.import_module(
        "babysit_merge_policy"
    )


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
    hold_labels: Sequence[str] | None = field(
        default_factory=lambda: _p().MERGE_HOLD_LABELS
    )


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
    cached = _p().run_cache.get("acting-login", held, None)
    if isinstance(cached, str):
        return cached
    try:
        login = _p().read_acting_login()
        _p().run_cache.put("acting-login", held, login)
        return login
    except _p().PolicyReadError:
        return None


def _init_assess_state(repo: str, number: int, opts: _AssessOptions) -> _AssessState:
    pr = _p().pull_request(repo, number)
    base_ref = str(_p().json_object(pr.get("base")).get("ref"))
    base_sha = str(_p().json_object(pr.get("base")).get("sha"))
    config = _p().read_config_at(repo, base_sha)
    fallback = None
    if config.error == "config-parse-error":
        config = _p()._default_branch_config(repo)
        fallback = (
            f"{_p().CONFIG_PATH} at {base_sha}: config-parse-error; "
            f"read at the default branch head {config.base_sha}"
        )
    if config.error:
        raise _p().PolicyReadError(f"{_p().CONFIG_PATH} at {base_sha}: {config.error}")
    identity = config.agent_identity
    lane = opts.authority == _p().PR_MERGE
    dependabot_pr = lane and _p().is_dependabot_pull_request(pr)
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
    stopped = _p().UnattendedPolicy(
        _p().AUTHORITY_UNCONFIGURED, identity, details, enabled=False, inputs=inputs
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
    if _p().enabled_authority(state.config) != opts.authority:
        return state.stopped
    held = _p().run_cache.credentials()
    acting_login = _resolve_acting_login(opts.acting_login, held)
    resolved = _p().resolve_identity(state.identity, acting_login, opts.self_logins)
    state.details["identity"] = resolved.login
    if resolved.reason or resolved.login is None:
        return _p().replace(state.stopped, reason=resolved.reason)
    passed = f"{held}|{resolved.login.casefold()}"
    credentials = (
        None
        if _p().run_cache.get("identity-only", passed, None) is True
        else _p().credential_refusal(resolved.login)
    )
    if credentials is None:
        _p().run_cache.put("identity-only", passed, True)
    state.details["credentials"] = credentials or "identity-only"
    if credentials:
        return _p().replace(state.stopped, reason=f"credentials:{credentials}")
    state.login = resolved.login
    state.inputs["identity"] = resolved.login
    state.inputs["lane_kill_switch"] = opts.lane_kill_switch
    kill = _p().kill_switch(
        state.repo, authority=opts.authority, lane_value=opts.lane_kill_switch
    )
    state.details["killSwitch"] = {"proceed": kill.proceed, "reason": kill.reason}
    if not kill.proceed:
        return _p().replace(state.stopped, reason=f"kill-switch:{kill.reason}")
    return None


def _check_default_branch_config(state: _AssessState) -> UnattendedPolicy | None:
    opts = state.opts
    try:
        default = _p()._default_branch(state.repo, shared=True)
    except _p().PolicyReadError:
        return _p().replace(state.stopped, reason=_p().DEFAULT_BRANCH_UNREADABLE)
    state.default = default
    if state.base_ref != default:
        state.inputs["own_refusal"] = f"base-not-default:{state.base_ref}"
        return _p().replace(state.stopped, reason=state.inputs["own_refusal"])
    try:
        state.config = state.inputs["config"] = _p().with_default_branch(
            state.repo, state.config, default
        )
    except _p().StopReadError as exc:
        state.details["defaultBranchConfig"] = str(exc)
        return _p().replace(state.stopped, reason=exc.reason)
    state.details["reportOnly"] = (
        state.config.dependabot_mode != "enforce"
        if state.dependabot_pr
        else state.config.report_only
    )
    if state.config.notes:
        state.details["configNotes"] = list(state.config.notes)
    if _p().enabled_authority(state.config) != opts.authority:
        return _p().replace(state.stopped, reason=_p().AUTHORITY_DIFFERS)
    permission = _p().permission_reader(state.repo)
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
        return _p().replace(state.stopped, reason=_p().not_open_refusal("MERGED"))
    return None


def _resolve_shared_reuse(
    state: _AssessState,
) -> tuple[SharedPostMerge | None, Callable[[SharedPostMerge], object] | None]:
    opts = state.opts
    share = opts.share
    if opts.shared is None:
        return None, share
    unusable = _p().shared_refusal(
        state.repo,
        opts.shared,
        branch=state.default,
        base_sha=state.history_sha,
        identity=state.login,
        self_logins=opts.self_logins,
        lane=state.lane,
        authority=opts.authority,
    )
    if _p()._kept_unverified(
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
    if unusable in _p().SHARED_BINDING_REFUSALS:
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
        and _p().SHA_RE.fullmatch(state.head)
        and state.gate.report.get("readable") is True
    ):
        return
    try:
        config_sha = _p().newest_config_commit(state.repo, state.history_sha)
    except _p().PolicyReadError:
        config_sha = None
    if config_sha:
        share(
            _p().SharedPostMerge(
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
    owner, name = _p()._split_repo(state.repo)
    if share is not None and reuse is None:
        with contextlib.suppress(_p().PolicyReadError):
            state.head = _p().base_tip(owner, name, state.default)
    state.demotion = (
        reuse.demotion if reuse else _p().read_demotion(state.repo, **state.readers)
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
            policy_floor = _p().merged_since_floor(
                state.repo, state.history_sha, state.demotion, state.opts.authority
            )
        except _p().PolicyReadError as exc:
            return _p().replace(
                state.stopped, reason=f"post-merge:floor-unreadable: {exc}"
            )
        state.gate = (
            state.opts.post_merge(policy_floor, state.login)
            if state.opts.post_merge is not None
            else _p().PostMergeGate("unchecked", {}, None)
        )
        state.floor = state.gate.floor_from(policy_floor)
    state.details["mergedSince"] = state.floor.isoformat()
    state.details["postMerge"] = dict(state.gate.report)
    _publish_shared(state, share, computed_at, policy_floor)
    if state.gate.refusal:
        return _p().replace(state.stopped, reason=f"post-merge:{state.gate.refusal}")
    return None


__all__ = ()
