from __future__ import annotations

import sys
from collections.abc import Callable, Mapping
from dataclasses import asdict, dataclass, fields, replace
from typing import Any, cast

import babysit_merge_policy_carry as _carry
import babysit_merge_policy_config_read as _config_read
import babysit_merge_policy_gh as _gh
import babysit_merge_policy_models as _models
import babysit_merge_policy_types as _types
import babysit_run_cache as run_cache
from babysit_merge_policy_config_read import (
    AUTHORITY_CONFLICT,
    CONFIG_FIELDS,
    _cap,
    _union,
    identity_keys,
    rung_code,
)
from babysit_merge_policy_models import IssueStatusConfig, PipelineConfig
from babysit_util import json_object

AUTHORITY_DIFFERS = "authority-differs"


BASE_KEPT_FIELDS: dict[str, str] = {
    row.name: row.combine for row in CONFIG_FIELDS if isinstance(row.combine, str)
}


def stricter_config(base: PipelineConfig, main: PipelineConfig) -> PipelineConfig:
    identities = identity_keys(base, main)
    if "" not in identities and len(identities) > 1:
        raise _types.StopReadError(
            AUTHORITY_DIFFERS,
            f"merge.agent-identity is {base.agent_identity!r} at the base "
            f"{base.base_sha} and {main.agent_identity!r} at the default branch "
            f"head {main.base_sha}",
        )
    return replace(
        base,
        **{
            row.name: row.combine(base, main)
            for row in CONFIG_FIELDS
            if not isinstance(row.combine, str)
        },
    )


DEFAULT_BRANCH_CONFIG_SECTION = "default-branch-config"


SHARED_HEAD_CONFIGS: dict[str, str] = {}


def _cached_config(value: Any) -> PipelineConfig | None:
    if (
        not isinstance(value, dict)
        or "floor_paths" not in value
        or "issue_status" not in value
    ):
        return None
    try:
        raw = cast(dict[str, Any], value)
        kwargs: dict[str, Any] = {
            k: tuple(cast(list[Any], v)) if isinstance(v, list) else v
            for k, v in raw.items()
            if k != "issue_status"
        }
        c = _models.PipelineConfig(
            **kwargs,
            issue_status=_cached_issue_status(raw.get("issue_status")),
        )
        if isinstance(c.floor_paths, tuple):
            c = replace(
                c,
                floor_paths=tuple(
                    tuple(row) if isinstance(row, list) else row
                    for row in c.floor_paths
                ),
            )
        ok = all(row.valid(getattr(c, row.name)) for row in CONFIG_FIELDS)
    except (TypeError, ValueError):
        return None
    return c if ok else None


def _cached_issue_status(value: Any) -> IssueStatusConfig | None:
    if value is None:
        return None
    if not isinstance(value, dict):
        raise ValueError("not a saved issue status")

    def pairs(rows: Any, first: type, second: Callable[[Any], bool]) -> tuple:
        if not isinstance(rows, list) or not all(
            isinstance(r, list) and len(r) == 2 and type(r[0]) is first and second(r[1])
            for r in rows
        ):
            raise ValueError("not a saved issue status")
        return tuple((a, tuple(b) if isinstance(b, list) else b) for a, b in rows)

    def text(v: Any) -> bool:
        return isinstance(v, str) and bool(v)

    def texts(v: Any) -> bool:
        return isinstance(v, list) and bool(v) and all(text(x) for x in v)

    order = value.get("order")
    holds = value.get("hold_states")
    status = _models.IssueStatusConfig(
        value.get("field_id"),
        pairs(value.get("options"), str, text),
        pairs(value.get("labels"), str, texts),
        tuple(order) if texts(order) else (),
        value.get("error"),
        tuple(holds) if texts(holds) else (),
        value.get("ready_state"),
        None
        if value.get("bot_setters") is None
        else pairs(value.get("bot_setters"), int, text),
    )
    if (
        type(status.field_id) is not int
        or status.field_id < 1
        or status.error is not None
        or not status.order
        or not status.hold_states
        or not text(status.ready_state)
        or set(value) != {f.name for f in fields(_models.IssueStatusConfig)}
    ):
        raise ValueError("not a saved issue status")
    return status


