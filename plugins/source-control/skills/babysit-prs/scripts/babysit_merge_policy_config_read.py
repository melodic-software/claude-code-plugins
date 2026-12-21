"""Repository pipeline config parsing and resolution at a commit SHA."""

from __future__ import annotations

import base64
import binascii
import re
from collections.abc import Callable, Mapping
from dataclasses import dataclass, fields
from functools import cached_property
from typing import Any, cast

import babysit_merge_policy_gh as _gh
import babysit_merge_policy_history as _history
import babysit_merge_policy_models as _models
import babysit_merge_policy_types as _types
import babysit_merge_policy_yaml as _yaml
import babysit_repo_config as repo_config
from babysit_merge_policy_models import (
    EARLIER_FAIL_SUPERSEDE_MODES,
    ISSUE_HOLDS_KEY,
    LATEST_PASS,
    MAX_VERIFY_FAILS,
    QUEUE_EJECTION_INFRA_CAUSES,
    SAME_CHANGE_CARRIES,
    VERIFY_CAP_ATTEMPTS,
    IssueStatusConfig,
    PipelineConfig,
)
from babysit_util import is_json_object
from diff_risk import FLOOR_ROW_CLASSES, FloorRowError


def _file_at(
    owner: str, name: str, path: str, sha: str, *, probe: bool = True
) -> str | None:
    """The file's text at `sha`, or None when absent from a readable tree;
    with `probe` False, None on any 404."""
    status, payload = _gh._get(f"repos/{owner}/{name}/contents/{path}?ref={sha}")
    if status == 404 and not probe:
        return None
    if status == 404:
        root, _ = _gh._get(f"repos/{owner}/{name}/contents?ref={sha}")
        if root == 200:
            return None
        raise _types.PolicyReadError(
            f"{path} answered 404 and the repository contents at {sha} are not "
            "readable, so the file may exist but be hidden from this token"
        )
    if status != 200:
        raise _types.PolicyReadError(
            f"{path} at {sha} could not be read (status {status})"
        )
    try:
        if not (
            is_json_object(payload)
            and payload.get("type") == "file"
            and payload.get("encoding") == "base64"
        ):
            raise ValueError("response is not a base64 file payload")
        return base64.b64decode(str(payload.get("content") or "")).decode("utf-8")
    except (ValueError, binascii.Error) as exc:
        raise _types.PolicyReadError(f"{path} at {sha} is unreadable: {exc}") from exc


def _team_loop_merge(text: str) -> tuple[str | None, str | None]:
    """(`babysit_loop_merge` from the team YAML or None when it sets none,
    a note when the file cannot be trusted). A file the shared reader
    rejects, or an empty, non-scalar or unknown value, is a note."""
    path = repo_config.YAML_CONFIG_PATH
    values = _yaml._concern_values(text, [(_types.LOOP_MERGE_KEY, False)])
    if values is None:
        return None, f"{path}: the shared YAML reader rejects it"
    found = values[_types.LOOP_MERGE_KEY]
    if not found:
        if re.search(rf"^{_types.LOOP_MERGE_KEY}[ \t]*:", text, re.M):
            return None, f"{path}: {_types.LOOP_MERGE_KEY} is not a scalar value"
        return None, None
    if found[0] not in _types.LOOP_MERGE_RUNG:
        return (
            None,
            f"{path}: {_types.LOOP_MERGE_KEY} {found[0]!r} is not a known value",
        )
    return found[0], None


def _resolve_loop_merge(
    file_at: Callable[[str, str], str | None], base_sha: str, notes: list[str]
) -> str | None:
    """`babysit_loop_merge` from the team YAML at `base_sha`, or None (off)
    when it sets none. A YAML that is unreadable or untrustworthy yields None
    (off) with a note. The retired `.claude/source-control.md` is not read."""
    try:
        team_text = file_at(repo_config.YAML_CONFIG_PATH, base_sha)
    except _types.PolicyReadError as exc:
        notes.append(f"{repo_config.YAML_CONFIG_PATH} unreadable: {exc}")
        return None
    team, note = _team_loop_merge(team_text) if team_text is not None else (None, None)
    if note:
        notes.append(note)
        return None
    return team


RETIRED_C2_KEY = "merge.diff-check.c2-contradictions"


