from __future__ import annotations

import re
from collections.abc import Callable, Iterable, Mapping
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from babysit_util import json_object

AUTHORITY_UNCONFIGURED = "authority-unconfigured"


DEFAULT_BRANCH_UNREADABLE = "default-branch-unreadable"


NOT_ASSESSED = "not-assessed"


CONFIG_PATH = "docs/conventions/pr-pipeline.yaml"
CONFIG_PATHS: tuple[str, ...] = ("config/pr-pipeline.yaml", CONFIG_PATH)


def first_config_text(read: Callable[[str], str | None]) -> str | None:
    for path in CONFIG_PATHS:
        text = read(path)
        if text is not None:
            return text
    return None


CONFIG_PARSE_ERROR = "config-parse-error"


FLOOR_PATHS_KEY = "merge.diff-check.floor-paths"


LOOP_MERGE_KEY = "babysit_loop_merge"


MAX_IN_FLIGHT_CEILING = 24


_PLUGIN_PARSER = Path(__file__).resolve().parents[3] / "lib" / "parse-concern-value.sh"
PARSER = (
    _PLUGIN_PARSER
    if _PLUGIN_PARSER.is_file()
    else Path(__file__).resolve().parents[5] / "lib" / "parse-concern-value.sh"
)


RUNG_RANK = {"off": 0, "C2": 2, "C3": 3}


RUNG_NAMES = {"merge": "C2", "merge-reviewed": "C3"}


LOOP_MERGE_RUNG = {
    "human-only": "off",
    "c2-mechanical": "C2",
    "c3-autonomous": "C3",
    "full-autonomy": "C3",
}


UNTRUSTED_PROVENANCE_LABEL = "provenance: untrusted"


OPT_IN_LABEL = "merge: agent-allowed"


def merge_hold_labels(extra: Iterable[object] = ()) -> tuple[str, ...]:
    import babysit_merge_policy as _policy

    known = {label.casefold() for label in _policy.MERGE_HOLD_LABELS}
    listed = (x.strip() for x in extra if isinstance(x, str) and x.strip())
    return (
        *_policy.MERGE_HOLD_LABELS,
        *(x for x in listed if x.casefold() not in known),
    )


# region hold-switches HOLD_SWITCHES
HOLD_SWITCHES: dict[str, bool] = {
    "merge.diff-check.high-path-floor": False,
    "merge.diff-check.path-holds": False,
    "merge.escalation-freeze-on-comment": False,
    "merge.escalation-trusted-push": False,
    "merge.lane-source-hold": True,
    "merge.pin-hold": False,
    "merge.untrusted-removal-bot-hold": True,
    "merge.verify-approval-lift": False,
    "merge.vouch-provenance-hold": False,
}
# endregion hold-switches HOLD_SWITCHES


_YAML_BOOLEANS = {
    "true": True,
    "True": True,
    "TRUE": True,
    "false": False,
    "False": False,
    "FALSE": False,
}


def hold_switch(key: str, value: str | None) -> bool:
    return _YAML_BOOLEANS.get(value or "", HOLD_SWITCHES[key])


MAX_ADOPTION_IDLE_HOURS = 720


TRUSTED_ACTORS_PATH = ".github/standards/trusted-actors/trusted-actors.json"


STANDARDS_REPO_KEY = "standards_repository"


STANDARDS_TRUSTED_ACTORS = "components/trusted-actors/trusted-actors.json"


STANDARDS_SOURCE_KEY = "trusted_actors_source"


STANDARDS_SOURCES = ("repository", "standards")


RUNG_CAP_VARIABLE = "CLAUDE_LANES_MERGE_RUNG_CAP"


ORG_SWITCH = "AUTOMATION_LANES_ENABLED"


REPO_SWITCH = "AUTOMATION_LANES_REPO_ENABLED"


DEMOTION_KIND = "babysit-merge-demotion"


FAILURE_KIND = "post-merge-failure"


RECORD_SIGNALS = ("schedule", "dispatch", "canary", "revert", "read-back")


_RECORD_LINE = re.compile(
    rf"<!-- ({DEMOTION_KIND}|{FAILURE_KIND}) sha=([0-9a-f]{{40}}) "
    rf"signal=({'|'.join(RECORD_SIGNALS)}) -->"
)


DEMOTION_MARKER = f"<!-- {DEMOTION_KIND}"


DEMOTION_FILER = "github-actions[bot]"


LEASE_MARKER = "<!-- work-item-lease v1 "


IDENTITY_RE = re.compile(r"^[A-Za-z0-9]+(-[A-Za-z0-9]+)*\[bot\]$")


SHARED_BOTS = frozenset({"github-actions", "dependabot"})


USER_LOGIN_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9-]{0,38}$")


