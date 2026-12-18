"""Kill switch, rung cap, and acting identity controls for merge policy."""

from __future__ import annotations

import importlib
import json
import sys
from collections.abc import Collection
from dataclasses import dataclass
from types import ModuleType


def _p() -> ModuleType:
    return sys.modules.get("babysit_merge_policy") or importlib.import_module(
        "babysit_merge_policy"
    )


@dataclass(frozen=True)
class KillSwitch:
    proceed: bool
    reason: str


def _variables_readable(owner: str, name: str) -> bool:
    status, _ = _p()._get(f"repos/{owner}/{name}/actions/variables?per_page=1")
    return status == 200


def _variable(owner: str, name: str, variable: str) -> tuple[int | None, str | None]:
    status, payload = _p()._get(f"repos/{owner}/{name}/actions/variables/{variable}")
    value = payload.get("value") if _p().is_json_object(payload) else None
    return status, value if isinstance(value, str) else None


def read_kill_switch(repo: str) -> KillSwitch:
    """Proceed only when the variables surface reads, the organization's
    `AUTOMATION_LANES_ENABLED` and the repository's `AUTOMATION_LANES_REPO_ENABLED`
    are each exactly `true`, and no repository-level `AUTOMATION_LANES_ENABLED`
    shadows the organization's."""
    owner, name = _p()._split_repo(repo)
    if not _p()._variables_readable(owner, name):
        return _p().KillSwitch(False, "variables-unreadable")
    try:
        org = _p()._paginated(
            f"repos/{owner}/{name}/actions/organization-variables?per_page=100",
            "organization variables",
            items_key="variables",
        )
    except _p().PolicyReadError:
        return _p().KillSwitch(False, "org-variables-unreadable")
    switches = [v.get("value") for v in org if v.get("name") == _p().ORG_SWITCH]
    if switches != ["true"]:
        return _p().KillSwitch(False, "org-switch-not-true")
    status, value = _p()._variable(owner, name, _p().REPO_SWITCH)
    if status != 200 or value != "true":
        return _p().KillSwitch(False, "repo-switch-not-true")
    status, _ = _p()._variable(owner, name, _p().ORG_SWITCH)
    if status != 404:
        return _p().KillSwitch(
            False, "repo-shadow-present" if status == 200 else "repo-shadow-unreadable"
        )
    return _p().KillSwitch(True, "proceed")


LANE_KILL_SWITCH_PROCEED = "proceed"


def kill_switch(
    repo: str, *, authority: str, lane_value: str | None = None
) -> KillSwitch:
    """The kill switch for `authority`. The pr-merge lane's token cannot read
    Actions variables, so its workflow checks the switch and passes the result
    as `lane_value`: only the exact `proceed` proceeds, and a missing or empty
    value refuses. Local babysit reads the variables (`read_kill_switch`) and
    ignores `lane_value`."""
    if authority != _p().PR_MERGE:
        return _p().read_kill_switch(repo)
    if not lane_value:
        return _p().KillSwitch(False, "lane-value-missing")
    if lane_value != _p().LANE_KILL_SWITCH_PROCEED:
        return _p().KillSwitch(False, "lane-value-not-proceed")
    return _p().KillSwitch(True, _p().LANE_KILL_SWITCH_PROCEED)


@dataclass(frozen=True)
class RungCap:
    value: str | None
    reason: str


def read_rung_cap(repo: str) -> RungCap:
    """The human-set `CLAUDE_LANES_MERGE_RUNG_CAP`, read only. A 404 after a
    readable variables listing is no cap (None); any other failure or value is
    off."""
    owner, name = _p()._split_repo(repo)
    if not _p()._variables_readable(owner, name):
        return _p().RungCap("off", "variables-unreadable")
    status, value = _p()._variable(owner, name, _p().RUNG_CAP_VARIABLE)
    if status == 404:
        return _p().RungCap(None, "no-cap")
    value = _p().rung_code(value)
    if status == 200 and value in _p().RUNG_RANK:
        return _p().RungCap(value, "cap-set")
    return _p().RungCap("off", "cap-unreadable" if status != 200 else "cap-invalid")


def rung_cap(repo: str, *, authority: str, lane_value: str | None = None) -> RungCap:
    """The rung cap for `authority`. The pr-merge lane's token cannot read
    Actions variables, so its workflow passes `vars.CLAUDE_LANES_MERGE_RUNG_CAP`
    as `lane_value`: empty (the variable unset) is no cap, a rung name is the
    cap, and a missing or any other value is off. Local babysit reads the
    variable (`read_rung_cap`) and ignores `lane_value`."""
    if authority != _p().PR_MERGE:
        return _p().read_rung_cap(repo)
    if lane_value is None:
        return _p().RungCap("off", "lane-value-missing")
    if lane_value == "":
        return _p().RungCap(None, "no-cap")
    lane_value = _p().rung_code(lane_value)
    if lane_value in _p().RUNG_RANK:
        return _p().RungCap(lane_value, "cap-set")
    return _p().RungCap("off", "cap-invalid")


@dataclass(frozen=True)
class Identity:
    login: str | None
    reason: str | None


def resolve_identity(
    configured: str | None,
    acting_login: str | None,
    self_logins: Collection[str] = frozenset(),
) -> Identity:
    """The agent identity when the token acts as exactly the configured
    `merge.agent-identity`, a dedicated App's `[bot]` login that is no
    self-login; otherwise the refusal."""
    login = (configured or "").strip()
    if not login:
        return _p().Identity(None, "agent-identity-unconfigured")
    if (
        not _p().IDENTITY_RE.fullmatch(login)
        or _p()._login_key(login) in _p().SHARED_BOTS
    ):
        return _p().Identity(None, "agent-identity-invalid")
    selves = {_p()._login_key(s) for s in self_logins}
    if _p()._login_key(login) in selves:
        return _p().Identity(None, "agent-identity-self-login")
    acting = (acting_login or "").strip()
    if not acting:
        return _p().Identity(None, "acting-login-unreadable")
    if acting.casefold() != login.casefold():
        return _p().Identity(None, "acting-login-mismatch")
    return _p().Identity(login, None)


def read_acting_login() -> str:
    data = _p()._graphql("query PolicyViewer{viewer{login}}", "acting login")
    login = _p().json_object(data.get("viewer")).get("login")
    if not isinstance(login, str) or not login:
        raise _p().PolicyReadError("acting login: the viewer has no login")
    return login


def credential_refusal(identity: str) -> str | None:
    """Why the session's gh credentials refuse the unattended path, or None.

    `gh auth status --json hosts` must list, on every host, only the agent
    identity: any other account listed (active or not) refuses, and so does
    an entry with no login that is not the active one. The active github.com
    entry must be the identity; when gh names no login for it (an App
    installation token), `resolve_identity`'s acting-login read decides. A
    session that holds only the identity cannot act as a human anywhere, a
    thread resolution included."""
    try:
        proc = _p().gh_capture(["auth", "status", "--json", "hosts"])
        hosts = json.loads(proc.stdout) if proc.returncode == 0 else None
    except (RuntimeError, ValueError, OSError):
        hosts = None
    hosts = _p().json_object(_p().json_object(hosts).get("hosts"))
    entries = [
        _p().json_object(e)
        for accounts in hosts.values()
        for e in _p().json_array(accounts)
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
    "KillSwitch",
    "_variables_readable",
    "_variable",
    "read_kill_switch",
    "LANE_KILL_SWITCH_PROCEED",
    "kill_switch",
    "RungCap",
    "read_rung_cap",
    "rung_cap",
    "Identity",
    "resolve_identity",
    "read_acting_login",
    "credential_refusal",
)
