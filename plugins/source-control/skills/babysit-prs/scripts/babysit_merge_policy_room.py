from __future__ import annotations

from collections.abc import Callable, Collection, Mapping
from dataclasses import dataclass, field
from datetime import UTC, datetime
from functools import partial
from typing import Any

import babysit_merge_policy_config as _config
import babysit_merge_policy_controls as _controls
import babysit_merge_policy_demotion as _demotion
import babysit_merge_policy_gh as _gh
import babysit_merge_policy_history as _history
import babysit_merge_policy_models as _models
import babysit_merge_policy_queue as _queue
import babysit_merge_policy_shared as _shared
import babysit_merge_policy_types as _types
from babysit_merge_policy_demotion import Demotion
from babysit_merge_policy_queue import FLIGHT_COUNTED
from babysit_merge_policy_shared import PostMergeGate, SharedPostMerge


@dataclass(frozen=True)
class LaneRoom:
    refusal: str | None = None
    unreadable: str | None = None
    count: int = 0
    cap: int = 1
    queued: frozenset[int] = frozenset()
    rung: str = "off"
    post_merge: Mapping[str, str | None] | None = None

    def report(self) -> dict[str, Any]:
        return {
            "refusal": self.refusal,
            "unreadable": self.unreadable,
            "count": self.count,
            "cap": self.cap,
            "queued": sorted(self.queued),
            "rung": self.rung,
            "postMerge": None if self.post_merge is None else dict(self.post_merge),
        }


@dataclass(frozen=True)
class _MovedRequest:
    repo: str
    default: str
    identity: str
    shared: SharedPostMerge
    runs_unchanged: Callable[[SharedPostMerge, str], bool]
    reread_demotion: bool = field(default=False, kw_only=True)


def _moved(req: _MovedRequest) -> str | None:
    owner, name = _gh.split_repo(req.repo)
    _, head = _config.default_branch_head(req.repo, req.default)
    if head != req.shared.main_sha:
        return "head-moved"
    if _shared.newest_config_commit(req.repo, head) != req.shared.config_sha:
        return "config-moved"
    probed = _shared._demotion_changed(owner, name, req.shared, req.identity)
    if probed and not req.reread_demotion:
        return "demotion-changed"
    if not req.runs_unchanged(req.shared, req.default):
        return "runs-moved"
    if probed and req.shared.demotion != _read_demotion_as(
        req.repo, req.identity, req.shared.self_logins
    ):
        return "demotion-changed"
    return None


def _read_demotion_as(
    repo: str, identity: str, self_logins: Collection[str]
) -> Demotion:
    return _demotion.read_demotion(
        repo,
        agent_identity=identity,
        self_logins=self_logins,
        permission=_gh.permission_reader(repo),
    )


@dataclass(frozen=True)
class _KeptUnverifiedRequest:
    repo: str
    default: str
    identity: str
    shared: SharedPostMerge
    unusable: str | None
    runs_unchanged: Callable[[SharedPostMerge, str], bool] | None


def _kept_unverified(req: _KeptUnverifiedRequest) -> bool:
    if req.unusable != "unverified-stale" or req.runs_unchanged is None:
        return False
    try:
        return (
            _moved(
                _MovedRequest(
                    req.repo,
                    req.default,
                    req.identity,
                    req.shared,
                    req.runs_unchanged,
                )
            )
            is None
        )
    except (RuntimeError, ValueError, OSError):
        return False


def _recompute_shared(
    repo: str,
    default: str,
    identity: str,
    post_merge: Callable[[datetime, str], PostMergeGate],
    now: datetime | None,
) -> SharedPostMerge | None:
    self_logins: frozenset[str] = frozenset()
    computed_at = now or datetime.now(UTC)
    _, head = _config.default_branch_head(repo, default)
    config_sha = _shared.newest_config_commit(repo, head)
    demotion = _read_demotion_as(repo, identity, self_logins)
    policy_floor = _history.merged_since_floor(repo, head, demotion, _models.PR_MERGE)
    gate = post_merge(policy_floor, identity)
    if gate.report.get("readable") is not True:
        return None
    return _shared.SharedPostMerge(
        main_sha=head,
        config_sha=config_sha,
        identity=identity,
        self_logins=self_logins,
        lane_merges_only=True,
        computed_at=computed_at,
        demotion=demotion,
        floor=gate.floor_from(policy_floor),
        gate=gate,
        policy_floor=policy_floor,
    )


@dataclass(frozen=True)
class _SettleSharedOptions:
    default: str
    base_sha: str
    identity: str
    code_unchanged: bool
    now: datetime | None = None
    runs_unchanged: Callable[[SharedPostMerge, str], bool] | None = None
    keep: bool = True
    post_merge: Callable[[datetime, str], PostMergeGate] | None = None
    outcome: dict[str, str | None] | None = None


