"""Core dataclass state and low-level GitHub/GraphQL/file I/O for Reader."""

from __future__ import annotations

import contextlib
import importlib
import json
import os
import sys
from dataclasses import dataclass, field
from datetime import datetime, timedelta
from pathlib import Path
from types import ModuleType
from typing import Any

import babysit_merge_policy as merge_policy
from babysit_util import is_json_array, is_json_object, json_object
from babysit_verify_evidence_constants import (
    CLOSING_QUERY,
    COMMENT_PAGE_QUERY,
    COMMENT_PAGES,
    COMMITS_CAP,
    EMPTY_NAMED,
    HEAD_REFS_ENV,
    ISSUE_LISTS,
    LEGACY_FAILS_ENV,
    LISTING_ENV,
    LISTING_MAX_AGE,
    NOT_MODIFIED_RE,
    PAGE_NOT_JSON,
    REFS_MARK,
    REFS_QUERY,
    TOKEN_ENV,
)
from babysit_verify_evidence_models import (
    _CutShortError,
    _TransientError,
    _UnreadableError,
)


def _ve() -> ModuleType:
    return sys.modules.get("babysit_verify_evidence") or importlib.import_module(
        "babysit_verify_evidence"
    )


@dataclass(frozen=True)
class _GraphQLRequest:
    query: str
    number: int
    what: str
    missing: str | None = None
    env: dict[str, str] | None = None
    after: str | None = None