@dataclass
class _ConfigParser:
    text: str
    values: Mapping[str, list[str]]
    notes: list[str]

    def scalar(self, key: str) -> str | None:
        found = self.values[key]
        return found[0] if found else None

    def switch(self, key: str) -> bool:
        value = self.scalar(key)
        if value not in (None, "true", "false"):
            self.notes.append(f"{key} {value!r} is not true or false")
        return value not in (None, "false")

    def hold(self, key: str) -> bool:
        value = self.scalar(key)
        if value is not None and value not in _types._YAML_BOOLEANS:
            self.notes.append(f"{key} {value!r} is not true or false")
        return _types.hold_switch(key, value)

    def choice(self, key: str, allowed: tuple[str, ...], problem: str) -> str:
        value = self.scalar(key) or allowed[0]
        if value not in allowed:
            self.notes.append(f"{key} {value!r} {problem}")
            return allowed[0]
        return value

    def bounded(
        self, key: str, pattern: str, ceiling: int | None, problem: str
    ) -> str | None:
        value = self.scalar(key)
        if value is None or (
            re.fullmatch(pattern, value) and (ceiling is None or int(value) <= ceiling)
        ):
            return value
        self.notes.append(f"{key} {value!r} {problem}")
        return None

    def app_ids(self, key: str, consequence: str) -> tuple[int, ...]:
        ids = self.values[key]
        if all(re.fullmatch(r"[1-9][0-9]*", i) for i in ids):
            return tuple(int(i) for i in ids)
        self.notes.append(
            f"{key} {ids!r} holds an entry that is not an account id; {consequence}"
        )
        return ()

    @cached_property
    def rung_and_diff(self) -> tuple[str, str | None, str | None, Any]:
        """`merge.rung` with the diff-check counts and floor rows, read
        together: a count or floor row it cannot trust turns the rung off."""
        import babysit_merge_policy_config as _config

        rung = _config.rung_code(self.scalar("merge.rung")) or "off"
        if rung not in _types.RUNG_RANK:
            self.notes.append(
                f"merge.rung {rung!r} is not off, merge (C2) or merge-reviewed (C3)"
            )
            rung = "off"
        lines = self.scalar("merge.diff-check.max-changed-lines")
        if lines is not None and not re.fullmatch(r"[0-9]+", lines):
            self.notes.append(
                f"merge.diff-check.max-changed-lines {lines!r} is not a count"
            )
            rung, lines = "off", None
        files = self.scalar("merge.diff-check.max-changed-files")
        if files is not None and not re.fullmatch(r"[0-9]+", files):
            self.notes.append(
                f"merge.diff-check.max-changed-files {files!r} is not a count"
            )
            rung, files = "off", None
        try:
            floor_paths = _yaml.floor_paths_in(self.text)
        except FloorRowError as exc:
            self.notes.append(f"merge.diff-check.floor-paths: {exc}")
            rung, floor_paths = "off", ()
        return rung, lines, files, floor_paths

    @cached_property
    def verify_settings(self) -> tuple[str | None, str | None, str, tuple[str, ...]]:
        """The verify-loop settings, read together; a key named with no value
        reads as its strictest setting."""
        known: tuple[str, ...] = _models.QUEUE_EJECTION_INFRA_CAUSES
        infra_causes = known
        if _yaml._merge_names(self.text, "queue-ejection-infra-causes"):
            named = self.values["merge.queue-ejection-infra-causes"]
            infra_causes = tuple(c for c in named if c in known)
            if unknown := [c for c in named if c not in known]:
                self.notes.append(
                    f"merge.queue-ejection-infra-causes {unknown!r} is not among "
                    f"{list(known)!r}; those ejections count"
                )
        verify_fails = self.scalar("merge.max-verify-fails")
        if verify_fails is None and _yaml._merge_names(self.text, "max-verify-fails"):
            verify_fails = ""
        if verify_fails is not None and not re.fullmatch(r"[1-9][0-9]*", verify_fails):
            self.notes.append(
                f"merge.max-verify-fails {verify_fails!r} is not a count of 1 or more"
            )
            verify_fails = "1"
        cap_attempts = self.scalar("merge.verify-cap-attempts")
        if cap_attempts is None and _yaml._merge_names(
            self.text, "verify-cap-attempts"
        ):
            cap_attempts = ""
        if cap_attempts is not None and not re.fullmatch(
            r"0|[1-9][0-9]*", cap_attempts
        ):
            self.notes.append(
                f"merge.verify-cap-attempts {cap_attempts!r} is not a whole number"
            )
            cap_attempts = "0"
        supersede = self.scalar("merge.earlier-fail-supersede")
        if supersede is None:
            named_sup = _yaml._merge_names(self.text, "earlier-fail-supersede")
            supersede = "" if named_sup else LATEST_PASS
        if supersede not in EARLIER_FAIL_SUPERSEDE_MODES:
            self.notes.append(
                f"merge.earlier-fail-supersede {supersede!r} is not "
                f"{LATEST_PASS} or {SAME_CHANGE_CARRIES}; an earlier FAIL carries"
            )
            supersede = SAME_CHANGE_CARRIES
        return verify_fails, cap_attempts, supersede, infra_causes


