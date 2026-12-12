"""Repository pipeline config parsing and resolution at a commit SHA."""

from __future__ import annotations

import base64
import binascii
import importlib
import re
import sys
from collections.abc import Callable, Mapping
from dataclasses import dataclass
from types import ModuleType
from typing import Any

from babysit_merge_policy_models import PipelineConfig


def _p() -> ModuleType:
    return sys.modules.get("babysit_merge_policy") or importlib.import_module(
        "babysit_merge_policy"
    )


def _file_at(
    owner: str, name: str, path: str, sha: str, *, probe: bool = True
) -> str | None:
    """The file's text at `sha`, or None when absent from a readable tree;
    with `probe` False, None on any 404."""
    status, payload = _p()._get(f"repos/{owner}/{name}/contents/{path}?ref={sha}")
    if status == 404 and not probe:
        return None
    if status == 404:
        root, _ = _p()._get(f"repos/{owner}/{name}/contents?ref={sha}")
        if root == 200:
            return None
        raise _p().PolicyReadError(
            f"{path} answered 404 and the repository contents at {sha} are not "
            "readable, so the file may exist but be hidden from this token"
        )
    if status != 200:
        raise _p().PolicyReadError(
            f"{path} at {sha} could not be read (status {status})"
        )
    try:
        if not (
            _p().is_json_object(payload)
            and payload.get("type") == "file"
            and payload.get("encoding") == "base64"
        ):
            raise ValueError("response is not a base64 file payload")
        return base64.b64decode(str(payload.get("content") or "")).decode("utf-8")
    except (ValueError, binascii.Error) as exc:
        raise _p().PolicyReadError(f"{path} at {sha} is unreadable: {exc}") from exc


def _team_loop_merge(text: str) -> tuple[str | None, str | None]:
    """(`babysit_loop_merge` from the team YAML or None when it sets none,
    a note when the file cannot be trusted). A file the shared reader
    rejects, or an empty, non-scalar or unknown value, is a note."""
    path = _p().repo_config.YAML_CONFIG_PATH
    values = _p()._concern_values(text, [(_p().LOOP_MERGE_KEY, False)])
    if values is None:
        return None, f"{path}: the shared YAML reader rejects it"
    found = values[_p().LOOP_MERGE_KEY]
    if not found:
        if re.search(rf"^{_p().LOOP_MERGE_KEY}[ \t]*:", text, re.M):
            return None, f"{path}: {_p().LOOP_MERGE_KEY} is not a scalar value"
        return None, None
    if found[0] not in _p().LOOP_MERGE_RUNG:
        return None, f"{path}: {_p().LOOP_MERGE_KEY} {found[0]!r} is not a known value"
    return found[0], None


def _resolve_loop_merge(
    file_at: Callable[[str, str], str | None], base_sha: str, notes: list[str]
) -> str | None:
    """`babysit_loop_merge` from the team YAML at `base_sha`, or None (off)
    when it sets none. A YAML that is unreadable or untrustworthy yields None
    (off) with a note. The retired `.claude/source-control.md` is not read."""
    try:
        team_text = file_at(_p().repo_config.YAML_CONFIG_PATH, base_sha)
    except _p().PolicyReadError as exc:
        notes.append(f"{_p().repo_config.YAML_CONFIG_PATH} unreadable: {exc}")
        return None
    team, note = (
        _p()._team_loop_merge(team_text) if team_text is not None else (None, None)
    )
    if note:
        notes.append(note)
        return None
    return team