@dataclass
class _ReaderCore:
    repo: str
    branch: str
    now: datetime | None = None
    actions_token: str | None = field(
        default_factory=lambda: _ve().os.environ.get(TOKEN_ENV) or None
    )
    listing_path: str | None = field(
        default_factory=lambda: _ve().os.environ.get(LISTING_ENV) or None
    )
    head_refs_path: str | None = field(
        default_factory=lambda: _ve().os.environ.get(HEAD_REFS_ENV) or None
    )
    max_fails: int = merge_policy.MAX_VERIFY_FAILS
    earlier_fail_supersede: str = merge_policy.LATEST_PASS
    agent_identity: str | None = None
    baseline_file: str | None = None
    synced_copy_apps: tuple[int, ...] = ()
    synced_copy_branch: str | None = None
    listing_max_age: timedelta | None = LISTING_MAX_AGE
    _any_age: bool = False
    _artifacts: list[dict[str, Any]] | None = None
    _fetched_at: datetime | None = None
    _saved: bool = False
    _own: bool = False
    _base: tuple[datetime, list[dict[str, Any]]] | None = None
    listing_mode: str | None = None
    _listing_error: str | None = None
    _read_deadline: float | None = None
    _whole_paged: bool = False
    _page_transient: bool = False
    _near_expiry_spent: bool = False
    _over_counted: bool = False
    _near_expiry_reads: int = 0
    _artifact_reads: int = 0
    _overcount_mine: bool = False
    _empty_etag: str | None = None
    _empty_etag_looked: bool = False
    _runs: dict[int, str] = field(default_factory=dict)
    _started: dict[int, Any] = field(default_factory=dict)
    _created: dict[int, Any] = field(default_factory=dict)
    _updated: dict[int, Any] = field(default_factory=dict)
    _digests: dict[str, str | None] = field(default_factory=dict)
    _draft_judgments: dict[tuple[str, int], bool] = field(default_factory=dict)
    _draft_runs: dict[int, bool] = field(default_factory=dict)
    _fail_runs: dict[tuple[int, str], list[int]] = field(default_factory=dict)
    _counted: dict[int, bool] = field(default_factory=dict)
    _pulls: dict[int, dict[str, Any] | merge_policy.PolicyReadError] = field(
        default_factory=dict
    )
    _shared_runs: set[int] = field(default_factory=set)
    _on_branch: dict[str, bool] = field(default_factory=dict)
    _records: dict[tuple[int, str], dict[str, Any]] = field(default_factory=dict)
    fail_artifacts: dict[int, dict[str, list[tuple[int, str, Any]]]] = field(
        default_factory=dict
    )
    _mapped: dict[int, str] | None = None
    _humans: frozenset[int] | None = None
    _humans_at: datetime | None = None
    _logins: dict[str, int] | None = None
    _logins_at: datetime | None = None
    _list_blob: str | None = None
    _list_read: bool = False
    _list_copy: bool | None = None
    _list_standards: str | None = None
    _list_changed_at: str | None = None
    _list_changed_read: bool = False
    _task_list_value: Any = None
    _task_list_read: bool = False
    _task_list_at: datetime | None = None
    _split_children: dict[int, tuple[bool, tuple[datetime, ...]]] = field(
        default_factory=dict
    )
    _schedule_value: Any = None
    _schedule_read: bool = False
    _schedule_at: datetime | None = None
    _actions_issues: dict[int, tuple[Any, tuple[datetime, ...]]] = field(
        default_factory=dict
    )
    _own_agents: tuple[Any, datetime] | None = None
    _size_field: tuple[Any, datetime] | None = None
    _status_field: tuple[Any, datetime] | None = None
    _own_agent_issues: dict[int, tuple[Any, tuple[datetime, ...]]] = field(
        default_factory=dict
    )
    _briefed_issues: dict[int, tuple[bool, tuple[datetime, ...]]] = field(
        default_factory=dict
    )
    _hold_names: tuple[tuple[str, ...], tuple[str, ...], datetime] | None = None
    _sizes: dict[int, tuple[str | None, tuple[datetime, ...]]] = field(
        default_factory=dict
    )
    _patch_caps: dict[int, tuple[bool, tuple[datetime, ...]]] = field(
        default_factory=dict
    )
    _relinks: dict[int, dict[str, Any]] = field(default_factory=dict)
    _linked: dict[int, dict[str, Any]] = field(default_factory=dict)
    linked_issue: dict[int, Any] = field(default_factory=dict)
    legacy_path: str | None = field(
        default_factory=lambda: _ve().os.environ.get(LEGACY_FAILS_ENV) or None
    )
    _legacy_entries: list[dict[str, Any]] | None = None
    _legacy_loaded: bool = False
    _legacy_refs: dict[int, str] = field(default_factory=dict)
    _live_issues: dict[int, dict[Any, Any]] = field(default_factory=dict)
    _pass_runs: dict[int, dict[str, Any]] = field(default_factory=dict)
    _closing_refs: dict[int, dict[str, Any]] = field(default_factory=dict)
    _head_passes: dict[int, list[tuple[int, str, Any]]] = field(default_factory=dict)
    index_reads: int = 0

    def configure(self, config: merge_policy.PipelineConfig) -> None:
        """Judge under `config` from here on (`reader_settings`)."""
        for name, value in _ve().reader_settings(config).items():
            setattr(self, name, value)

    def _env(self) -> dict[str, str] | None:
        return {"GH_TOKEN": self.actions_token} if self.actions_token else None

    def _actions_once(
        self, args: list[str], label: str, timeout_seconds: float | None = None
    ) -> Any:
        """`_actions` for a caller that reads again after `LISTING_WAITS`."""
        with _ve().single_attempt():
            return self._actions(args, label, timeout_seconds)

    def _actions(
        self, args: list[str], label: str, timeout_seconds: float | None = None
    ) -> Any:
        """A read the Actions API answers, under the Actions token when set;
        `None` keeps gh's default timeout."""
        ve = _ve()
        try:
            proc = ve.postmerge.gh_capture(
                args, timeout_seconds=timeout_seconds, env_overrides=self._env()
            )
        except (RuntimeError, ValueError, OSError) as exc:
            raise _UnreadableError(f"{label}: {exc}") from exc
        if proc.returncode != 0:
            detail = f"{label}: {(proc.stderr or '').strip() or proc.returncode}"
            if not ve._transient(detail):
                raise _UnreadableError(detail)
            text = detail.casefold()
            cut = PAGE_NOT_JSON.search(text) or "unexpected end of json input" in text
            raise (_CutShortError if cut else _TransientError)(detail)
        try:
            return json.loads(proc.stdout) if proc.stdout.strip() else None
        except ValueError as exc:
            raise _CutShortError(f"{label}: {exc}") from exc

    def _api_object(
        self, path: str, deadline: float, empty_etag: str | None = None
    ) -> tuple[dict[str, Any], dict[str, str]] | int | None:
        """The JSON object at `path` and its headers, read again after
        `LISTING_WAITS` while time is left when the read fails transiently
        (`_transient`) or its body is cut short; the HTTP status of any other
        failed answer (None without one), or None once the waits or the time
        run out, with `_page_transient` set when the last read was one of
        those. With `empty_etag` (`_seed_empty_etag`) the read is conditional
        and a 304 is `EMPTY_NAMED`."""
        ve = _ve()
        self._page_transient = False
        conditional = ["-H", f"If-None-Match: {empty_etag}"] if empty_etag else []
        for wait in (*ve.LISTING_WAITS, None):
            left = deadline - ve._listing_clock()
            if left <= 0:
                return None
            self._page_transient = False
            try:
                with ve.single_attempt():
                    proc, headers = ve.gh_api_with_headers(
                        ["api", *conditional, path],
                        timeout_seconds=left,
                        env_overrides=self._env(),
                    )
            except (RuntimeError, ValueError, OSError):
                return None
            if proc.returncode == 0:
                try:
                    return json_object(json.loads(proc.stdout)), headers
                except ValueError:
                    pass
            else:
                detail = (proc.stderr or "").strip()
                if conditional and NOT_MODIFIED_RE.search(detail):
                    return dict(EMPTY_NAMED, artifacts=[]), headers
                if not ve._transient(detail):
                    return ve.gh_http_status(detail)
            self._page_transient = True
            if wait is None or deadline - ve._listing_clock() - wait <= 0:
                return None
            ve._listing_sleep(wait)
        return None

    def _beside(self, suffix: str) -> Path | None:
        """The job's note file `suffix` names beside `listing_path`, for the
        job's later Readers; None with no `listing_path`."""
        if not self.listing_path:
            return None
        return Path(f"{self.listing_path}{suffix}")

    def _read_beside(self, suffix: str) -> str | None:
        """The stripped text of the note file `suffix` names (`_beside`), or
        None when there is none to read."""
        path = self._beside(suffix)
        if path is None:
            return None
        try:
            return path.read_text(encoding="utf-8").strip()
        except OSError:
            return None

    @staticmethod
    def _replace_text(path: Path, text: str) -> None:
        """Best effort: `text` written to `path` through a temporary file
        beside it, so no reader sees it half written."""
        tmp = path.with_name(f"{path.name}.{os.getpid()}.tmp")
        with contextlib.suppress(OSError):
            tmp.write_text(text, encoding="utf-8")
            os.replace(tmp, path)

    def _graphql(self, *args: Any, **kwargs: Any) -> dict[str, Any]:
        """The query's `repository`, read under `env`'s token when given,
        with `after` as the `$after` cursor when given. A
        NOT_FOUND for `missing` alone (`merge_policy.names_nothing`), which
        gh exits nonzero on, reads as `missing` an empty object, so a null
        there without that error stays apart; any other error raises
        `_Unreadable`."""
        req = _GraphQLRequest(*args, **kwargs)
        ve = _ve()
        owner, _, name = self.repo.partition("/")
        cmd = ["api", "graphql", "-f", f"query={req.query}"]
        cmd += ["-f", f"o={owner}", "-f", f"r={name}", "-F", f"n={req.number}"]
        if req.after is not None:
            cmd += ["-f", f"after={req.after}"]
        try:
            proc = (
                ve.postmerge.gh_capture(cmd, env_overrides=req.env)
                if req.env
                else ve.postmerge.gh_capture(cmd)
            )
        except (RuntimeError, ValueError, OSError) as exc:
            raise _UnreadableError(f"#{req.number} {req.what}: {exc}") from exc
        if req.missing and ve.merge_policy.names_nothing(proc.stdout, req.missing):
            return {req.missing: {}}
        if proc.returncode != 0:
            raise _UnreadableError(
                f"#{req.number} {req.what}: {(proc.stderr or '').strip()}"
            )
        try:
            payload = json_object(json.loads(proc.stdout))
        except ValueError as exc:
            raise _UnreadableError(f"#{req.number} {req.what}: {exc}") from exc
        if payload.get("errors"):
            raise _UnreadableError(f"#{req.number}: the {req.what} could not be read")
        repository = json_object(payload.get("data")).get("repository")
        if not is_json_object(repository):
            raise _UnreadableError(
                f"#{req.number}: the {req.what} answer has no repository"
            )
        return repository

    def _whole_comments(
        self,
        number: Any,
        first: Any,
        subject: str,
        env: dict[str, str] | None = None,
    ) -> Any:
        """Issue `number`'s comments from `first`, the first page a read
        returned, with up to COMMENT_PAGES - 1 more pages appended, as
        resolve-pr.mjs wholeComments reads them. A list that stays short (no
        next cursor, or a page that adds nothing) comes back short for the
        caller's own whole-list check; past the cap, or on a failed page
        read, raises `_Unreadable`."""
        first = json_object(first)
        nodes, total = first.get("nodes"), first.get("totalCount")
        if not is_json_array(nodes) or type(total) is not int:
            return first
        cap = COMMENT_PAGES * 100
        if total > cap:
            raise _UnreadableError(
                f"#{number}: {subject} has {total} comments, more than the "
                f"{cap} ({COMMENT_PAGES} pages) this read takes"
            )
        nodes, page, pages = list(nodes), first, 1
        while len(nodes) < total and pages < COMMENT_PAGES and type(number) is int:
            info = json_object(page.get("pageInfo"))
            cursor = info.get("endCursor")
            if info.get("hasNextPage") is not True or not isinstance(cursor, str):
                break
            issue = json_object(
                self._graphql(
                    COMMENT_PAGE_QUERY, number, "comments", env=env, after=cursor
                ).get("issue")
            )
            page = json_object(issue.get("comments"))
            more = page.get("nodes")
            if issue.get("number") != number or not is_json_array(more) or not more:
                break
            nodes += more
            pages += 1
        return first | {"nodes": nodes}

    def _closing_issues(self, number: int) -> dict[Any, Any]:
        """The PR's closing issues in this repository now, each with its
        body's lastEditedAt, read as the resolver reads them
        (closingIssuesReferences, first 10), or, when it closes none, the one
        issue its body's `Refs:` lines name (`merge_policy.refs_issue`)."""
        ve = _ve()
        pull = self._linked.pop(number, None) or json_object(
            self._graphql(CLOSING_QUERY, number, "closing issues").get("pullRequest")
        )
        refs = json_object(pull.get("closingIssuesReferences"))
        nodes = refs.get("nodes")
        if not is_json_array(nodes) or refs.get("totalCount") != len(nodes):
            raise _UnreadableError(f"#{number}: the closing issues could not be read")
        self._closing_refs[number] = {
            "totalCount": len(nodes),
            "nodes": [
                {
                    "number": json_object(node).get("number"),
                    "repository": {
                        "nameWithOwner": json_object(
                            json_object(node).get("repository")
                        ).get("nameWithOwner")
                    },
                }
                for node in nodes
            ],
        }
        if refs.get("totalCount") == 0:
            named, _ = ve.merge_policy.refs_issue(pull.get("body"))
            if named is not None:
                node = self._graphql(
                    REFS_QUERY, named, "Refs issue", "issueOrPullRequest"
                ).get("issueOrPullRequest")
                if not is_json_object(node):
                    raise _UnreadableError(f"#{named}: the Refs issue answer is empty")
                nodes = (
                    [node | {REFS_MARK: True}]
                    if node.get("__typename") == "Issue"
                    else []
                )
        live = {
            node.get("number"): node
            for node in map(json_object, nodes)
            if json_object(node.get("repository")).get("nameWithOwner") == self.repo
        }
        live = {
            n: issue
            | {"comments": self._whole_comments(n, issue.get("comments"), "the issue")}
            for n, issue in live.items()
        }
        for issue in live.values():
            for part in ISSUE_LISTS:
                listed = json_object(issue.get(part))
                if not is_json_array(listed.get("nodes")) or listed.get(
                    "totalCount"
                ) != len(listed["nodes"]):
                    raise _UnreadableError(
                        f"#{issue.get('number')}: its {part} could not be read"
                    )
        return live

    def _pull(self, number: int) -> dict[str, Any]:
        """Pull request `number`'s REST record, read once per `Reader`; a
        failed read raises its `PolicyReadError` again on every call."""
        mp = _ve().merge_policy
        if number not in self._pulls:
            try:
                self._pulls[number] = mp.pull_request(self.repo, number)
            except mp.PolicyReadError as exc:
                self._pulls[number] = exc
        pull = self._pulls[number]
        if isinstance(pull, mp.PolicyReadError):
            raise pull
        return pull

    def _commits(self, number: int, head: str) -> set[str]:
        ve = _ve()
        try:
            commits = ve.pull_request_commits_once(
                self.repo,
                number,
                head,
                lambda: ve.postmerge._paginated(
                    f"repos/{self.repo}/pulls/{number}/commits?per_page=100",
                    f"#{number} commits",
                ),
            )
        except ve.postmerge.PostMergeReadError as exc:
            raise _UnreadableError(str(exc)) from exc
        if len(commits) >= COMMITS_CAP:
            raise _UnreadableError(
                f"#{number} lists {len(commits)} commits, the API cap"
            )
        return {str(c.get("sha")) for c in commits}


__all__ = ["_ReaderCore"]
