"""Pipeline config combining, caching, default-branch checks, and effective rung."""

from __future__ import annotations

import sys
from collections.abc import Callable, Mapping
from dataclasses import asdict, dataclass, fields
from typing import Any, cast

from babysit_merge_policy_config_read import CONFIG_FIELDS, identity_keys
from babysit_merge_policy_models import IssueStatusConfig, PipelineConfig
from dataclasses import replace
import babysit_merge_policy_config_read as _config_read
import babysit_merge_policy_gh as _gh
import babysit_merge_policy_models as _models
import babysit_merge_policy_types as _types
import babysit_run_cache as run_cache


AUTHORITY_CONFLICT = "base-and-default-branch-differ"


AUTHORITY_DIFFERS = "authority-differs"


def _cap(a: int | None, b: int | None) -> int | None:
    """The smaller cap, None being no cap."""
    return b if a is None else a if b is None else min(a, b)


def _union(a: tuple[Any, ...], b: tuple[Any, ...]) -> tuple[Any, ...]:
    return a + tuple(x for x in b if x not in a)


BASE_KEPT_FIELDS: dict[str, str] = {
    row.name: row.combine for row in CONFIG_FIELDS if isinstance(row.combine, str)
}


def stricter_config(base: PipelineConfig, main: PipelineConfig) -> PipelineConfig:
    """The stricter of the config at the pull request's base and at the
    default branch head, per setting. GitHub never moves a base SHA as the
    default branch advances, so a tightening on main reaches open pull
    requests here, and a pull request still cannot drop its base's
    declaration. Each field combines by its `CONFIG_FIELDS` row; a field in
    `BASE_KEPT_FIELDS` keeps the base's value for the reason listed there.
    An identity set on one side only switches the lane off, as a different
    authority does; raises `StopReadError` when both are set and differ."""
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
    """A saved config, or None (a miss, read again) for anything a config
    read could not have produced: each field's `CONFIG_FIELDS` row checks it."""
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
    """A saved `IssueStatusConfig`, or None for none saved; raises
    `ValueError` for anything a config read could not have saved, so the
    whole config is a miss."""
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
    """`read_config_at`, shared by the run's gate processes by commit: the
    files at a commit never change, so a saved read of any age serves. Only a
    read with no error and no note is saved, so a file that did not read is
    read again."""
    key = f"{repo}@{sha}"
    cached = _cached_config(run_cache.get(CONFIG_AT_SECTION, key, None))
    if cached is not None and cached.base_sha == sha:
        return cached
    config = _config_read.read_config_at(repo, sha)
    if not config.error and not config.notes:
        run_cache.put(CONFIG_AT_SECTION, key, asdict(config))
    return config


def _default_branch_config(repo: str, branch: str | None = None) -> PipelineConfig:
    """The config at the default branch head, saved once per cache window
    (`run_cache.MAX_AGE`) for the run's gate processes, never saving a failed
    read; saving it saves its `merge.max-in-flight` for `_run_max_in_flight`
    too. Raises `PolicyReadError` when the head or its config cannot be read,
    `StopReadError` when the config cannot be parsed."""
    cached = _cached_config(
        run_cache.get(DEFAULT_BRANCH_CONFIG_SECTION, repo, run_cache.MAX_AGE)
    )
    if cached is not None:
        SHARED_HEAD_CONFIGS[repo] = cached.base_sha
        return cached
    _, head = _gh._default_branch_head(repo, branch)
    config = config_at(repo, head)
    if config.error:
        raise _types.StopReadError(
            _types.DEFAULT_BRANCH_UNREADABLE,
            f"{_types.CONFIG_PATH} at the default branch head {head}: {config.error}",
        )
    run_cache.put(DEFAULT_BRANCH_CONFIG_SECTION, repo, asdict(config))
    run_cache.put(_gh.MAX_IN_FLIGHT_SECTION, repo, config.max_in_flight)
    return config


def pin_holds(repo: str) -> bool:
    """`merge.pin-hold` at the default branch head, the one reader every pin
    read-back follows (`babysit_postmerge.check`, `read_demotion`, the
    promotion-evidence publisher's `pinHoldOf`): `hold_switch`, so only true
    holds on a lane pin, and an unreadable config is off."""
    try:
        return _default_branch_config(repo).pin_hold
    except (_types.PolicyReadError, _types.StopReadError):
        return _types.HOLD_SWITCHES["merge.pin-hold"]


def vouch_provenance_holds(repo: str) -> bool:
    """`merge.vouch-provenance-hold` at the default branch head, read as
    `pin_holds` reads its key: only true makes a bot's or App's label, retitle
    or edit undo a person's vouch (`_label_provenance`,
    `_author_vouch_refusal`), and an unreadable config is off."""
    try:
        return _default_branch_config(repo).vouch_provenance_hold
    except (_types.PolicyReadError, _types.StopReadError):
        return _types.HOLD_SWITCHES["merge.vouch-provenance-hold"]


def _vouch_bot_hold(owner: str, name: str, number: int, reason: str) -> bool:
    """Whether `reason`, a bot's or App's act on `number`, holds: only with
    `merge.vouch-provenance-hold` on; off, the skipped hold is logged."""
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
    """The config a merge answers to: `stricter_config` of `base` and the
    config at the head of the default branch (`branch` when already read).
    Raises `PolicyReadError` when the head's cannot be read, `StopReadError`
    when it cannot be parsed or the agent identities differ."""
    main = _default_branch_config(repo, branch)
    return base if main.base_sha == base.base_sha else stricter_config(base, main)


def lane_identity(repo: str, base_sha: str) -> tuple[str | None, str]:
    """`merge.agent-identity` when the pull request's base commit and the
    default branch head both declare the same one, with where it was read.
    Never the head branch: a person merges `CONFIG_PATH`, so a value that
    widens what the worker may resolve comes only from reviewed config.
    None, with the reason, when either side is unset, they differ, or a read
    fails, so the caller keeps its refusal."""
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


def rung_code(value: str | None) -> str | None:
    """`value` with a rung name (`RUNG_NAMES`) read as its code; any other
    value, a code or an unknown one, unchanged."""
    return _types.RUNG_NAMES.get(value or "", value)


@dataclass(frozen=True)
class EffectiveRung:
    rung: str
    inputs: Mapping[str, str]
    limited_by: str | None


def effective_rung(
    *, config_rung: str | None, loop_merge: str | None, cap: str | None, demoted: bool
) -> EffectiveRung:
    """min(merge.rung, babysit_loop_merge, rung cap, demotion); an unknown input
    is off. `cap` None means no cap (a proven 404); `demoted` holds it off."""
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
    "_cap",
    "_union",
    "BASE_KEPT_FIELDS",
    "stricter_config",
    "DEFAULT_BRANCH_CONFIG_SECTION",
    "SHARED_HEAD_CONFIGS",
    "_cached_config",
    "_cached_issue_status",
    "CONFIG_AT_SECTION",
    "config_at",
    "_default_branch_config",
    "pin_holds",
    "vouch_provenance_holds",
    "_vouch_bot_hold",
    "with_default_branch",
    "lane_identity",
    "rung_code",
    "EffectiveRung",
    "effective_rung",
)
