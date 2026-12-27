from __future__ import annotations

import base64
import binascii
import re
from collections.abc import Callable, Collection, Mapping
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
    QUEUE_EJECTION_INFRA_CAUSES,
    SAME_CHANGE_CARRIES,
    IssueStatusConfig,
    PipelineConfig,
)
from babysit_util import is_json_object
from diff_risk import AUTHOR_REVIEW_CLASSES, FLOOR_ROW_CLASSES, MAX_COUNT, FloorRowError


def _file_at(
    owner: str, name: str, path: str, sha: str, *, probe: bool = True
) -> str | None:
    status, payload = _gh.get(f"repos/{owner}/{name}/contents/{path}?ref={sha}")
    if status == 404 and not probe:
        return None
    if status == 404:
        root, _ = _gh.get(f"repos/{owner}/{name}/contents?ref={sha}")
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


def _or(names: Collection[str]) -> str:
    *others, last = sorted(names)
    return f"{', '.join(others)} or {last}" if others else last


_THEN_UPDATE = ", then update the pull request from that branch"


def _fix_note(found: str, fix: str, path: str, not_a_fix: str) -> str:
    return repo_config.fix_text(found, fix, not_a_fix, path, _THEN_UPDATE)


def _unread_note(key: str, path: str, error: str) -> str:
    return (
        f"{key} in {path} could not be read: {error}. To fix it, clear that error "
        "and run the gate again. Not a fix: removing the setting."
    )


def _team_loop_merge(
    text: str, path: str = repo_config.YAML_CONFIG_PATHS[0]
) -> tuple[str | None, str | None]:
    key = _types.LOOP_MERGE_KEY
    read = [(key, False)]
    values = _yaml._concern_values(text, read)
    if values is None:
        return None, repo_config.subset_text(
            _yaml.yaml_refusal(text, read),
            f", so {key} is off",
            f"removing {key}",
            _THEN_UPDATE,
            path=path,
        )
    found = values[key]
    if found and found[0] in _types.LOOP_MERGE_RUNG:
        return found[0], None
    if not found and not repo_config.yaml_writes(text, key):
        return None, None
    problem = f"{found[0]!r} is not a known value" if found else "is not a single value"
    return None, _fix_note(
        f"{key} {problem}, so it is off",
        f"write {_or(_types.LOOP_MERGE_RUNG)} for {key}",
        path,
        "removing the setting, or a value picked to pass one change",
    )


def _resolve_loop_merge(
    file_at: Callable[[str, str], str | None], base_sha: str, notes: list[str]
) -> str | None:
    team_text: str | None = None
    team_path = repo_config.YAML_CONFIG_PATHS[0]
    for path in repo_config.YAML_CONFIG_PATHS:
        try:
            team_text = file_at(path, base_sha)
        except _types.PolicyReadError as exc:
            notes.append(_unread_note(_types.LOOP_MERGE_KEY, path, str(exc)))
            return None
        if team_text is not None:
            team_path = path
            break
    team, note = (
        (None, None)
        if team_text is None
        else _team_loop_merge(team_text, path=team_path)
    )
    if note:
        notes.append(note)
        return None
    return team


RETIRED_C2_KEY = "merge.diff-check.c2-contradictions"


AUTHORITY_CONFLICT = "base-and-default-branch-differ"


def rung_code(value: str | None) -> str | None:
    return _types.RUNG_NAMES.get(value or "", value)


