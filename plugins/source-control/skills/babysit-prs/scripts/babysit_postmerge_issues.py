"""Demotion/quarantine issue readers, formatters, filing, comments, and Work status writes."""

from __future__ import annotations

import importlib
import sys
from collections.abc import Collection, Iterable
from dataclasses import KW_ONLY, dataclass
from types import ModuleType
from typing import Any
from urllib.parse import quote

import babysit_merge_policy as policy
from babysit_postmerge_constants import (
    _RECORD_TEXT,
    _SUITE_RE,
    BORN_TRIAGED,
    DEMOTION_FILERS,
    FAILURE_NOTE,
    NEEDS_HUMAN_STATE,
    QUARANTINE_NOTE,
    SELF_CLEARING_SIGNALS,
    SIGNAL_READ_BACK,
    AutoMerge,
)
from babysit_postmerge_models import (
    Failure,
    PostMergeReadError,
    PostMergeWriteError,
    Quarantine,
    _first_line,
    _login_key,
    _quarantined_suite,
    _split_repo,
    quarantine_marker,
    quarantine_title,
)
from babysit_util import is_json_array, json_array, json_object


def _pm() -> ModuleType:
    return sys.modules.get("babysit_postmerge") or importlib.import_module(
        "babysit_postmerge"
    )


def _demotion_issues(
    owner: str, name: str, filers: Iterable[str], *, state: str
) -> list[dict[str, Any]]:
    """Every issue (no pull request) one of `filers` opened in `state`:
    `open` for a reader that keeps only open issues, `all` for one that
    reopens a closed record."""
    pm = _pm()
    issues: list[dict[str, Any]] = []
    for filer in dict.fromkeys(filers):
        endpoint = f"repos/{owner}/{name}/issues?state={state}&creator={quote(filer, safe='')}&per_page=100"
        issues += [
            i
            for i in pm._paginated(endpoint, f"issues by {filer}")
            if "pull_request" not in i
        ]
    return issues


def _record_detail(failure: Failure) -> str:
    """The failure's detail as a record states it: each newly failing check
    cut to its job name (a gate's annotation title is free text), and any
    character outside the fix-issue rule dropped."""
    if not failure.checks:
        return _RECORD_TEXT.sub("", failure.detail)
    head = failure.detail.partition("; newly failing: ")[0]
    jobs = sorted({c.split(": ", 1)[0] for c in failure.checks})
    return _RECORD_TEXT.sub("", f"{head}; newly failing: {', '.join(jobs)}")


def _issue_body(failure: Failure, also: Iterable[AutoMerge] = ()) -> str:
    merge = failure.merge
    others = ", ".join(f"#{m.number} (`{m.merge_commit}`)" for m in also)
    return "\n".join(
        [
            failure.marker,
            "",
            f"The post-merge check found a `{failure.signal}` failure after an unattended merge. The",
            "unattended merge path stays at rung off while this record holds.",
            *(
                [
                    "It clears once a full run passes on main at a later commit, and a lane then",
                    "closes it: fix main.",
                ]
                if failure.signal in SELF_CLEARING_SIGNALS
                else [
                    "It lifts once the pull request below reads back after all, or once a pull",
                    "request that references this record merges into main and reads back itself",
                    "(babysit_merge_policy.py `_lift`); a lane then closes it and removes its label.",
                    "A person's direct close also clears it.",
                ]
                if failure.signal == SIGNAL_READ_BACK
                else [
                    "file-demotion-issues.yml comments the content the canary found deleted;",
                    "the record lifts once that content is back on main, or once a pull request that",
                    "references it merges into main with that content (babysit_merge_policy.py",
                    "`_lift`), and a lane then closes it. Without that comment only a person's",
                    "direct close (not through a pull request's closing keyword) clears it.",
                ]
            ),
            "A new sighting of the same failure reopens it.",
            "",
            f"- Pull request: {merge.url or f'#{merge.number}'}",
            f"- Merge commit: `{merge.merge_commit}`",
            f"- Failing run: {failure.run_url or 'none'}",
            f"- Detail: {_record_detail(failure)}",
            *(
                [
                    f"- Also charged by this run: {others}",
                    "",
                    "A human reads the failing suites in the run above, picks the merge responsible,",
                    "and reverts that one.",
                ]
                if others
                else []
            ),
        ]
    )


def _sighting(failure: Failure) -> str:
    return failure.run_url or failure.detail


