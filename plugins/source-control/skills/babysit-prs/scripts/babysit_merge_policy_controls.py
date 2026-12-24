from __future__ import annotations

import json
from collections.abc import Collection
from dataclasses import dataclass

import babysit_merge_policy_config as _config
import babysit_merge_policy_gh as _gh
import babysit_merge_policy_models as _models
import babysit_merge_policy_types as _types
from babysit_util import is_json_object, json_array, json_object


@dataclass(frozen=True)
class KillSwitch:
    proceed: bool
    reason: str


def _variables_readable(owner: str, name: str) -> bool:
    status, _ = _gh._get(f"repos/{owner}/{name}/actions/variables?per_page=1")
    return status == 200


def _variable(owner: str, name: str, variable: str) -> tuple[int | None, str | None]:
    status, payload = _gh._get(f"repos/{owner}/{name}/actions/variables/{variable}")
    value = payload.get("value") if is_json_object(payload) else None
    return status, value if isinstance(value, str) else None


def read_kill_switch(repo: str) -> KillSwitch:
    owner, name = _gh._split_repo(repo)
    if not _variables_readable(owner, name):
        return KillSwitch(False, "variables-unreadable")
    try:
        org = _gh._paginated(
            f"repos/{owner}/{name}/actions/organization-variables?per_page=100",
            "organization variables",
            items_key="variables",
        )
    except _types.PolicyReadError:
        return KillSwitch(False, "org-variables-unreadable")
    switches = [v.get("value") for v in org if v.get("name") == _types.ORG_SWITCH]
    if switches != ["true"]:
        return KillSwitch(False, "org-switch-not-true")
    status, value = _variable(owner, name, _types.REPO_SWITCH)
    if status != 200 or value != "true":
        return KillSwitch(False, "repo-switch-not-true")
    status, _ = _variable(owner, name, _types.ORG_SWITCH)
    if status != 404:
        return KillSwitch(
            False, "repo-shadow-present" if status == 200 else "repo-shadow-unreadable"
        )
    return KillSwitch(True, "proceed")


LANE_KILL_SWITCH_PROCEED = "proceed"


def kill_switch(
    repo: str, *, authority: str, lane_value: str | None = None
) -> KillSwitch:
    if authority != _models.PR_MERGE:
        return read_kill_switch(repo)
    if not lane_value:
        return KillSwitch(False, "lane-value-missing")
    if lane_value != LANE_KILL_SWITCH_PROCEED:
        return KillSwitch(False, "lane-value-not-proceed")
    return KillSwitch(True, LANE_KILL_SWITCH_PROCEED)


@dataclass(frozen=True)
class RungCap:
    value: str | None
    reason: str


def read_rung_cap(repo: str) -> RungCap:
    owner, name = _gh._split_repo(repo)
    if not _variables_readable(owner, name):
        return RungCap("off", "variables-unreadable")
    status, value = _variable(owner, name, _types.RUNG_CAP_VARIABLE)
    if status == 404:
        return RungCap(None, "no-cap")
    value = _config.rung_code(value)
    if status == 200 and value in _types.RUNG_RANK:
        return RungCap(value, "cap-set")
    return RungCap("off", "cap-unreadable" if status != 200 else "cap-invalid")


def rung_cap(repo: str, *, authority: str, lane_value: str | None = None) -> RungCap:
    if authority != _models.PR_MERGE:
        return read_rung_cap(repo)
    if lane_value is None:
        return RungCap("off", "lane-value-missing")
    if lane_value == "":
        return RungCap(None, "no-cap")
    lane_value = _config.rung_code(lane_value)
    if lane_value in _types.RUNG_RANK:
        return RungCap(lane_value, "cap-set")
    return RungCap("off", "cap-invalid")


@dataclass(frozen=True)
class Identity:
    login: str | None
    reason: str | None


def resolve_identity(
    configured: str | None,
    acting_login: str | None,
    self_logins: Collection[str] = frozenset(),
) -> Identity:
    login = (configured or "").strip()
    if not login:
        return Identity(None, "agent-identity-unconfigured")
    if (
        not _types.IDENTITY_RE.fullmatch(login)
        or _gh._login_key(login) in _types.SHARED_BOTS
    ):
        return Identity(None, "agent-identity-invalid")
    selves = {_gh._login_key(s) for s in self_logins}
    if _gh._login_key(login) in selves:
        return Identity(None, "agent-identity-self-login")
    acting = (acting_login or "").strip()
    if not acting:
        return Identity(None, "acting-login-unreadable")
    if acting.casefold() != login.casefold():
        return Identity(None, "acting-login-mismatch")
    return Identity(login, None)


def read_acting_login() -> str:
    data = _gh._graphql("query PolicyViewer{viewer{login}}", "acting login")
    login = json_object(data.get("viewer")).get("login")
    if not isinstance(login, str) or not login:
        raise _types.PolicyReadError("acting login: the viewer has no login")
    return login


def credential_refusal(identity: str) -> str | None:
    try:
        proc = _gh.gh_capture(["auth", "status", "--json", "hosts"])
        hosts = json.loads(proc.stdout) if proc.returncode == 0 else None
    except (RuntimeError, ValueError, OSError):
        hosts = None
    hosts = json_object(json_object(hosts).get("hosts"))
    entries = [
        json_object(e) for accounts in hosts.values() for e in json_array(accounts)
    ]
    if not entries:
        return "credentials-unreadable"
    wanted = identity.strip().casefold()
    active = 0
    for entry in entries:
        login = str(entry.get("login") or "").strip().casefold()
        if login and login != wanted:
            return "other-account-listed"
        if entry.get("active") is True:
            active += entry.get("host") == "github.com"
        elif not login:
            return "unknown-account-listed"
    return None if active == 1 else "identity-not-active"


__all__ = (
    "LANE_KILL_SWITCH_PROCEED",
    "Identity",
    "KillSwitch",
    "RungCap",
    "_variable",
    "_variables_readable",
    "credential_refusal",
    "kill_switch",
    "read_acting_login",
    "read_kill_switch",
    "read_rung_cap",
    "resolve_identity",
    "rung_cap",
)