AUTOMATION_LOGINS = frozenset({"github-actions"})


SHA_RE = re.compile(r"^[0-9a-f]{40}$")


_SEPARATOR = re.compile(r"[\x00-\x1f\x7f-\x9f\u2028\u2029]")


WRITE_PERMISSIONS = frozenset({"admin", "write"})


BLOCKER_ASSOCIATIONS = frozenset({"OWNER", "MEMBER", "COLLABORATOR"})


MERGED_PAGE_SIZE = 100


MERGED_PAGE_LIMIT = 30


ISSUES_PAGE_LIMIT = 10


class PolicyReadError(RuntimeError):
    pass


class StopReadError(PolicyReadError):
    def __init__(self, reason: str, message: str) -> None:
        super().__init__(message)
        self.reason = reason


class _SymlinkAtError(PolicyReadError):
    pass


_SymlinkAt = _SymlinkAtError


@dataclass(frozen=True)
class UnattendedPolicy:
    reason: str | None
    agent_identity: str | None = None
    details: Mapping[str, Any] | None = None
    enabled: bool | None = None
    promoted: bool | None = None
    inputs: Mapping[str, Any] | None = None

    def __post_init__(self) -> None:
        identity = (self.agent_identity or "").strip() or None
        object.__setattr__(self, "agent_identity", identity)
        if self.enabled is None:
            object.__setattr__(self, "enabled", self.reason is None)

    def report(self) -> dict[str, Any]:
        return {
            "enabled": self.enabled,
            "promoted": self.promoted,
            "reason": self.reason,
            **(self.details or {}),
        }


def resolve(repo: str, number: int | None = None) -> UnattendedPolicy:
    import babysit_merge_policy_config as _config
    import babysit_merge_policy_config_read as _config_read
    import babysit_merge_policy_gh as _gh
    import babysit_merge_policy_models as _models

    if number is None:
        _, sha = _gh._default_branch_head(repo)
    else:
        sha = str(json_object(_gh.pull_request(repo, number).get("base")).get("sha"))
    config = _config_read.read_config_at(repo, sha)
    if config.error:
        raise PolicyReadError(f"{CONFIG_PATH} at {sha}: {config.error}")
    configs = [config]
    if number is not None:
        configs.append(_config._default_branch_config(repo))
    identities: list[str] = []
    for c in configs:
        login = (c.agent_identity or "").strip()
        if login and login.casefold() not in {i.casefold() for i in identities}:
            identities.append(login)
    reason = (
        NOT_ASSESSED if _models.enabled_authority(config) else AUTHORITY_UNCONFIGURED
    )
    return UnattendedPolicy(
        reason,
        identities[0] if identities else None,
        None if number is None else {"agentIdentities": identities},
        enabled=False,
    )


__all__ = (
    "AUTHORITY_UNCONFIGURED",
    "AUTOMATION_LOGINS",
    "BLOCKER_ASSOCIATIONS",
    "CONFIG_PATH",
    "CONFIG_PATHS",
    "DEFAULT_BRANCH_UNREADABLE",
    "DEMOTION_FILER",
    "DEMOTION_KIND",
    "DEMOTION_MARKER",
    "FAILURE_KIND",
    "FLOOR_PATHS_KEY",
    "HOLD_SWITCHES",
    "IDENTITY_RE",
    "ISSUES_PAGE_LIMIT",
    "LEASE_MARKER",
    "LOOP_MERGE_KEY",
    "LOOP_MERGE_RUNG",
    "MAX_ADOPTION_IDLE_HOURS",
    "MAX_IN_FLIGHT_CEILING",
    "MERGED_PAGE_LIMIT",
    "MERGED_PAGE_SIZE",
    "NOT_ASSESSED",
    "OPT_IN_LABEL",
    "ORG_SWITCH",
    "PARSER",
    "RECORD_SIGNALS",
    "REPO_SWITCH",
    "RUNG_CAP_VARIABLE",
    "RUNG_NAMES",
    "RUNG_RANK",
    "SHARED_BOTS",
    "SHA_RE",
    "STANDARDS_REPO_KEY",
    "STANDARDS_SOURCES",
    "STANDARDS_SOURCE_KEY",
    "STANDARDS_TRUSTED_ACTORS",
    "TRUSTED_ACTORS_PATH",
    "UNTRUSTED_PROVENANCE_LABEL",
    "USER_LOGIN_RE",
    "WRITE_PERMISSIONS",
    "_RECORD_LINE",
    "_SEPARATOR",
    "_YAML_BOOLEANS",
    "PolicyReadError",
    "StopReadError",
    "UnattendedPolicy",
    "_SymlinkAt",
    "_SymlinkAtError",
    "first_config_text",
    "hold_switch",
    "merge_hold_labels",
    "resolve",
)