Combine = Callable[[PipelineConfig, PipelineConfig], Any]


@dataclass(frozen=True)
class ConfigField:
    """One `PipelineConfig` field; its default is the dataclass's. `key` is
    the YAML key `read_config_at` asks the shared reader for (`many` for a
    list), None when the field reads no single key. `read` is its value from
    the parsed pipeline file, None for a field `read_config_at` sets itself.
    `combine` is its value in `stricter_config`, or, as text, why the base's
    value is kept (`BASE_KEPT_FIELDS`). `valid` says whether a saved value is
    one a read could produce (`_cached_config`)."""

    name: str
    valid: Callable[[Any], bool]
    combine: Combine | str
    read: Callable[[_ConfigParser], Any] | None = None
    key: str | None = None
    many: bool = False


_DEFAULTS: dict[str, Any] = {f.name: f.default for f in fields(PipelineConfig)}


def _scalar(key: str) -> Callable[[_ConfigParser], str | None]:
    return lambda parser: parser.scalar(key)


def _named(key: str) -> Callable[[_ConfigParser], str | None]:
    """`key`'s value, None when it is empty."""
    return lambda parser: parser.scalar(key) or None


def _listed(key: str) -> Callable[[_ConfigParser], tuple[str, ...]]:
    return lambda parser: tuple(parser.values[key])


def _constant(name: str) -> Any:
    """Resolve a named ceiling or choice constant from types or models."""
    if hasattr(_types, name):
        return getattr(_types, name)
    return getattr(_models, name)


def _bounded(
    name: str, key: str, pattern: str, ceiling: str | None, problem: str
) -> Callable[[_ConfigParser], Any]:
    """`key` as a whole number matching `pattern` and at most the named
    `ceiling` constant (`{top}` in `problem`), else the field's default."""

    def read(parser: _ConfigParser) -> Any:
        top: int | None = _constant(ceiling) if ceiling else None
        value = parser.bounded(key, pattern, top, problem.format(top=top))
        return _DEFAULTS[name] if value is None else int(value)

    return read


def _count_or(value: str | None, default: int) -> int:
    return default if value is None else int(value)


def _count_text(value: str | None) -> int | None:
    return int(value) if value else None


def _lane_prs(parser: _ConfigParser) -> str | None:
    lane_prs = parser.scalar("merge.lane-prs") or "native"
    if lane_prs not in _models.LANE_PRS_MODES:
        parser.notes.append(f"merge.lane-prs {lane_prs!r} is not native or gate")
        return None
    return lane_prs


def _issue_status(parser: _ConfigParser) -> IssueStatusConfig | None:
    issue_status: IssueStatusConfig | None = _yaml._issue_status_config(parser.text)
    if issue_status is not None and issue_status.error:
        parser.notes.append(f"{issue_status.error}; every linked issue is held")
    return issue_status


def _is_bool(value: Any) -> bool:
    return type(value) is bool


def _is_text_or_none(value: Any) -> bool:
    return value is None or isinstance(value, str)


def _is_name_or_none(value: Any) -> bool:
    return value is None or (isinstance(value, str) and bool(value))


def _items(value: Any) -> tuple[Any, ...] | None:
    """`value` when it is a tuple, else None."""
    return cast("tuple[Any, ...]", value) if isinstance(value, tuple) else None


def _is_texts(value: Any) -> bool:
    items = _items(value)
    return items is not None and all(isinstance(x, str) for x in items)


