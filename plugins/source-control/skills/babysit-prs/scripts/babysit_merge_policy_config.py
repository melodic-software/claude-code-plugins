"""Pipeline config combining, caching, default-branch checks, and effective rung."""

from __future__ import annotations

import importlib
import sys
from collections.abc import Callable, Mapping
from dataclasses import asdict, dataclass, fields
from types import ModuleType
from typing import Any

from babysit_merge_policy_models import IssueStatusConfig, PipelineConfig


def _p() -> ModuleType:
    return sys.modules.get("babysit_merge_policy") or importlib.import_module(
        "babysit_merge_policy"
    )


AUTHORITY_CONFLICT = "base-and-default-branch-differ"


AUTHORITY_DIFFERS = "authority-differs"


def _cap(a: int | None, b: int | None) -> int | None:
    """The smaller cap, None being no cap."""
    return b if a is None else a if b is None else min(a, b)


def _union(a: tuple[Any, ...], b: tuple[Any, ...]) -> tuple[Any, ...]:
    return a + tuple(x for x in b if x not in a)


BASE_KEPT_FIELDS: dict[str, str] = {
    "base_sha": "names the commit the base config was read at",
    "agent_identity": "a mismatch raises or switches `authority` off instead",
    "error": "a default branch head parse error raises before this merge",
    "check_inputs": "main's additions go to `head_check_inputs` instead",
    "risk_escalation_minutes": "timing only, so it tightens nothing",
    "quarantine_days": "post-merge reads it per commit through `read_config_at`",
    "confirm_wait_minutes": "read from the head's config or `read_config_at`",
    "lane_prs": "post-merge reads it per commit through `read_config_at`",
}


def stricter_config(base: PipelineConfig, main: PipelineConfig) -> PipelineConfig:
    """The stricter of the config at the pull request's base and at the
    default branch head, per setting. GitHub never moves a base SHA as the
    default branch advances, so a tightening on main reaches open pull
    requests here, and a pull request still cannot drop its base's
    declaration. Each field in `BASE_KEPT_FIELDS` keeps the base's value
    for the reason listed there; every other field is combined here.
    An identity set on one side only switches the lane off, as a different
    authority does; raises `StopReadError` when both are set and differ."""
    identities = {(c.agent_identity or "").strip().casefold() for c in (base, main)}
    if "" not in identities and len(identities) > 1:
        raise _p().StopReadError(
            _p().AUTHORITY_DIFFERS,
            f"merge.agent-identity is {base.agent_identity!r} at the base "
            f"{base.base_sha} and {main.agent_identity!r} at the default branch "
            f"head {main.base_sha}",
        )

    def loop_rank(value: str | None) -> int:
        return _p().RUNG_RANK[_p().LOOP_MERGE_RUNG.get(value or "", "off")]

    return _p().replace(
        base,
        rung=min(base.rung, main.rung, key=_p().RUNG_RANK.__getitem__),
        authority=base.authority
        if _p().enabled_authority(base) == _p().enabled_authority(main)
        and len(identities) == 1
        else _p().AUTHORITY_CONFLICT,
        max_changed_lines=_p()._cap(base.max_changed_lines, main.max_changed_lines),
        denied_paths=_p()._union(base.denied_paths, main.denied_paths),
        loop_merge=min(base.loop_merge, main.loop_merge, key=loop_rank),
        notes=base.notes + tuple(f"default branch head: {n}" for n in main.notes),
        report_only=base.report_only or main.report_only,
        require_verifier_verdict=base.require_verifier_verdict
        or main.require_verifier_verdict,
        dependabot_mode=min(
            base.dependabot_mode, main.dependabot_mode, key=_p().DEPENDABOT_MODES.index
        ),
        dependabot_majors="hold"
        if "hold" in (base.dependabot_majors, main.dependabot_majors)
        else base.dependabot_majors,
        high_path_floor=base.high_path_floor or main.high_path_floor,
        floor_paths=_p()._union(base.floor_paths, main.floor_paths),
        path_holds=base.path_holds or main.path_holds,
        pin_hold=base.pin_hold or main.pin_hold,
        vouch_provenance_hold=base.vouch_provenance_hold or main.vouch_provenance_hold,
        max_changed_files=_p()._cap(base.max_changed_files, main.max_changed_files),
        max_queue_ejections=min(base.max_queue_ejections, main.max_queue_ejections),
        queue_ejection_infra_causes=tuple(
            c
            for c in base.queue_ejection_infra_causes
            if c in main.queue_ejection_infra_causes
        ),
        max_verify_fails=min(base.max_verify_fails, main.max_verify_fails),
        verify_cap_attempts=min(base.verify_cap_attempts, main.verify_cap_attempts),
        earlier_fail_supersede=_p().SAME_CHANGE_CARRIES
        if _p().SAME_CHANGE_CARRIES
        in (base.earlier_fail_supersede, main.earlier_fail_supersede)
        else _p().LATEST_PASS,
        head_check_inputs=tuple(
            p for p in main.check_inputs if p not in base.check_inputs
        ),
        max_in_flight=min(base.max_in_flight, main.max_in_flight),
        adoption_idle_hours=main.adoption_idle_hours,
        spec_from_body_apps=main.spec_from_body_apps,
        self_merging_apps=main.self_merging_apps,
        issue_holds=_p()._union(base.issue_holds, main.issue_holds),
        issue_status=main.issue_status or base.issue_status,
        baseline_file=base.baseline_file
        if base.baseline_file == main.baseline_file
        else None,
        synced_copy_apps=tuple(
            a for a in base.synced_copy_apps if a in main.synced_copy_apps
        ),
        synced_copy_branch=base.synced_copy_branch
        if base.synced_copy_branch == main.synced_copy_branch
        else None,
    )