def _body_line(failure: Failure) -> str:
    if failure.run_url:
        return f"- Failing run: {failure.run_url}"
    return f"- Detail: {_record_detail(failure)}"


def _lines(text: Any) -> set[str]:
    return {line.rstrip() for line in str(text or "").split("\n")}


def _recorded(failure: Failure, record: dict[str, Any], notes: Iterable[Any]) -> bool:
    if _body_line(failure) in _lines(record.get("body")):
        return True
    note = f"{FAILURE_NOTE}{_sighting(failure)}"
    return any(note in _lines(body) for body in notes)


def _same_run(failure: Failure, body: Any) -> bool:
    if not failure.run_url or "/attempts/" not in failure.run_url:
        return False
    return _demotes_run(failure.run_url.rsplit("/attempts/", 1)[0], body)


def _demotes_run(run_url: str, body: Any) -> bool:
    if not _first_line(body).startswith(_pm().policy.DEMOTION_MARKER):
        return False
    prefix = f"- Failing run: {run_url}/attempts/"
    return any(line.startswith(prefix) for line in _lines(body))


def _quarantine_body(q: Quarantine, branch: str, days: int) -> str:
    return "\n".join(
        [
            quarantine_marker(q.suite),
            "",
            f"The suite `{q.suite}` failed on {branch} outside the affected set of the",
            "merges since the last green full run, so no merge caused it and it demotes",
            "nothing. It is quarantined: it keeps running, and while this issue is open its",
            f"failures demote no unattended merge, for at most {days} days from when this",
            "issue was filed (`merge.quarantine-days`); after that they demote again. Fix",
            "the suite, then close this issue. To add anything, comment on this issue",
            "rather than editing it: an edited issue stops excusing the suite.",
            "",
            f"- Suite: `{q.suite}`",
            f"- Failing run: {q.run_url}",
            f"- Main at the failing run: `{q.sha}`",
            "",
            BORN_TRIAGED,
        ]
    )


def _set_bug_type(owner: str, name: str, number: int) -> None:
    """Set Issue Type Bug on an issue just filed. It is a separate write that
    only warns on failure: a personal account has no Issue Types, and a
    rejected type must not cost the issue."""
    try:
        _pm()._write(
            [
                "api",
                "-X",
                "PATCH",
                f"repos/{owner}/{name}/issues/{number}",
                "-f",
                "type=Bug",
            ],
            f"set the Issue Type on #{number}",
        )
    except PostMergeWriteError as exc:
        print(f"Issue Type not set: {exc}", file=sys.stderr)


def _filer_notes(
    owner: str, name: str, number: Any, filers: Collection[str]
) -> list[Any]:
    return [
        c.get("body")
        for c in _pm()._paginated(
            f"repos/{owner}/{name}/issues/{number}/comments?per_page=100",
            f"#{number} comments",
        )
        if _login_key(json_object(c.get("user")).get("login")) in filers
    ]


def _post_comment(
    owner: str, name: str, number: Any, body: str, label: str | None = None
) -> None:
    _pm()._write(
        [
            "api",
            "-X",
            "POST",
            f"repos/{owner}/{name}/issues/{number}/comments",
            "-f",
            f"body={body}",
        ],
        label or f"comment on #{number}",
    )


@dataclass(frozen=True)
class _FileQuarantinesRequest:
    repo: str
    quarantines: Iterable[Quarantine]
    _: KW_ONLY
    agent_identity: str
    branch: str
    days: int
    report: dict[str, Any]