_CONFIG_CONCERN_KEYS = (
    ("merge.rung", False),
    ("merge.authority", False),
    ("merge.agent-identity", False),
    ("merge.diff-check.max-changed-lines", False),
    ("merge.diff-check.max-changed-files", False),
    ("merge.diff-check.high-path-floor", False),
    ("merge.diff-check.path-holds", False),
    ("merge.pin-hold", False),
    ("merge.vouch-provenance-hold", False),
    ("merge.diff-check.c2-contradictions", False),
    ("merge.diff-check.denied-paths", True),
    ("merge.report-only", False),
    ("merge.require-verifier-verdict", False),
    ("merge.dependabot.mode", False),
    ("merge.dependabot.majors", False),
    ("merge.max-in-flight", False),
    ("merge.max-queue-ejections", False),
    ("merge.queue-ejection-infra-causes", True),
    ("merge.risk-escalation-minutes", False),
    ("merge.max-verify-fails", False),
    ("merge.verify-cap-attempts", False),
    ("merge.earlier-fail-supersede", False),
    ("merge.check-inputs", True),
    ("adoption.idle-hours", False),
    ("adoption.spec-from-body-apps", True),
    ("adoption.self-merging-apps", True),
    ("merge.quarantine-days", False),
    ("red-main.confirm-wait-minutes", False),
    ("merge.lane-prs", False),
    ("merge.baseline-file", False),
    ("merge.synced-copy.apps", True),
    ("merge.synced-copy.branch", False),
)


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
        if value is not None and value not in _p()._YAML_BOOLEANS:
            self.notes.append(f"{key} {value!r} is not true or false")
        return _p().hold_switch(key, value)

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


def _default_file_reader(
    owner: str, name: str, base_sha: str
) -> Callable[[str, str], str | None]:
    root = next(_p()._clones_holding(base_sha), None)
    checkout = _p()._config_checkout(base_sha)

    def reader(path: str, sha: str) -> str | None:
        if root is not None:
            try:
                return _p()._git_file_at(root, path, sha)
            except _p()._SymlinkAt:
                pass
        if checkout is not None and sha == base_sha:
            try:
                return _p()._git_file_at(checkout, path, sha)
            except _p().PolicyReadError:
                pass
        return _p()._file_at(owner, name, path, sha)

    return reader


def _parse_rung_and_diff(
    parser: _ConfigParser,
) -> tuple[str, str | None, str | None, Any]:
    rung = _p().rung_code(parser.scalar("merge.rung")) or "off"
    if rung not in _p().RUNG_RANK:
        parser.notes.append(
            f"merge.rung {rung!r} is not off, merge (C2) or merge-reviewed (C3)"
        )
        rung = "off"
    lines = parser.scalar("merge.diff-check.max-changed-lines")
    if lines is not None and not re.fullmatch(r"[0-9]+", lines):
        parser.notes.append(
            f"merge.diff-check.max-changed-lines {lines!r} is not a count"
        )
        rung, lines = "off", None
    files = parser.scalar("merge.diff-check.max-changed-files")
    if files is not None and not re.fullmatch(r"[0-9]+", files):
        parser.notes.append(
            f"merge.diff-check.max-changed-files {files!r} is not a count"
        )
        rung, files = "off", None
    try:
        floor_paths = _p().floor_paths_in(parser.text)
    except _p().FloorRowError as exc:
        parser.notes.append(f"merge.diff-check.floor-paths: {exc}")
        rung, floor_paths = "off", ()
    return rung, lines, files, floor_paths


