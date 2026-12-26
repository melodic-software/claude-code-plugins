from __future__ import annotations

import importlib
import json
import sys
from collections.abc import Callable, Collection, Mapping
from datetime import UTC, datetime
from functools import partial
from types import ModuleType
from typing import Any
from urllib.parse import quote

import babysit_merge_policy as policy
from babysit_postmerge_constants import (
    CANARY_WORKFLOW,
    DISPATCH_DEADLINE,
    FULL_RUN_WORKFLOW,
    VERIFYING_WORKFLOWS,
    IsHuman,
)
from babysit_postmerge_models import (
    PostMergeReadError,
    PostMergeVerdict,
    _split_repo,
    _stamp,
    _time,
)
from babysit_util import is_json_object, json_array, json_object


def _pm() -> ModuleType:
    return sys.modules.get("babysit_postmerge") or importlib.import_module(
        "babysit_postmerge"
    )


def default_floor(
    repo: str, identity: str, self_logins: Collection[str]
) -> tuple[datetime, dict[str, Any]]:
    pol = _pm().policy
    _, head = pol._default_branch_head(repo)
    config = pol.newest_config_commit(repo, head)
    demotion = pol.read_demotion(
        repo,
        agent_identity=identity,
        self_logins=self_logins,
    )
    floor = pol.merged_since_floor(repo, head, demotion)
    return floor, {
        "mainSha": head,
        "configSha": config,
        "demotion": _demotion_report(demotion),
    }


def _demotion_report(demotion: policy.Demotion) -> dict[str, Any]:
    newest, cleared = (
        t.isoformat() if t else None
        for t in (demotion.newest_created, demotion.cleared_at)
    )
    return {
        "active": demotion.active,
        "reason": demotion.reason,
        "records": list(demotion.records),
        "newestCreated": newest,
        "clearedAt": cleared,
    }


def gate_from_report(report: dict[str, Any]) -> policy.PostMergeGate:
    pol = _pm().policy
    ok = report.get("ok") is True
    refusal = None
    if not ok:
        refusal = report.get("reason") or "failure:" + ",".join(
            f"{f.get('signal')}#{f.get('number')}"
            for f in map(json_object, json_array(report.get("failures")))
        )
    verified = frozenset(
        m.get("number")
        for m in map(json_object, json_array(report.get("autoMerges")))
        if ok and m.get("verified") is True
    )
    try:
        floor = pol._time(report["since"]) if report.get("since") else None
    except pol.PolicyReadError:
        floor = None
    return pol.PostMergeGate(
        refusal,
        report,
        lambda merge: getattr(merge, "number", None) in verified,
        floor,
    )


def live_check(
    repo: str, identity: str, self_logins: Collection[str], **options: Any
) -> PostMergeVerdict:
    pm = _pm()
    reader = pm.pin_reader(repo, identity)
    return pm.check(
        repo,
        agent_identity=identity,
        is_human=pm._default_is_human(repo, identity, self_logins),
        pinned_sha=reader,
        settled=reader.settled,
        pin_hold=partial(pm.policy.pin_holds, repo),
        **options,
    )


def gate_reader(
    repo: str, self_logins: Collection[str], *, lane_merges_only: bool
) -> Callable[[datetime, str], policy.PostMergeGate]:
    def post_merge(floor: datetime, identity: str) -> policy.PostMergeGate:
        pm = _pm()
        verdict = live_check(
            repo,
            identity,
            self_logins,
            merged_since=floor,
            lane_merges_only=lane_merges_only,
        )
        return pm.gate_from_report({**verdict.report(), "since": floor.isoformat()})

    return post_merge


def _verifying_runs_unchanged(
    repo: str,
    branch: str,
    *,
    created: datetime,
    since: datetime,
    judged: Mapping[int, datetime] | None = None,
) -> bool:
    pm = _pm()

    def moved(run: dict[str, Any]) -> bool:
        if run.get("path") not in VERIFYING_WORKFLOWS:
            return False
        if run.get("status") != "completed":
            return False
        updated = _time(run.get("updated_at"))
        if updated < since:
            return False
        run_id = run.get("id")
        return not (
            judged is not None
            and isinstance(run_id, int)
            and judged.get(run_id) == updated
        )

    owner, name = _split_repo(repo)
    floor = quote(f">={_stamp(created)}", safe="")
    for workflow in (FULL_RUN_WORKFLOW, CANARY_WORKFLOW):
        try:
            payload = json_object(
                pm._read(
                    [
                        "api",
                        f"repos/{owner}/{name}/actions/workflows/{workflow}/runs"
                        f"?branch={quote(branch, safe='')}&created={floor}&per_page=100",
                    ],
                    f"{workflow} runs",
                )
            )
        except PostMergeReadError as exc:
            if workflow != CANARY_WORKFLOW or not pm._canary_absent(owner, name, exc):
                raise
            continue
        runs = json_array(payload.get("workflow_runs"))
        if payload.get("total_count") != len(runs):
            raise PostMergeReadError(f"{workflow} runs: the listing is not whole")
        if any(moved(run) for run in map(json_object, runs)):
            return False
    return True


def _judged_runs(report: Mapping[str, Any]) -> dict[int, datetime] | None:
    record = report.get("judgedRuns")
    if not is_json_object(record):
        return None
    try:
        return {int(n): _time(at) for n, at in record.items()}
    except (ValueError, PostMergeReadError):
        return None


def _pending_merges(report: Mapping[str, Any]) -> list[dict[str, Any]]:
    return [
        m
        for m in map(json_object, json_array(report.get("autoMerges")))
        if m.get("verified") is not True
    ]