def _counts(least: int, ceiling: str | None = None) -> Callable[[Any], bool]:
    """A whole number from `least` to the named `ceiling` constant."""

    def valid(value: Any) -> bool:
        top: int | None = _constant(ceiling) if ceiling else None
        return type(value) is int and least <= value and (top is None or value <= top)

    return valid


def _or_none(valid: Callable[[Any], bool]) -> Callable[[Any], bool]:
    return lambda value: value is None or valid(value)


def _among(choices: str) -> Callable[[Any], bool]:
    """One of the named `choices` collection."""
    return lambda value: isinstance(value, str) and value in _constant(choices)


def _is_app_ids(value: Any) -> bool:
    items = _items(value)
    return items is not None and all(_counts(1)(i) for i in items)


def _is_infra_causes(value: Any) -> bool:
    return _is_texts(value) and set(value) <= set(QUEUE_EJECTION_INFRA_CAUSES)


def _is_floor_row(value: Any) -> bool:
    row = _items(value)
    return (
        row is not None
        and len(row) == 3
        and isinstance(row[0], str)
        and row[1] in FLOOR_ROW_CLASSES
        and type(row[2]) is bool
    )


def _is_floor_rows(value: Any) -> bool:
    rows = _items(value)
    return rows is not None and all(_is_floor_row(row) for row in rows)


def _is_issue_status(value: Any) -> bool:
    return value is None or isinstance(value, IssueStatusConfig)


def _either(name: str) -> Combine:
    return lambda base, main: getattr(base, name) or getattr(main, name)


def _least(name: str) -> Combine:
    return lambda base, main: min(getattr(base, name), getattr(main, name))


def _cap(name: str) -> Combine:
    def _combine(base: PipelineConfig, main: PipelineConfig) -> Any:
        import babysit_merge_policy_config as _config

        return _config._cap(getattr(base, name), getattr(main, name))

    return _combine


def _union(name: str) -> Combine:
    def _combine(base: PipelineConfig, main: PipelineConfig) -> Any:
        import babysit_merge_policy_config as _config

        return _config._union(getattr(base, name), getattr(main, name))

    return _combine


def _both(name: str) -> Combine:
    """The base's entries the default branch head also lists."""
    return lambda base, main: tuple(
        x for x in getattr(base, name) if x in getattr(main, name)
    )


def _agreed(name: str) -> Combine:
    """The base's value when both sides agree, else None."""
    return lambda base, main: (
        getattr(base, name) if getattr(base, name) == getattr(main, name) else None
    )


def _from_main(name: str) -> Combine:
    return lambda _base, main: getattr(main, name)


def _any_sets(name: str, strict: str, otherwise: str | None = None) -> Combine:
    """`strict` when either side sets it, else `otherwise`, or the base's
    value when `otherwise` is None."""
    return lambda base, main: (
        strict
        if strict in (getattr(base, name), getattr(main, name))
        else otherwise or getattr(base, name)
    )


def identity_keys(*configs: PipelineConfig) -> set[str]:
    """Each config's `merge.agent-identity`, compared case- and space-blind."""
    return {(c.agent_identity or "").strip().casefold() for c in configs}


def _combined_authority(base: PipelineConfig, main: PipelineConfig) -> str | None:
    """The base's authority while both sides enable the same one with the
    same identity, else `AUTHORITY_CONFLICT`, which switches the lane off."""
    if (
        _models.enabled_authority(base) == _models.enabled_authority(main)
        and len(identity_keys(base, main)) == 1
    ):
        return base.authority
    import babysit_merge_policy_config as _config

    return _config.AUTHORITY_CONFLICT


def _loop_rank(value: str | None) -> int:
    return _types.RUNG_RANK[_types.LOOP_MERGE_RUNG.get(value or "", "off")]