DEFAULT_BRANCH_CONFIG_SECTION = "default-branch-config"


SHARED_HEAD_CONFIGS: dict[str, str] = {}


def _cached_config(value: Any) -> PipelineConfig | None:
    """A saved config, or None (a miss, read again) for anything a config
    read could not have produced."""
    if (
        not isinstance(value, dict)
        or "floor_paths" not in value
        or "issue_status" not in value
    ):
        return None
    try:
        c = _p().PipelineConfig(
            **{
                k: tuple(v) if isinstance(v, list) else v
                for k, v in value.items()
                if k != "issue_status"
            },
            issue_status=_p()._cached_issue_status(value.get("issue_status")),
        )
        c = _p().replace(c, floor_paths=tuple(tuple(row) for row in c.floor_paths))

        def texts(t: Any) -> bool:
            return isinstance(t, tuple) and all(isinstance(x, str) for x in t)

        def count(v: Any, least: int) -> bool:
            return type(v) is int and v >= least

        ok = (
            isinstance(c.base_sha, str)
            and _p().SHA_RE.fullmatch(c.base_sha)
            and c.error is None
            and c.rung in _p().RUNG_RANK
            and all(
                v is None or isinstance(v, str)
                for v in (c.authority, c.agent_identity, c.loop_merge, c.baseline_file)
            )
            and all(
                v is None or count(v, 0)
                for v in (c.max_changed_lines, c.max_changed_files)
            )
            and all(
                texts(t)
                for t in (
                    c.denied_paths,
                    c.notes,
                    c.check_inputs,
                    c.head_check_inputs,
                    c.issue_holds,
                    c.queue_ejection_infra_causes,
                )
            )
            and set(c.queue_ejection_infra_causes)
            <= set(_p().QUEUE_EJECTION_INFRA_CAUSES)
            and all(
                len(row) == 3
                and isinstance(row[0], str)
                and row[1] in _p().FLOOR_ROW_CLASSES
                and type(row[2]) is bool
                for row in c.floor_paths
            )
            and all(
                type(b) is bool
                for b in (
                    c.report_only,
                    c.require_verifier_verdict,
                    c.high_path_floor,
                    c.path_holds,
                    c.pin_hold,
                    c.vouch_provenance_hold,
                )
            )
            and c.dependabot_mode in _p().DEPENDABOT_MODES
            and c.dependabot_majors in _p().DEPENDABOT_MAJORS
            and count(c.max_in_flight, 1)
            and count(c.max_queue_ejections, 1)
            and count(c.risk_escalation_minutes, 0)
            and count(c.max_verify_fails, 1)
            and count(c.verify_cap_attempts, 0)
            and c.earlier_fail_supersede in _p().EARLIER_FAIL_SUPERSEDE_MODES
            and (
                c.adoption_idle_hours is None
                or count(c.adoption_idle_hours, 1)
                and c.adoption_idle_hours <= _p().MAX_ADOPTION_IDLE_HOURS
            )
            and isinstance(c.spec_from_body_apps, tuple)
            and all(count(i, 1) for i in c.spec_from_body_apps)
            and isinstance(c.self_merging_apps, tuple)
            and all(count(i, 1) for i in c.self_merging_apps)
        )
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
    status = _p().IssueStatusConfig(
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
        or set(value) != {f.name for f in fields(_p().IssueStatusConfig)}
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
    cached = _p()._cached_config(_p().run_cache.get(_p().CONFIG_AT_SECTION, key, None))
    if cached is not None and cached.base_sha == sha:
        return cached
    config = _p().read_config_at(repo, sha)
    if not config.error and not config.notes:
        _p().run_cache.put(_p().CONFIG_AT_SECTION, key, asdict(config))
    return config


def _default_branch_config(repo: str, branch: str | None = None) -> PipelineConfig:
    """The config at the default branch head, saved once per cache window
    (`run_cache.MAX_AGE`) for the run's gate processes, never saving a failed
    read; saving it saves its `merge.max-in-flight` for `_run_max_in_flight`
    too. Raises `PolicyReadError` when the head or its config cannot be read,
    `StopReadError` when the config cannot be parsed."""
    cached = _p()._cached_config(
        _p().run_cache.get(
            _p().DEFAULT_BRANCH_CONFIG_SECTION, repo, _p().run_cache.MAX_AGE
        )
    )
    if cached is not None:
        _p().SHARED_HEAD_CONFIGS[repo] = cached.base_sha
        return cached
    _, head = _p()._default_branch_head(repo, branch)
    config = _p().config_at(repo, head)
    if config.error:
        raise _p().StopReadError(
            _p().DEFAULT_BRANCH_UNREADABLE,
            f"{_p().CONFIG_PATH} at the default branch head {head}: {config.error}",
        )
    _p().run_cache.put(_p().DEFAULT_BRANCH_CONFIG_SECTION, repo, asdict(config))
    _p().run_cache.put(_p().MAX_IN_FLIGHT_SECTION, repo, config.max_in_flight)
    return config


def pin_holds(repo: str) -> bool:
    """`merge.pin-hold` at the default branch head, the one reader every pin
    read-back follows (`babysit_postmerge.check`, `read_demotion`, the
    promotion-evidence publisher's `pinHoldOf`): `hold_switch`, so only true
    holds on a lane pin, and an unreadable config is off."""
    try:
        return _p()._default_branch_config(repo).pin_hold
    except (_p().PolicyReadError, _p().StopReadError):
        return _p().HOLD_SWITCHES["merge.pin-hold"]


def vouch_provenance_holds(repo: str) -> bool:
    """`merge.vouch-provenance-hold` at the default branch head, read as
    `pin_holds` reads its key: only true makes a bot's or App's label, retitle
    or edit undo a person's vouch (`_label_provenance`,
    `_author_vouch_refusal`), and an unreadable config is off."""
    try:
        return _p()._default_branch_config(repo).vouch_provenance_hold
    except (_p().PolicyReadError, _p().StopReadError):
        return _p().HOLD_SWITCHES["merge.vouch-provenance-hold"]


def _vouch_bot_hold(owner: str, name: str, number: int, reason: str) -> bool:
    """Whether `reason`, a bot's or App's act on `number`, holds: only with
    `merge.vouch-provenance-hold` on; off, the skipped hold is logged."""
    if _p().vouch_provenance_holds(f"{owner}/{name}"):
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
    main = _p()._default_branch_config(repo, branch)
    return base if main.base_sha == base.base_sha else _p().stricter_config(base, main)


def lane_identity(repo: str, base_sha: str) -> tuple[str | None, str]:
    """`merge.agent-identity` when the pull request's base commit and the
    default branch head both declare the same one, with where it was read.
    Never the head branch: a person merges `CONFIG_PATH`, so a value that
    widens what the worker may resolve comes only from reviewed config.
    None, with the reason, when either side is unset, they differ, or a read
    fails, so the caller keeps its refusal."""
    try:
        base = _p().config_at(repo, base_sha)
        if base.error:
            return None, f"{_p().CONFIG_PATH} at the base {base_sha}: {base.error}"
        main = _p()._default_branch_config(repo)
    except _p().PolicyReadError as exc:
        return None, str(exc)
    keys = {(c.agent_identity or "").strip().casefold() for c in (base, main)}
    if "" in keys or len(keys) != 1:
        return None, (
            f"merge.agent-identity is {base.agent_identity!r} at the base {base_sha} "
            f"and {main.agent_identity!r} at the default branch head {main.base_sha}"
        )
    return base.agent_identity, (
        f"merge.agent-identity in {_p().CONFIG_PATH} at the base {base_sha} and the "
        f"default branch head {main.base_sha}"
    )


def rung_code(value: str | None) -> str | None:
    """`value` with a rung name (`RUNG_NAMES`) read as its code; any other
    value, a code or an unknown one, unchanged."""
    return _p().RUNG_NAMES.get(value or "", value)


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
    config_rung, cap = _p().rung_code(config_rung), _p().rung_code(cap)
    inputs = {
        "merge.rung": config_rung if config_rung in _p().RUNG_RANK else "off",
        _p().LOOP_MERGE_KEY: _p().LOOP_MERGE_RUNG.get(loop_merge or "", "off"),
        "rungCap": "C3" if cap is None else (cap if cap in _p().RUNG_RANK else "off"),
        "demotion": "off" if demoted else "C3",
    }
    limited_by = min(inputs, key=lambda name: _p().RUNG_RANK[inputs[name]])
    rung = inputs[limited_by]
    report = dict(
        inputs, rungCap=cap or "none", demotion="active" if demoted else "none"
    )
    return _p().EffectiveRung(rung, report, limited_by if rung == "off" else None)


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