def file_quarantines(*args: Any, **kwargs: Any) -> None:
    """File one quarantine issue per suite with no open one, with no label and
    no assignee so intake triage hands it to a lane, or comment each new
    sighting on the open one. Only the filers' issues and comments count.
    Appends issue numbers to `report["issues"]` and `report["comments"]`;
    raises `PostMergeReadError` or `PostMergeWriteError`."""
    req = _FileQuarantinesRequest(*args, **kwargs)
    pm = _pm()
    owner, name = _split_repo(req.repo)
    filers = (req.agent_identity, *DEMOTION_FILERS)
    keys = {_login_key(f) for f in filers}
    open_issues: dict[str, dict[str, Any]] = {}
    for issue in pm._demotion_issues(owner, name, filers, state="open"):
        suite = _quarantined_suite(issue.get("body"))
        if suite is not None and issue.get("state") == "open":
            open_issues.setdefault(suite, issue)
    for q in req.quarantines:
        if not _SUITE_RE.fullmatch(q.suite):
            continue
        issue = open_issues.get(q.suite)
        if issue is None:
            body = _quarantine_body(q, req.branch, req.days)
            filed = pm._write(
                [
                    "api",
                    "-X",
                    "POST",
                    f"repos/{owner}/{name}/issues",
                    "-f",
                    f"title={quarantine_title(req.branch, q.suite)}",
                    "-f",
                    f"body={body}",
                ],
                f"file the quarantine issue for {q.suite}",
            )
            number = json_object(filed).get("number")
            if not isinstance(number, int):
                raise PostMergeWriteError(
                    "the filed quarantine issue carried no number"
                )
            _set_bug_type(owner, name, number)
            req.report["issues"].append(number)
            open_issues[q.suite] = {"number": number, "body": body, "notes": []}
            continue
        number = issue.get("number")
        if "notes" not in issue:
            issue["notes"] = _filer_notes(owner, name, number, keys)
        note = f"{QUARANTINE_NOTE}{q.run_url}"
        if f"- Failing run: {q.run_url}" in _lines(issue.get("body")) or any(
            note in _lines(b) for b in issue["notes"]
        ):
            continue
        _post_comment(owner, name, number, note)
        req.report["comments"].append(number)
        issue["notes"].append(note)


def _issue_status(owner: str, name: str) -> policy.IssueStatusConfig | None:
    pm = _pm()
    try:
        text = pm._default_branch_text(owner, name, pm.policy.CONFIG_PATH)
        status = pm.policy._issue_status_config(text) if text is not None else None
    except PostMergeReadError:
        return None
    return status if status is not None and not status.error else None


def set_issue_status(
    repo: str, number: int, status: policy.IssueStatusConfig, state: str
) -> None:
    """Set issue `number`'s Work status field to `state` with one POST
    (write-status.mjs writeState). Raise `PostMergeWriteError` when `status`
    maps no option to `state`, the write fails, or GitHub keeps another
    option; no label stands in for a field that did not land."""
    pm = _pm()
    option = next((o for o, s in status.options if s == state), None)
    try:
        if option is None:
            raise PostMergeWriteError(f"maps no option to {state}")
        rows = pm._write(
            pm.policy.issue_status_write(repo, number, status.field_id, state),
            f"#{number} Work status",
        )
        kept = next(
            (
                json_object(r.get("single_select_option")).get("id")
                for r in map(json_object, json_array(rows))
                if r.get("issue_field_id") == status.field_id
            ),
            None,
        )
        if str(kept) != option:
            raise PostMergeWriteError(
                f"GitHub kept option {kept} for {state}, not {option}"
            )
    except PostMergeWriteError as exc:
        raise PostMergeWriteError(
            f"#{number} Work status not set to {state} ({exc})"
        ) from exc


def _hold_record(
    owner: str, name: str, number: int, status: policy.IssueStatusConfig
) -> None:
    """Set record `number`'s Work status field to `NEEDS_HUMAN_STATE`
    (`set_issue_status`), as file-demotion-issues.yml does: a failed
    write raises and is reported, with no label added in its place."""
    _pm().set_issue_status(f"{owner}/{name}", number, status, NEEDS_HUMAN_STATE)


def _status_unset(
    owner: str, name: str, number: int, status: policy.IssueStatusConfig
) -> bool:
    pol = _pm().policy
    data = pol._graphql(
        pol.ISSUE_STATUS_QUERY, f"#{number} Work status", o=owner, r=name, n=number
    )
    issue = json_object(json_object(data.get("repository")).get("issue"))
    values = json_object(issue.get("issueFieldValues")).get("nodes")
    if not is_json_array(values) or len(values) >= pol.FIELD_VALUE_PAGE:
        raise pol.PolicyReadError(f"#{number} Work status: no complete value list")
    field_id = str(status.field_id)
    return not any(
        json_object(json_object(v).get("field")).get("fullDatabaseId") == field_id
        for v in values
    )


__all__ = [
    "_body_line",
    "_demotes_run",
    "_demotion_issues",
    "_filer_notes",
    "_hold_record",
    "_issue_body",
    "_issue_status",
    "_lines",
    "_post_comment",
    "_quarantine_body",
    "_record_detail",
    "_recorded",
    "_same_run",
    "_set_bug_type",
    "_sighting",
    "_status_unset",
    "file_quarantines",
    "set_issue_status",
]