CONFIG_FIELDS: tuple[ConfigField, ...] = (
    ConfigField(
        "base_sha",
        lambda v: isinstance(v, str) and bool(_types.SHA_RE.fullmatch(v)),
        "names the commit the base config was read at",
    ),
    ConfigField(
        "loop_merge",
        lambda v: v is None or (isinstance(v, str) and v in _types.LOOP_MERGE_RUNG),
        lambda base, main: min(base.loop_merge, main.loop_merge, key=_loop_rank),
    ),
    ConfigField(
        "error",
        lambda v: v is None,
        "a default branch head parse error raises before this merge",
    ),
    ConfigField(
        "notes",
        _is_texts,
        lambda base, main: (
            base.notes + tuple(f"default branch head: {n}" for n in main.notes)
        ),
    ),
    ConfigField(
        "head_check_inputs",
        _is_texts,
        lambda base, main: tuple(
            p for p in main.check_inputs if p not in base.check_inputs
        ),
    ),
    ConfigField(
        "rung",
        _among("RUNG_RANK"),
        lambda base, main: min(base.rung, main.rung, key=_types.RUNG_RANK.__getitem__),
        lambda parser: parser.rung_and_diff[0],
        "merge.rung",
    ),
    ConfigField(
        "max_changed_lines",
        _or_none(_counts(0)),
        _cap("max_changed_lines"),
        lambda parser: _count_text(parser.rung_and_diff[1]),
        "merge.diff-check.max-changed-lines",
    ),
    ConfigField(
        "max_changed_files",
        _or_none(_counts(0)),
        _cap("max_changed_files"),
        lambda parser: _count_text(parser.rung_and_diff[2]),
        "merge.diff-check.max-changed-files",
    ),
    ConfigField(
        "floor_paths",
        _is_floor_rows,
        _union("floor_paths"),
        lambda parser: parser.rung_and_diff[3],
    ),
    ConfigField(
        "queue_ejection_infra_causes",
        _is_infra_causes,
        _both("queue_ejection_infra_causes"),
        lambda parser: parser.verify_settings[3],
        "merge.queue-ejection-infra-causes",
        many=True,
    ),
    ConfigField(
        "max_verify_fails",
        _counts(1),
        _least("max_verify_fails"),
        lambda parser: _count_or(parser.verify_settings[0], MAX_VERIFY_FAILS),
        "merge.max-verify-fails",
    ),
    ConfigField(
        "verify_cap_attempts",
        _counts(0),
        _least("verify_cap_attempts"),
        lambda parser: _count_or(parser.verify_settings[1], VERIFY_CAP_ATTEMPTS),
        "merge.verify-cap-attempts",
    ),
    ConfigField(
        "earlier_fail_supersede",
        lambda v: v in EARLIER_FAIL_SUPERSEDE_MODES,
        _any_sets("earlier_fail_supersede", SAME_CHANGE_CARRIES, LATEST_PASS),
        lambda parser: parser.verify_settings[2],
        "merge.earlier-fail-supersede",
    ),
    ConfigField(
        "max_in_flight",
        _counts(1, "MAX_IN_FLIGHT_CEILING"),
        _least("max_in_flight"),
        _bounded(
            "max_in_flight",
            "merge.max-in-flight",
            r"[1-9][0-9]*",
            "MAX_IN_FLIGHT_CEILING",
            "is not a count from 1 to {top}",
        ),
        "merge.max-in-flight",
    ),
    ConfigField(
        "max_queue_ejections",
        _counts(1, "MAX_QUEUE_EJECTIONS_LIMIT"),
        _least("max_queue_ejections"),
        _bounded(
            "max_queue_ejections",
            "merge.max-queue-ejections",
            r"[1-9][0-9]?",
            "MAX_QUEUE_EJECTIONS_LIMIT",
            "is not a count from 1 to {top}",
        ),
        "merge.max-queue-ejections",
    ),
    ConfigField(
        "risk_escalation_minutes",
        _counts(0),
        "timing only, so it tightens nothing",
        _bounded(
            "risk_escalation_minutes",
            "merge.risk-escalation-minutes",
            r"0|[1-9][0-9]*",
            None,
            "is not a whole number of minutes",
        ),
        "merge.risk-escalation-minutes",
    ),
    ConfigField(
        "adoption_idle_hours",
        _or_none(_counts(1, "MAX_ADOPTION_IDLE_HOURS")),
        _from_main("adoption_idle_hours"),
        _bounded(
            "adoption_idle_hours",
            "adoption.idle-hours",
            r"[1-9][0-9]{0,2}",
            "MAX_ADOPTION_IDLE_HOURS",
            "is not a whole number from 1 to {top}; nothing is adopted",
        ),
        "adoption.idle-hours",
    ),
    ConfigField(
        "quarantine_days",
        _counts(1, "MAX_QUARANTINE_DAYS"),
        "post-merge reads it per commit through `read_config_at`",
        _bounded(
            "quarantine_days",
            "merge.quarantine-days",
            r"[1-9][0-9]?",
            "MAX_QUARANTINE_DAYS",
            "is not a count from 1 to {top}",
        ),
        "merge.quarantine-days",
    ),
    ConfigField(
        "confirm_wait_minutes",
        _counts(0, "MAX_CONFIRM_WAIT_MINUTES"),
        "read from the head's config or `read_config_at`",
        _bounded(
            "confirm_wait_minutes",
            "red-main.confirm-wait-minutes",
            r"0|[1-9][0-9]?",
            "MAX_CONFIRM_WAIT_MINUTES",
            "is not a whole number from 0 to {top}",
        ),
        "red-main.confirm-wait-minutes",
    ),
    ConfigField(
        "lane_prs",
        _or_none(_among("LANE_PRS_MODES")),
        "post-merge reads it per commit through `read_config_at`",
        _lane_prs,
        "merge.lane-prs",
    ),
    ConfigField(
        "issue_status",
        _is_issue_status,
        lambda base, main: main.issue_status or base.issue_status,
        _issue_status,
    ),
    ConfigField(
        "report_only",
        _is_bool,
        _either("report_only"),
        lambda parser: parser.switch("merge.report-only"),
        "merge.report-only",
    ),
    ConfigField(
        "require_verifier_verdict",
        _is_bool,
        _either("require_verifier_verdict"),
        lambda parser: parser.switch("merge.require-verifier-verdict"),
        "merge.require-verifier-verdict",
    ),
    ConfigField(
        "dependabot_mode",
        _among("DEPENDABOT_MODES"),
        lambda base, main: min(
            base.dependabot_mode,
            main.dependabot_mode,
            key=_models.DEPENDABOT_MODES.index,
        ),
        lambda parser: parser.choice(
            "merge.dependabot.mode",
            _models.DEPENDABOT_MODES,
            "is not off, report or enforce",
        ),
        "merge.dependabot.mode",
    ),
    ConfigField(
        "dependabot_majors",
        _among("DEPENDABOT_MAJORS"),
        _any_sets("dependabot_majors", "hold"),
        lambda parser: parser.choice(
            "merge.dependabot.majors",
            _models.DEPENDABOT_MAJORS,
            "is not hold or review",
        ),
        "merge.dependabot.majors",
    ),
    ConfigField(
        "high_path_floor",
        _is_bool,
        _either("high_path_floor"),
        lambda parser: parser.hold("merge.diff-check.high-path-floor"),
        "merge.diff-check.high-path-floor",
    ),
    ConfigField(
        "path_holds",
        _is_bool,
        _either("path_holds"),
        lambda parser: parser.hold("merge.diff-check.path-holds"),
        "merge.diff-check.path-holds",
    ),
    ConfigField(
        "pin_hold",
        _is_bool,
        _either("pin_hold"),
        lambda parser: parser.hold("merge.pin-hold"),
        "merge.pin-hold",
    ),
    ConfigField(
        "vouch_provenance_hold",
        _is_bool,
        _either("vouch_provenance_hold"),
        lambda parser: parser.hold("merge.vouch-provenance-hold"),
        "merge.vouch-provenance-hold",
    ),
    ConfigField(
        "spec_from_body_apps",
        _is_app_ids,
        _from_main("spec_from_body_apps"),
        lambda parser: parser.app_ids(
            "adoption.spec-from-body-apps", "every App needs a closing issue"
        ),
        "adoption.spec-from-body-apps",
        many=True,
    ),
    ConfigField(
        "self_merging_apps",
        _is_app_ids,
        _from_main("self_merging_apps"),
        lambda parser: parser.app_ids(
            "adoption.self-merging-apps", "every App gets its reasons comment"
        ),
        "adoption.self-merging-apps",
        many=True,
    ),
    ConfigField(
        "synced_copy_apps",
        _is_app_ids,
        _both("synced_copy_apps"),
        lambda parser: parser.app_ids(
            "merge.synced-copy.apps", "no App's pull request skips pr-verify"
        ),
        "merge.synced-copy.apps",
        many=True,
    ),
    ConfigField(
        "authority",
        _is_text_or_none,
        _combined_authority,
        _scalar("merge.authority"),
        "merge.authority",
    ),
    ConfigField(
        "agent_identity",
        _is_text_or_none,
        "a mismatch raises or switches `authority` off instead",
        _scalar("merge.agent-identity"),
        "merge.agent-identity",
    ),
    ConfigField(
        "denied_paths",
        _is_texts,
        _union("denied_paths"),
        _listed("merge.diff-check.denied-paths"),
        "merge.diff-check.denied-paths",
        many=True,
    ),
    ConfigField(
        "check_inputs",
        _is_texts,
        "main's additions go to `head_check_inputs` instead",
        _listed("merge.check-inputs"),
        "merge.check-inputs",
        many=True,
    ),
    ConfigField(
        "issue_holds",
        _is_texts,
        _union("issue_holds"),
        _listed(ISSUE_HOLDS_KEY),
        ISSUE_HOLDS_KEY,
        many=True,
    ),
    ConfigField(
        "baseline_file",
        _is_name_or_none,
        _agreed("baseline_file"),
        _named("merge.baseline-file"),
        "merge.baseline-file",
    ),
    ConfigField(
        "synced_copy_branch",
        _is_name_or_none,
        _agreed("synced_copy_branch"),
        _named("merge.synced-copy.branch"),
        "merge.synced-copy.branch",
    ),
)
"""Every `PipelineConfig` field, in the order `read_config_at` reads them,
which is the order their notes appear in."""