def settle_shared(
    repo: str, shared: SharedPostMerge, **kwargs: Any
) -> tuple[SharedPostMerge | None, str | None]:
    opts = _SettleSharedOptions(**kwargs)
    note = {} if opts.outcome is None else opts.outcome
    note.update(answer="refused", reason=None, moved=None)
    unusable = (
        _shared.shared_refusal(
            repo,
            shared,
            branch=opts.default,
            base_sha=opts.base_sha,
            identity=opts.identity,
            self_logins=frozenset(),
            lane=True,
            authority=_models.PR_MERGE,
            now=opts.now,
        )
        if opts.code_unchanged
        else "code-changed"
    )
    if not unusable:
        note["answer"] = "reused"
        return shared, None
    note["reason"] = unusable
    current = False
    try:
        if opts.keep and unusable == "demotion-changed":
            current = shared.demotion == _read_demotion_as(
                repo, opts.identity, frozenset()
            )
        elif (
            opts.keep
            and unusable == "unverified-stale"
            and opts.runs_unchanged is not None
        ):
            note["moved"] = _moved(
                _MovedRequest(
                    repo,
                    opts.default,
                    opts.identity,
                    shared,
                    opts.runs_unchanged,
                    reread_demotion=True,
                )
            )
            current = note["moved"] is None
    except (RuntimeError, ValueError, OSError):
        note["moved"] = "unreadable" if unusable == "unverified-stale" else None
    if current:
        note["answer"] = "kept"
        return shared, None
    if opts.post_merge is None:
        return None, f"post-merge answer {unusable}"
    try:
        fresh = _recompute_shared(
            repo, opts.default, opts.identity, opts.post_merge, opts.now
        )
    except (RuntimeError, ValueError, OSError) as exc:
        return None, f"post-merge answer {unusable}: {exc}"
    if fresh is None:
        return None, f"post-merge answer {unusable}: unreadable"
    note["answer"] = "recomputed"
    return fresh, None


@dataclass(frozen=True)
class _LaneRoomOptions:
    lane_rung_cap: str | None
    code_unchanged: bool
    now: datetime | None = None
    post_merge: Callable[[datetime, str], PostMergeGate] | None = None
    runs_unchanged: Callable[[SharedPostMerge, str], bool] | None = None


def lane_room(repo: str, shared: SharedPostMerge | None, **kwargs: Any) -> LaneRoom:
    opts = _LaneRoomOptions(**kwargs)
    if shared is None:
        return LaneRoom(unreadable="post-merge answer missing or unreadable")
    try:
        default = _gh.default_branch(repo, shared=True)
        config = _config._default_branch_config(repo, default)
    except _types.PolicyReadError as exc:
        return LaneRoom(unreadable=f"config: {exc}")
    if _models.enabled_authority(config) != _models.PR_MERGE:
        return LaneRoom(refusal=_types.AUTHORITY_UNCONFIGURED)
    identity = config.agent_identity
    if not identity:
        return LaneRoom(unreadable="no agent identity")
    note: dict[str, str | None] = {}
    settled, unusable = settle_shared(
        repo,
        shared,
        default=default,
        base_sha=config.base_sha,
        identity=identity,
        code_unchanged=opts.code_unchanged,
        now=opts.now,
        runs_unchanged=opts.runs_unchanged,
        keep=opts.post_merge is not None,
        post_merge=opts.post_merge,
        outcome=note,
    )
    room = partial(LaneRoom, post_merge=note)
    if settled is None:
        return room(unreadable=unusable)
    shared = settled
    if shared.gate.refusal:
        return room(refusal=f"post-merge:{shared.gate.refusal}")
    cap = _controls.rung_cap(
        repo, authority=_models.PR_MERGE, lane_value=opts.lane_rung_cap
    )
    rung = _config.effective_rung(
        config_rung=config.rung,
        loop_merge=config.loop_merge,
        cap=cap.value,
        demoted=shared.demotion.active,
    )
    if rung.rung == "off":
        return room(refusal=f"rung-off:{rung.limited_by}")
    flight_cap, _ = _config.run_max_in_flight(repo, default, config.base_sha, config)
    flight = _queue.in_flight(
        repo,
        agent_identity=identity,
        self_logins=shared.self_logins,
        verified=shared.gate.verified,
        branch=default,
        merged_since=shared.floor,
        lane_merges_only=True,
        max_in_flight=flight_cap,
    )
    if flight.queued is None or not (flight.clear or flight.at_cap):
        return room(unreadable=f"in-flight:{flight.reason}", cap=flight_cap)
    return room(
        count=flight.count if flight.clear else flight_cap,
        cap=flight_cap,
        queued=flight.queued,
        rung=rung.rung,
    )


__all__ = (
    "FLIGHT_COUNTED",
    "LaneRoom",
    "_kept_unverified",
    "_moved",
    "_read_demotion_as",
    "_recompute_shared",
    "lane_room",
    "settle_shared",
)