@dataclass
class _ConfigParser:
    text: str
    values: Mapping[str, list[str]]
    notes: list[str]
    config_path: str = _types.CONFIG_PATHS[0]

    def scalar(self, key: str) -> str | None:
        found = self.values[key]
        return found[0] if found else None

    def named_scalar(self, key: str) -> str | None:
        value = self.scalar(key)
        if value is None and _yaml._merge_names(self.text, key.removeprefix("merge.")):
            return ""
        return value

    def note(self, key: str, found: str, fix: str, not_a_fix: str) -> None:
        self.notes.append(
            _fix_note(
                f"{key} {found}",
                f"{fix} {key}",
                self.config_path,
                f"removing the setting, or {not_a_fix} to pass one change",
            )
        )

    def note_number(self, key: str, value: str, problem: str) -> None:
        self.note(
            key,
            f"{value!r} {problem}",
            "write such a number, in digits with no leading zero, for",
            "a number raised",
        )

    def note_choice(self, key: str, value: str, problem: str) -> None:
        self.note(
            key,
            f"{value!r} {problem}",
            "write one of those values for",
            "a value picked",
        )

    def switch(self, key: str) -> bool:
        value = self.scalar(key)
        if value not in (None, "true", "false"):
            self.note_choice(key, value, "is not true or false")
        return value not in (None, "false")

    def hold(self, key: str) -> bool:
        value = self.scalar(key)
        if value is not None and value not in _types._YAML_BOOLEANS:
            self.note_choice(key, value, "is not true or false")
        return _types.hold_switch(key, value)

    def choice(self, key: str, allowed: tuple[str, ...], problem: str) -> str:
        value = self.scalar(key) or allowed[0]
        if value not in allowed:
            self.note_choice(key, value, problem)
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
        self.note_number(key, value, problem)
        return None

    def changed_limit(self, key: str) -> str | None:
        problem = f"is not a whole number from 1 to {MAX_COUNT}"
        value = self.bounded(key, r"[0-9]+", None, problem)
        if value is not None and not 1 <= int(value) <= MAX_COUNT:
            self.note_number(key, value, problem)
        return value

    def app_ids(self, key: str, consequence: str) -> tuple[int, ...]:
        ids = self.values[key]
        if all(re.fullmatch(r"[1-9][0-9]*", i) for i in ids):
            return tuple(int(i) for i in ids)
        self.note(
            key,
            f"{ids!r} holds an entry that is not an account id, so {consequence}",
            "list only account ids, as `gh api 'users/<app>[bot]' --jq .id` prints "
            "them, for",
            "an id added",
        )
        return ()

    @cached_property
    def rung_and_diff(self) -> tuple[str, str | None, str | None, Any]:
        rung = rung_code(self.scalar("merge.rung")) or "off"
        if rung not in _types.RUNG_RANK:
            self.note_choice("merge.rung", rung, "is not off, merge or merge-reviewed")
            rung = "off"
        count_keys = (
            "merge.diff-check.max-changed-lines",
            "merge.diff-check.max-changed-files",
        )
        lines, files = (self.changed_limit(key) for key in count_keys)
        if any(
            count is None and self.scalar(key) is not None
            for key, count in zip(count_keys, (lines, files), strict=True)
        ):
            rung = "off"
        try:
            floor_paths = _yaml.floor_paths_in(self.text)
        except FloorRowError as exc:
            self.note(
                _types.FLOOR_PATHS_KEY,
                f"cannot be read ({exc}), so merge.rung is off",
                f"give each row only a glob, a class ({_or(FLOOR_ROW_CLASSES)}) and, "
                f"with class {_or(AUTHOR_REVIEW_CLASSES)}, author-lift (true or "
                "false), for",
                "a row dropped or loosened",
            )
            rung, floor_paths = "off", ()
        return rung, lines, files, floor_paths


Combine = Callable[[PipelineConfig, PipelineConfig], Any]


@dataclass(frozen=True)
class ConfigField:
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
    return lambda parser: parser.scalar(key) or None


def _listed(key: str) -> Callable[[_ConfigParser], tuple[str, ...]]:
    return lambda parser: tuple(parser.values[key])


def _bounded(
    name: str, key: str, pattern: str, ceiling: int | None, problem: str
) -> Callable[[_ConfigParser], Any]:
    problem = problem.format(top=ceiling)

    def read(parser: _ConfigParser) -> Any:
        value = parser.bounded(key, pattern, ceiling, problem)
        return _DEFAULTS[name] if value is None else int(value)

    return read


def _strict_count(
    name: str, key: str, pattern: str, strictest: int, problem: str
) -> Callable[[_ConfigParser], int]:
    def read(parser: _ConfigParser) -> int:
        value = parser.named_scalar(key)
        if value is None:
            return _DEFAULTS[name]
        if re.fullmatch(pattern, value):
            return int(value)
        parser.note_number(key, value, problem)
        return strictest

    return read


def _infra_causes(parser: _ConfigParser) -> tuple[str, ...]:
    known: tuple[str, ...] = QUEUE_EJECTION_INFRA_CAUSES
    if not _yaml._merge_names(parser.text, "queue-ejection-infra-causes"):
        return known
    named = parser.values["merge.queue-ejection-infra-causes"]
    if unknown := [c for c in named if c not in known]:
        parser.note(
            "merge.queue-ejection-infra-causes",
            f"{unknown!r} is not among {list(known)!r}, so those ejections count",
            "keep only names from that list for",
            "a cause added",
        )
    return tuple(c for c in named if c in known)