_CONFIG_CONCERN_KEYS = (
    *((row.key, row.many) for row in CONFIG_FIELDS if row.key is not None),
    (RETIRED_C2_KEY, False),
)


def _default_file_reader(
    owner: str, name: str, base_sha: str
) -> Callable[[str, str], str | None]:
    root = next(_history._clones_holding(base_sha), None)
    checkout = _history._config_checkout(base_sha)

    def reader(path: str, sha: str) -> str | None:
        if root is not None:
            try:
                return _history._git_file_at(root, path, sha)
            except _types._SymlinkAt:
                pass
        if checkout is not None and sha == base_sha:
            try:
                return _history._git_file_at(checkout, path, sha)
            except _types.PolicyReadError:
                pass
        return _file_at(owner, name, path, sha)

    return reader


def read_config_at(
    repo: str,
    base_sha: str,
    file_at: Callable[[str, str], str | None] | None = None,
) -> PipelineConfig:
    """`merge:` from `docs/conventions/pr-pipeline.yaml` and `babysit_loop_merge`
    (`_resolve_loop_merge`: `docs/conventions/source-control.yaml`), all read
    at `base_sha` through
    `file_at(path, sha)` (text, or None when absent), by default a local clone
    holding `base_sha` (`_clones_holding`), else a checkout of `base_sha`
    (`_config_checkout`), else the contents API. A pipeline
    file the shared reader rejects is off; an absent one has no merge block
    (rung off, authority unset). Each field is its `CONFIG_FIELDS` row's read.
    Raises `PolicyReadError` when the pipeline file cannot be read.
    """
    owner, name = _gh._split_repo(repo)
    if not _types.SHA_RE.fullmatch(base_sha or ""):
        raise _types.PolicyReadError(
            f"base SHA is not a 40-hex commit id: {base_sha!r}"
        )
    if file_at is None:
        file_at = _default_file_reader(owner, name, base_sha)
    notes: list[str] = []
    loop_merge = _resolve_loop_merge(file_at, base_sha, notes)
    text = file_at(_types.CONFIG_PATH, base_sha)
    if text is None:
        return _models.PipelineConfig(base_sha, "off", None, None, None, (), loop_merge)
    values = _yaml._concern_values(text, list(_CONFIG_CONCERN_KEYS))
    if values is None:
        return _models.PipelineConfig(
            base_sha, "off", None, None, None, (), loop_merge, "config-parse-error"
        )
    parser = _ConfigParser(text, values, notes)
    if parser.scalar(RETIRED_C2_KEY) not in (None, "false"):
        notes.append(
            f"{RETIRED_C2_KEY} is retired and has no effect: no work class is read"
        )
    read = {row.name: row.read(parser) for row in CONFIG_FIELDS if row.read}
    return _models.PipelineConfig(
        base_sha=base_sha, loop_merge=loop_merge, notes=tuple(notes), **read
    )


__all__ = (
    "CONFIG_FIELDS",
    "_CONFIG_CONCERN_KEYS",
    "ConfigField",
    "_file_at",
    "_resolve_loop_merge",
    "_team_loop_merge",
    "identity_keys",
    "read_config_at",
)