CONFIG_AT_SECTION = "config-at"


def config_at(repo: str, sha: str) -> PipelineConfig:
    key = f"{repo}@{sha}"
    cached = _cached_config(run_cache.get(CONFIG_AT_SECTION, key, None))
    if cached is not None and cached.base_sha == sha:
        return cached
    config = _config_read.read_config_at(repo, sha)
    if not config.error and not config.notes:
        run_cache.put(CONFIG_AT_SECTION, key, asdict(config))
    return config


MAX_IN_FLIGHT_SECTION = "max-in-flight"


def default_branch_head(repo: str, branch: str | None = None) -> tuple[str, str]:
    owner, name = _gh.split_repo(repo)
    branch = branch or _gh.default_branch(repo)
    try:
        return branch, _carry.base_tip(owner, name, branch)
    except _types.PolicyReadError:
        raise _types.PolicyReadError(
            f"{repo}: the head of {branch} could not be read"
        ) from None


_default_branch_head = default_branch_head


def run_max_in_flight(
    repo: str,
    branch: str,
    head: str | None,
    base: PipelineConfig,
    *,
    shared: bool = True,
) -> tuple[int, str]:
    cached = (
        run_cache.get(MAX_IN_FLIGHT_SECTION, repo, run_cache.MAX_AGE)
        if shared
        else None
    )
    if type(cached) is int and cached >= 1:
        return cached, "default-branch"
    owner, name = _gh.split_repo(repo)
    try:
        if head is None:
            head = _carry.base_tip(owner, name, branch)
        config = (
            base
            if head == base.base_sha
            else _config_read.read_config_at(
                repo,
                head,
                lambda path, sha: (
                    _config_read._file_at(owner, name, path, sha)
                    if path in _types.CONFIG_PATHS
                    else None
                ),
            )
        )
    except _types.PolicyReadError:
        return base.max_in_flight, "base"
    if config.error:
        return base.max_in_flight, "base"
    if shared:
        run_cache.put(MAX_IN_FLIGHT_SECTION, repo, config.max_in_flight)
    return config.max_in_flight, "default-branch"


_run_max_in_flight = run_max_in_flight


def _default_branch_config(repo: str, branch: str | None = None) -> PipelineConfig:
    cached = _cached_config(
        run_cache.get(DEFAULT_BRANCH_CONFIG_SECTION, repo, run_cache.MAX_AGE)
    )
    if cached is not None:
        SHARED_HEAD_CONFIGS[repo] = cached.base_sha
        return cached
    _, head = default_branch_head(repo, branch)
    config = config_at(repo, head)
    if config.error:
        raise _types.StopReadError(
            _types.DEFAULT_BRANCH_UNREADABLE,
            f"{_types.CONFIG_PATH} at the default branch head {head}: {config.error}",
        )
    run_cache.put(DEFAULT_BRANCH_CONFIG_SECTION, repo, asdict(config))
    run_cache.put(MAX_IN_FLIGHT_SECTION, repo, config.max_in_flight)
    return config


def resolve(repo: str, number: int | None = None) -> _types.UnattendedPolicy:
    if number is None:
        _, sha = default_branch_head(repo)
    else:
        sha = str(json_object(_gh.pull_request(repo, number).get("base")).get("sha"))
    config = _config_read.read_config_at(repo, sha)
    if config.error:
        raise _types.PolicyReadError(f"{_types.CONFIG_PATH} at {sha}: {config.error}")
    configs = [config]
    if number is not None:
        configs.append(_default_branch_config(repo))
    identities: list[str] = []
    for c in configs:
        login = (c.agent_identity or "").strip()
        if login and login.casefold() not in {i.casefold() for i in identities}:
            identities.append(login)
    reason = (
        _types.NOT_ASSESSED
        if _models.enabled_authority(config)
        else _types.AUTHORITY_UNCONFIGURED
    )
    return _types.UnattendedPolicy(
        reason,
        identities[0] if identities else None,
        None if number is None else {"agentIdentities": identities},
        enabled=False,
    )