def pending_runs_unchanged(
    repo: str,
    shared: policy.SharedPostMerge,
    branch: str,
    *,
    now: datetime | None = None,
) -> bool:
    pm = _pm()
    report = shared.gate.report
    pending = _pending_merges(report)
    if not pending or not {"excusesExpireAt", "outstandingSince"} <= report.keys():
        return False
    now = now or pm.datetime.now(UTC)
    try:
        earliest = min(_time(m.get("mergedAt")) for m in pending)
        excuse = report["excusesExpireAt"]
        if now > earliest + DISPATCH_DEADLINE or (
            excuse is not None and now >= _time(excuse)
        ):
            return False
        created = min(
            _time(m.get("mergedAt"))
            for m in map(json_object, json_array(report.get("autoMerges")))
        )
        outstanding = report["outstandingSince"]
        return pm._verifying_runs_unchanged(
            repo,
            branch,
            created=created
            if outstanding is None
            else min(created, _time(outstanding)),
            since=shared.computed_at - pm.policy.SINCE_CLOCK_MARGIN,
            judged=_judged_runs(report),
        )
    except PostMergeReadError:
        return False


class _PostMergePermissionReader:
    def __init__(self, repo: str, pm: Any) -> None:
        self._repo = repo
        self._pm = pm
        self._cache: dict[str, str | None] = {}
        self._user_ids: dict[str, int | None] = {}
        self._org_members: dict[str, bool] = {}
        self._trusted_loaded = False
        self._trusted: Collection[int] | None = None

    def __call__(self, login: str) -> str | None:
        if login not in self._cache:
            owner, name = _split_repo(self._repo)
            key = f"{owner}/{name}|{login.casefold()}"
            shared = self._pm.run_cache.get_dated(
                "permission", key, self._pm.run_cache.MAX_AGE
            )
            if shared is not None and isinstance(shared[0], str):
                self._pm.run_cache.note(shared[1])
                self._cache[login] = shared[0]
                return self._cache[login]
            at = self._pm.run_cache.now()
            endpoint = (
                f"repos/{owner}/{name}/collaborators/{quote(login, safe='')}/permission"
            )
            label = f"permission of {login}"
            try:
                proc = self._pm.gh_capture(["api", endpoint])
            except (RuntimeError, ValueError, OSError) as exc:
                raise PostMergeReadError(f"{label}: {exc}") from exc
            if proc.returncode == 0:
                try:
                    payload = json_object(json.loads(proc.stdout))
                    value = payload.get("permission")
                except ValueError as exc:
                    raise PostMergeReadError(f"{label}: {exc}") from exc
                if not isinstance(value, str):
                    raise PostMergeReadError(f"{label}: no permission in the response")
                uid = json_object(payload.get("user")).get("id")
                if type(uid) is int and uid > 0:
                    self._user_ids[login] = uid
                    self._pm.run_cache.put("user-id", login.casefold(), uid, at)
                self._cache[login] = value
                self._pm.run_cache.put("permission", key, value, at)
            else:
                if self._pm.gh_http_status(proc.stderr or "") != 404:
                    raise PostMergeReadError(
                        f"{label}: {(proc.stderr or '').strip() or proc.returncode}"
                    )
                self._cache[login] = None
        return self._cache[login]

    def user_id(self, login: str) -> int | None:
        if login not in self._user_ids:
            cached = self._pm.run_cache.get(
                "user-id", login.casefold(), self._pm.run_cache.MAX_AGE
            )
            if type(cached) is int and cached > 0:
                self._user_ids[login] = cached
            else:
                try:
                    proc = self._pm.gh_capture(
                        ["api", f"users/{quote(login, safe='')}"]
                    )
                    payload = (
                        json_object(json.loads(proc.stdout))
                        if proc.returncode == 0
                        else {}
                    )
                except (RuntimeError, ValueError, OSError):
                    payload = {}
                uid = payload.get("id")
                resolved = uid if type(uid) is int and uid > 0 else None
                self._user_ids[login] = resolved
                if resolved is not None:
                    self._pm.run_cache.put("user-id", login.casefold(), resolved)
        return self._user_ids[login]

    def trusted_humans(self) -> Collection[int] | None:
        if not self._trusted_loaded:
            self._trusted = self._pm.policy.trusted_human_policy(self._repo)
            self._trusted_loaded = True
        return self._trusted

    def org_member(self, login: str) -> bool:
        if login not in self._org_members:
            owner, _ = _split_repo(self._repo)
            try:
                proc = self._pm.gh_capture(
                    ["api", f"orgs/{owner}/members/{quote(login, safe='')}"]
                )
                self._org_members[login] = (
                    proc.returncode == 0 and not (proc.stdout or "").strip()
                )
            except (RuntimeError, ValueError, OSError):
                self._org_members[login] = False
        return self._org_members[login]


def _default_is_human(
    repo: str, identity: str, self_logins: Collection[str]
) -> IsHuman:
    pm = _pm()
    permission = _PostMergePermissionReader(repo, pm)
    return lambda actor: pm.policy.is_human(
        actor,
        repo=repo,
        agent_identity=identity,
        self_logins=self_logins,
        permission=permission,
    )


__all__ = [
    "_default_is_human",
    "_demotion_report",
    "_judged_runs",
    "_pending_merges",
    "_verifying_runs_unchanged",
    "default_floor",
    "gate_from_report",
    "gate_reader",
    "live_check",
    "pending_runs_unchanged",
]