def _parse_verify_settings(
    parser: _ConfigParser,
) -> tuple[str | None, str | None, str, tuple[str, ...]]:
    infra_causes = _p().QUEUE_EJECTION_INFRA_CAUSES
    if _p()._merge_names(parser.text, "queue-ejection-infra-causes"):
        named = parser.values["merge.queue-ejection-infra-causes"]
        infra_causes = tuple(c for c in named if c in _p().QUEUE_EJECTION_INFRA_CAUSES)
        if unknown := [c for c in named if c not in _p().QUEUE_EJECTION_INFRA_CAUSES]:
            parser.notes.append(
                f"merge.queue-ejection-infra-causes {unknown!r} is not among "
                f"{list(_p().QUEUE_EJECTION_INFRA_CAUSES)!r}; those ejections count"
            )
    verify_fails = parser.scalar("merge.max-verify-fails")
    if verify_fails is None and _p()._merge_names(parser.text, "max-verify-fails"):
        verify_fails = ""
    if verify_fails is not None and not re.fullmatch(r"[1-9][0-9]*", verify_fails):
        parser.notes.append(
            f"merge.max-verify-fails {verify_fails!r} is not a count of 1 or more"
        )
        verify_fails = "1"
    cap_attempts = parser.scalar("merge.verify-cap-attempts")
    if cap_attempts is None and _p()._merge_names(parser.text, "verify-cap-attempts"):
        cap_attempts = ""
    if cap_attempts is not None and not re.fullmatch(r"0|[1-9][0-9]*", cap_attempts):
        parser.notes.append(
            f"merge.verify-cap-attempts {cap_attempts!r} is not a whole number"
        )
        cap_attempts = "0"
    supersede = parser.scalar("merge.earlier-fail-supersede")
    if supersede is None:
        named_sup = _p()._merge_names(parser.text, "earlier-fail-supersede")
        supersede = "" if named_sup else _p().LATEST_PASS
    if supersede not in _p().EARLIER_FAIL_SUPERSEDE_MODES:
        parser.notes.append(
            f"merge.earlier-fail-supersede {supersede!r} is not "
            f"{_p().LATEST_PASS} or {_p().SAME_CHANGE_CARRIES}; an earlier FAIL carries"
        )
        supersede = _p().SAME_CHANGE_CARRIES
    return verify_fails, cap_attempts, supersede, infra_causes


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
    (rung off, authority unset). Raises `PolicyReadError` when the pipeline
    file cannot be read.
    """
    owner, name = _p()._split_repo(repo)
    if not _p().SHA_RE.fullmatch(base_sha or ""):
        raise _p().PolicyReadError(f"base SHA is not a 40-hex commit id: {base_sha!r}")
    if file_at is None:
        file_at = _default_file_reader(owner, name, base_sha)
    notes: list[str] = []
    loop_merge = _p()._resolve_loop_merge(file_at, base_sha, notes)
    text = file_at(_p().CONFIG_PATH, base_sha)
    if text is None:
        return _p().PipelineConfig(base_sha, "off", None, None, None, (), loop_merge)
    values = _p()._concern_values(
        text, [*_CONFIG_CONCERN_KEYS, (_p().ISSUE_HOLDS_KEY, True)]
    )
    if values is None:
        return _p().PipelineConfig(
            base_sha, "off", None, None, None, (), loop_merge, "config-parse-error"
        )
    parser = _ConfigParser(text, values, notes)
    rung, lines, files, floor_paths = _parse_rung_and_diff(parser)
    if parser.scalar("merge.diff-check.c2-contradictions") not in (None, "false"):
        notes.append(
            "merge.diff-check.c2-contradictions is retired and has no effect:"
            " no work class is read"
        )
    verify_fails, cap_attempts, supersede, infra_causes = _parse_verify_settings(parser)
    in_flight_cap = parser.bounded(
        "merge.max-in-flight",
        r"[1-9][0-9]*",
        _p().MAX_IN_FLIGHT_CEILING,
        f"is not a count from 1 to {_p().MAX_IN_FLIGHT_CEILING}",
    )
    ejections = parser.bounded(
        "merge.max-queue-ejections",
        r"[1-9][0-9]?",
        _p().MAX_QUEUE_EJECTIONS_LIMIT,
        f"is not a count from 1 to {_p().MAX_QUEUE_EJECTIONS_LIMIT}",
    )
    escalation_minutes = parser.bounded(
        "merge.risk-escalation-minutes",
        r"0|[1-9][0-9]*",
        None,
        "is not a whole number of minutes",
    )
    idle_hours = parser.bounded(
        "adoption.idle-hours",
        r"[1-9][0-9]{0,2}",
        _p().MAX_ADOPTION_IDLE_HOURS,
        f"is not a whole number from 1 to {_p().MAX_ADOPTION_IDLE_HOURS}; "
        "nothing is adopted",
    )
    quarantine_days = parser.bounded(
        "merge.quarantine-days",
        r"[1-9][0-9]?",
        _p().MAX_QUARANTINE_DAYS,
        f"is not a count from 1 to {_p().MAX_QUARANTINE_DAYS}",
    )
    confirm_wait = parser.bounded(
        "red-main.confirm-wait-minutes",
        r"0|[1-9][0-9]?",
        _p().MAX_CONFIRM_WAIT_MINUTES,
        f"is not a whole number from 0 to {_p().MAX_CONFIRM_WAIT_MINUTES}",
    )
    lane_prs: str | None = parser.scalar("merge.lane-prs") or "native"
    if lane_prs not in _p().LANE_PRS_MODES:
        notes.append(f"merge.lane-prs {lane_prs!r} is not native or gate")
        lane_prs = None
    issue_status = _p()._issue_status_config(text)
    if issue_status is not None and issue_status.error:
        notes.append(f"{issue_status.error}; every linked issue is held")
    report_only = parser.switch("merge.report-only")
    require_verifier_verdict = parser.switch("merge.require-verifier-verdict")
    dependabot_mode = parser.choice(
        "merge.dependabot.mode",
        _p().DEPENDABOT_MODES,
        "is not off, report or enforce",
    )
    dependabot_majors = parser.choice(
        "merge.dependabot.majors",
        _p().DEPENDABOT_MAJORS,
        "is not hold or review",
    )
    high_path_floor = parser.hold("merge.diff-check.high-path-floor")
    path_holds = parser.hold("merge.diff-check.path-holds")
    pin_hold = parser.hold("merge.pin-hold")
    vouch_provenance_hold = parser.hold("merge.vouch-provenance-hold")
    spec_from_body_apps = parser.app_ids(
        "adoption.spec-from-body-apps", "every App needs a closing issue"
    )
    self_merging_apps = parser.app_ids(
        "adoption.self-merging-apps", "every App gets its reasons comment"
    )
    synced_copy_apps = parser.app_ids(
        "merge.synced-copy.apps", "no App's pull request skips pr-verify"
    )
    return _p().PipelineConfig(
        base_sha=base_sha,
        rung=rung,
        authority=parser.scalar("merge.authority"),
        agent_identity=parser.scalar("merge.agent-identity"),
        max_changed_lines=int(lines) if lines else None,
        denied_paths=tuple(values["merge.diff-check.denied-paths"]),
        loop_merge=loop_merge,
        notes=tuple(notes),
        report_only=report_only,
        require_verifier_verdict=require_verifier_verdict,
        dependabot_mode=dependabot_mode,
        dependabot_majors=dependabot_majors,
        high_path_floor=high_path_floor,
        floor_paths=floor_paths,
        path_holds=path_holds,
        pin_hold=pin_hold,
        vouch_provenance_hold=vouch_provenance_hold,
        max_changed_files=int(files) if files else None,
        max_in_flight=int(in_flight_cap) if in_flight_cap else 1,
        max_queue_ejections=int(ejections) if ejections else 2,
        queue_ejection_infra_causes=infra_causes,
        risk_escalation_minutes=int(escalation_minutes)
        if escalation_minutes is not None
        else _p().RISK_ESCALATION_MINUTES,
        max_verify_fails=int(verify_fails) if verify_fails else _p().MAX_VERIFY_FAILS,
        verify_cap_attempts=int(cap_attempts)
        if cap_attempts is not None
        else _p().VERIFY_CAP_ATTEMPTS,
        earlier_fail_supersede=supersede,
        check_inputs=tuple(values["merge.check-inputs"]),
        adoption_idle_hours=int(idle_hours) if idle_hours else None,
        spec_from_body_apps=spec_from_body_apps,
        self_merging_apps=self_merging_apps,
        quarantine_days=int(quarantine_days)
        if quarantine_days
        else _p().QUARANTINE_DAYS,
        confirm_wait_minutes=int(confirm_wait)
        if confirm_wait is not None
        else _p().CONFIRM_WAIT_MINUTES,
        lane_prs=lane_prs,
        issue_holds=tuple(values[_p().ISSUE_HOLDS_KEY]),
        issue_status=issue_status,
        baseline_file=parser.scalar("merge.baseline-file") or None,
        synced_copy_apps=synced_copy_apps,
        synced_copy_branch=parser.scalar("merge.synced-copy.branch") or None,
    )


__all__ = (
    "_file_at",
    "_team_loop_merge",
    "_resolve_loop_merge",
    "read_config_at",
)