def pin_holds(repo: str) -> bool:
    try:
        return _default_branch_config(repo).pin_hold
    except _types.PolicyReadError:
        return _types.HOLD_SWITCHES["merge.pin-hold"]


def vouch_provenance_holds(repo: str) -> bool:
    try:
        return _default_branch_config(repo).vouch_provenance_hold
    except _types.PolicyReadError:
        return _types.HOLD_SWITCHES["merge.vouch-provenance-hold"]


def _vouch_bot_hold(owner: str, name: str, number: int, reason: str) -> bool:
    if vouch_provenance_holds(f"{owner}/{name}"):
        return True
    print(
        f"::notice::#{number} {reason}: merge.vouch-provenance-hold is off, so it holds nothing",
        file=sys.stderr,
    )
    return False


def with_default_branch(
    repo: str, base: PipelineConfig, branch: str | None = None
) -> PipelineConfig:
    main = _default_branch_config(repo, branch)
    return base if main.base_sha == base.base_sha else stricter_config(base, main)


def lane_identity(repo: str, base_sha: str) -> tuple[str | None, str]:
    try:
        base = config_at(repo, base_sha)
        if base.error:
            return None, f"{_types.CONFIG_PATH} at the base {base_sha}: {base.error}"
        main = _default_branch_config(repo)
    except _types.PolicyReadError as exc:
        return None, str(exc)
    keys = identity_keys(base, main)
    if "" in keys or len(keys) != 1:
        return None, (
            f"merge.agent-identity is {base.agent_identity!r} at the base {base_sha} "
            f"and {main.agent_identity!r} at the default branch head {main.base_sha}"
        )
    return base.agent_identity, (
        f"merge.agent-identity in {_types.CONFIG_PATH} at the base {base_sha} and the "
        f"default branch head {main.base_sha}"
    )


@dataclass(frozen=True)
class EffectiveRung:
    rung: str
    inputs: Mapping[str, str]
    limited_by: str | None


def effective_rung(
    *, config_rung: str | None, loop_merge: str | None, cap: str | None, demoted: bool
) -> EffectiveRung:
    config_rung, cap = rung_code(config_rung), rung_code(cap)
    inputs = {
        "merge.rung": config_rung if config_rung in _types.RUNG_RANK else "off",
        _types.LOOP_MERGE_KEY: _types.LOOP_MERGE_RUNG.get(loop_merge or "", "off"),
        "rungCap": "C3" if cap is None else (cap if cap in _types.RUNG_RANK else "off"),
        "demotion": "off" if demoted else "C3",
    }
    limited_by = min(inputs, key=lambda name: _types.RUNG_RANK[inputs[name]])
    rung = inputs[limited_by]
    report = dict(
        inputs, rungCap=cap or "none", demotion="active" if demoted else "none"
    )
    return EffectiveRung(rung, report, limited_by if rung == "off" else None)


__all__ = (
    "AUTHORITY_CONFLICT",
    "AUTHORITY_DIFFERS",
    "BASE_KEPT_FIELDS",
    "CONFIG_AT_SECTION",
    "DEFAULT_BRANCH_CONFIG_SECTION",
    "MAX_IN_FLIGHT_SECTION",
    "SHARED_HEAD_CONFIGS",
    "EffectiveRung",
    "_cached_config",
    "_cached_issue_status",
    "_cap",
    "_default_branch_config",
    "_default_branch_head",
    "_run_max_in_flight",
    "_union",
    "_vouch_bot_hold",
    "config_at",
    "default_branch_head",
    "effective_rung",
    "lane_identity",
    "pin_holds",
    "resolve",
    "run_max_in_flight",
    "rung_code",
    "stricter_config",
    "vouch_provenance_holds",
    "with_default_branch",
)