def _supersede(parser: _ConfigParser) -> str:
    supersede = parser.named_scalar("merge.earlier-fail-supersede")
    if supersede is None:
        return LATEST_PASS
    if supersede not in EARLIER_FAIL_SUPERSEDE_MODES:
        parser.note_choice(
            "merge.earlier-fail-supersede",
            supersede,
            f"is not {LATEST_PASS} or {SAME_CHANGE_CARRIES}, so an earlier FAIL "
            "carries",
        )
        return SAME_CHANGE_CARRIES
    return supersede


def _count_text(value: str | None) -> int | None:
    return int(value) if value else None


def _lane_prs(parser: _ConfigParser) -> str | None:
    lane_prs = parser.scalar("merge.lane-prs") or "native"
    if lane_prs not in _models.LANE_PRS_MODES:
        parser.note_choice("merge.lane-prs", lane_prs, "is not native or gate")
        return None
    return lane_prs


def _issue_status(parser: _ConfigParser) -> IssueStatusConfig | None:
    issue_status: IssueStatusConfig | None = _yaml._issue_status_config(parser.text)
    if issue_status is not None and issue_status.error:
        key = _models.ISSUE_STATUS_KEY
        invalid = issue_status.error.removeprefix(f"{key}: ")
        if invalid == issue_status.error:
            parser.notes.append(
                _unread_note(
                    key, parser.config_path, f"{invalid}, so every linked issue is held"
                )
            )
        else:
            parser.note(
                key,
                f"is not valid ({invalid}), so every linked issue is held",
                "correct that part (options gives each option id its own state, order "
                "lists each of those states once, and labels, hold-states and "
                "ready-state name no other state) of",
                "dropping a hold state that the project field still has,",
            )
    return issue_status


def _is_bool(value: Any) -> bool:
    return type(value) is bool


def _is_text_or_none(value: Any) -> bool:
    return value is None or isinstance(value, str)


def _is_name_or_none(value: Any) -> bool:
    return value is None or (isinstance(value, str) and bool(value))


def _items(value: Any) -> tuple[Any, ...] | None:
    return cast("tuple[Any, ...]", value) if isinstance(value, tuple) else None


def _is_texts(value: Any) -> bool:
    items = _items(value)
    return items is not None and all(isinstance(x, str) for x in items)


def _counts(least: int, ceiling: int | None = None) -> Callable[[Any], bool]:
    return lambda value: (
        type(value) is int and least <= value and (ceiling is None or value <= ceiling)
    )


def _or_none(valid: Callable[[Any], bool]) -> Callable[[Any], bool]:
    return lambda value: value is None or valid(value)


def _among(choices: Collection[str]) -> Callable[[Any], bool]:
    return lambda value: isinstance(value, str) and value in choices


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


def _cap(a: int | None, b: int | None) -> int | None:
    return b if a is None else a if b is None else min(a, b)


def _union(a: tuple[Any, ...], b: tuple[Any, ...]) -> tuple[Any, ...]:
    return a + tuple(x for x in b if x not in a)


def _smaller_cap(name: str) -> Combine:
    return lambda base, main: _cap(getattr(base, name), getattr(main, name))


def _joined(name: str) -> Combine:
    return lambda base, main: _union(getattr(base, name), getattr(main, name))


def _both(name: str) -> Combine:
    return lambda base, main: tuple(
        x for x in getattr(base, name) if x in getattr(main, name)
    )


def _agreed(name: str) -> Combine:
    return lambda base, main: (
        getattr(base, name) if getattr(base, name) == getattr(main, name) else None
    )


def _from_main(name: str) -> Combine:
    return lambda _base, main: getattr(main, name)


def _any_sets(name: str, strict: str, otherwise: str | None = None) -> Combine:
    return lambda base, main: (
        strict
        if strict in (getattr(base, name), getattr(main, name))
        else otherwise or getattr(base, name)
    )


def identity_keys(*configs: PipelineConfig) -> set[str]:
    return {(c.agent_identity or "").strip().casefold() for c in configs}


def _combined_authority(base: PipelineConfig, main: PipelineConfig) -> str | None:
    if (
        _models.enabled_authority(base) == _models.enabled_authority(main)
        and len(identity_keys(base, main)) == 1
    ):
        return base.authority
    return AUTHORITY_CONFLICT


def _loop_rank(value: str | None) -> int:
    return _types.RUNG_RANK[_types.LOOP_MERGE_RUNG.get(value or "", "off")]


def _switch_field(name: str, key: str) -> ConfigField:
    return ConfigField(
        name, _is_bool, _either(name), lambda parser: parser.switch(key), key
    )


def _hold_field(name: str, key: str) -> ConfigField:
    return ConfigField(
        name, _is_bool, _either(name), lambda parser: parser.hold(key), key
    )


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
        _among(_types.RUNG_RANK),
        lambda base, main: min(base.rung, main.rung, key=_types.RUNG_RANK.__getitem__),
        lambda parser: parser.rung_and_diff[0],
        "merge.rung",
    ),
    ConfigField(
        "max_changed_lines",
        _or_none(_counts(0)),
        _smaller_cap("max_changed_lines"),
        lambda parser: _count_text(parser.rung_and_diff[1]),
        "merge.diff-check.max-changed-lines",
    ),
    ConfigField(
        "max_changed_files",
        _or_none(_counts(0)),
        _smaller_cap("max_changed_files"),
        lambda parser: _count_text(parser.rung_and_diff[2]),
        "merge.diff-check.max-changed-files",
    ),
    ConfigField(
        "floor_paths",
        _is_floor_rows,
        _joined("floor_paths"),
        lambda parser: parser.rung_and_diff[3],
    ),
    ConfigField(
        "queue_ejection_infra_causes",
        _is_infra_causes,
        _both("queue_ejection_infra_causes"),
        _infra_causes,
        "merge.queue-ejection-infra-causes",
        many=True,
    ),
    ConfigField(
        "max_verify_fails",
        _counts(1),
        _least("max_verify_fails"),
        _strict_count(
            "max_verify_fails",
            "merge.max-verify-fails",
            r"[1-9][0-9]*",
            1,
            "is not a whole number of 1 or more",
        ),
        "merge.max-verify-fails",
    ),
    ConfigField(
        "verify_cap_attempts",
        _counts(0),
        _least("verify_cap_attempts"),
        _strict_count(
            "verify_cap_attempts",
            "merge.verify-cap-attempts",
            r"0|[1-9][0-9]*",
            0,
            "is not a whole number of 0 or more",
        ),
        "merge.verify-cap-attempts",
    ),
    ConfigField(
        "earlier_fail_supersede",
        lambda v: v in EARLIER_FAIL_SUPERSEDE_MODES,
        _any_sets("earlier_fail_supersede", SAME_CHANGE_CARRIES, LATEST_PASS),
        _supersede,
        "merge.earlier-fail-supersede",
    ),
    ConfigField(
        "max_in_flight",
        _counts(1, _types.MAX_IN_FLIGHT_CEILING),
        _least("max_in_flight"),
        _bounded(
            "max_in_flight",
            "merge.max-in-flight",
            r"[1-9][0-9]*",
            _types.MAX_IN_FLIGHT_CEILING,
            "is not a whole number from 1 to {top}",
        ),
        "merge.max-in-flight",
    ),
    ConfigField(
        "max_queue_ejections",
        _counts(1, _models.MAX_QUEUE_EJECTIONS_LIMIT),
        _least("max_queue_ejections"),
        _bounded(
            "max_queue_ejections",
            "merge.max-queue-ejections",
            r"[1-9][0-9]?",
            _models.MAX_QUEUE_EJECTIONS_LIMIT,
            "is not a whole number from 1 to {top}",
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
            "is not a whole number of 0 or more",
        ),
        "merge.risk-escalation-minutes",
    ),
    ConfigField(
        "adoption_idle_hours",
        _or_none(_counts(1, _types.MAX_ADOPTION_IDLE_HOURS)),
        _from_main("adoption_idle_hours"),
        _bounded(
            "adoption_idle_hours",
            "adoption.idle-hours",
            r"[1-9][0-9]{0,2}",
            _types.MAX_ADOPTION_IDLE_HOURS,
            "is not a whole number from 1 to {top}; nothing is adopted",
        ),
        "adoption.idle-hours",
    ),
    ConfigField(
        "quarantine_days",
        _counts(1, _models.MAX_QUARANTINE_DAYS),
        "post-merge reads it per commit through `read_config_at`",
        _bounded(
            "quarantine_days",
            "merge.quarantine-days",
            r"[1-9][0-9]?",
            _models.MAX_QUARANTINE_DAYS,
            "is not a whole number from 1 to {top}",
        ),
        "merge.quarantine-days",
    ),
    ConfigField(
        "confirm_wait_minutes",
        _counts(0, _models.MAX_CONFIRM_WAIT_MINUTES),
        "read from the head's config or `read_config_at`",
        _bounded(
            "confirm_wait_minutes",
            "red-main.confirm-wait-minutes",
            r"0|[1-9][0-9]?",
            _models.MAX_CONFIRM_WAIT_MINUTES,
            "is not a whole number from 0 to {top}",
        ),
        "red-main.confirm-wait-minutes",
    ),
    ConfigField(
        "lane_prs",
        _or_none(_among(_models.LANE_PRS_MODES)),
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
    _switch_field("report_only", "merge.report-only"),
    _switch_field("require_verifier_verdict", "merge.require-verifier-verdict"),
    ConfigField(
        "dependabot_mode",
        _among(_models.DEPENDABOT_MODES),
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
        _among(_models.DEPENDABOT_MAJORS),
        _any_sets("dependabot_majors", "hold"),
        lambda parser: parser.choice(
            "merge.dependabot.majors",
            _models.DEPENDABOT_MAJORS,
            "is not hold or review",
        ),
        "merge.dependabot.majors",
    ),
    _hold_field("high_path_floor", "merge.diff-check.high-path-floor"),
    _hold_field("path_holds", "merge.diff-check.path-holds"),
    _hold_field("pin_hold", "merge.pin-hold"),
    _hold_field("vouch_provenance_hold", "merge.vouch-provenance-hold"),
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
        _joined("denied_paths"),
        _listed("merge.diff-check.denied-paths"),
        "merge.diff-check.denied-paths",
        many=True,
    ),
    ConfigField(
        "carry_refuses",
        _is_texts,
        _joined("carry_refuses"),
        _listed("merge.diff-check.carry-refuses"),
        "merge.diff-check.carry-refuses",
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
        _joined("issue_holds"),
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
    owner, name = _gh.split_repo(repo)
    if not _types.SHA_RE.fullmatch(base_sha or ""):
        raise _types.PolicyReadError(
            f"base SHA is not a 40-hex commit id: {base_sha!r}"
        )
    if file_at is None:
        file_at = _default_file_reader(owner, name, base_sha)
    notes: list[str] = []
    loop_merge = _resolve_loop_merge(file_at, base_sha, notes)
    text: str | None = None
    read_path = _types.CONFIG_PATHS[0]
    for config_path in _types.CONFIG_PATHS:
        text = file_at(config_path, base_sha)
        if text is not None:
            read_path = config_path
            break
    if text is None:
        return _models.PipelineConfig(base_sha, "off", None, None, None, (), loop_merge)
    values = _yaml._concern_values(text, list(_CONFIG_CONCERN_KEYS))
    if values is None:
        refused = repo_config.subset_text(
            _yaml.yaml_refusal(text, list(_CONFIG_CONCERN_KEYS)),
            then=_THEN_UPDATE,
            path=read_path,
        )
        error = f"{_types.CONFIG_PARSE_ERROR}: {refused}"
        return _models.PipelineConfig(
            base_sha, "off", None, None, None, (), loop_merge, error
        )
    parser = _ConfigParser(text, values, notes, read_path)
    if parser.scalar(RETIRED_C2_KEY) not in (None, "false"):
        notes.append(
            _fix_note(
                f"{RETIRED_C2_KEY} is retired and has no effect: no work class is read",
                f"delete {RETIRED_C2_KEY}",
                read_path,
                "setting it to false, which only hides this note",
            )
        )
    read = {row.name: row.read(parser) for row in CONFIG_FIELDS if row.read}
    return _models.PipelineConfig(
        base_sha=base_sha, loop_merge=loop_merge, notes=tuple(notes), **read
    )


__all__ = (
    "AUTHORITY_CONFLICT",
    "CONFIG_FIELDS",
    "_CONFIG_CONCERN_KEYS",
    "ConfigField",
    "_cap",
    "_file_at",
    "_resolve_loop_merge",
    "_team_loop_merge",
    "_union",
    "identity_keys",
    "read_config_at",
    "rung_code",
)
