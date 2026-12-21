"""The issue, field and comment fakes the own-agent trust tests share: the
actors and timestamps, the patch-cap stop and label builders, a fake `gh`
answering every read `Reader._trusted_spec` makes, and `judge`, which runs
the gate against it.
"""

from __future__ import annotations

import base64
import json
import pathlib
import subprocess
import sys
from dataclasses import dataclass
from typing import Any
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_merge_policy_gh as policy_gh
import babysit_postmerge as postmerge
import babysit_tracker_binding as tracker_binding
import babysit_verify_evidence as ve

GITHUB_ROOT = pathlib.Path(__file__).resolve().parents[6] / ".github"
ISSUE_STATUS_EVENTS = GITHUB_ROOT / "scripts/lib/issue-status-events.mjs"
REPO = "example-org/example-repo"
ISSUE = 7
MAIN_TIP = "a" * 40
IDENTITY = "agent-lanes[bot]"
APP_ID = 337595936
OTHER_BOT_ID = 555
HUMAN_ID = 100
OUTSIDER_ID = 999
ACTIONS_ID = 41898282
APP = {"__typename": "Bot", "login": "agent-lanes", "databaseId": APP_ID}
OTHER_BOT = {"__typename": "Bot", "login": "other", "databaseId": OTHER_BOT_ID}
ACTIONS = {"__typename": "Bot", "login": "github-actions", "databaseId": ACTIONS_ID}
HUMAN = {"__typename": "User", "login": "human-100", "databaseId": HUMAN_ID}
OUTSIDER = {"__typename": "User", "login": "drive-by", "databaseId": OUTSIDER_ID}
EDITED = "2026-11-10T00:00:00Z"
SIZE_FIELD = 501
OTHER_FIELD = 502
SMALL, MEDIUM, LARGE, UNMAPPED = 11, 12, 13, 14
CONFIG = f"""\
models:
  issue-dimensions:
    fields:
      size:
        field-id: {SIZE_FIELD}
        options:
          "{SMALL}": small
          "{MEDIUM}": medium
          "{LARGE}": large
"""
ACTORS = {
    "version": 1,
    "actors": [
        {"id": HUMAN_ID, "login": "human-100", "kind": "human"},
        {"id": APP_ID, "login": IDENTITY, "kind": "bot"},
    ],
}


OUTCOME = "<!-- work-resolve-issue outcome=intake -->"
STOP_LINE = "The work-resolve-issue lane stopped on this issue (`scan-refused-patch`):"
BEFORE, STOPPED, AFTER = (
    "2026-11-10T01:00:00Z",
    "2026-11-10T02:00:00Z",
    "2026-11-10T03:00:00Z",
)


def stop_comment(
    at: str = STOPPED,
    user: int | None = APP_ID,
    marker: str = OUTCOME,
    line: str = STOP_LINE,
    eol: str = "\n",
) -> dict[str, Any]:
    body = f"{marker}{eol}{line}{eol}{eol}The patch was over the cap."
    return {"user": {"id": user}, "body": body, "created_at": at}


def ready_added(
    at: str, actor: int | None = HUMAN_ID, label: str = "agent-ready"
) -> dict[str, Any]:
    return {
        "event": "labeled",
        "label": {"name": label},
        "actor": {"id": actor},
        "created_at": at,
    }


def field_event(
    actor: dict[str, Any] | None,
    kind: str = "IssueFieldAddedEvent",
    field: int = SIZE_FIELD,
) -> dict[str, Any]:
    return {
        "__typename": kind,
        "actor": actor,
        "issueField": {"fullDatabaseId": str(field)},
    }


@dataclass(frozen=True)
class FakeGitHubState:
    issue: dict[str, Any]
    option: int | None
    events: list[dict[str, Any]]
    rules: dict[str, Any]
    fail: str | None
    config: str
    comments: list[dict[str, Any]] | None = None
    issue_events: list[dict[str, Any]] | None = None
    briefed: list[dict[str, Any]] | None = None


class FakeGitHub:
    """Answers the default branch, the trusted-actor list, admission's rules,
    the pipeline config, the issue, its field values and its field events. A
    name in `fail` answers that read with a server error; with `config_absent`
    the pipeline config is not on the default branch."""

    binding: str | None = None
    config_absent = False

    def __init__(self, state: FakeGitHubState):
        self.briefed = state.briefed or []
        self.comments = state.comments or []
        self.issue_events = state.issue_events or []
        self.issue = state.issue
        self.option = state.option
        self.events = state.events
        self.rules = state.rules
        self.fail = state.fail
        self.config = state.config
        self.reads: dict[str, int] = {}
        self.tokens: dict[str, Any] = {}

    def comment_page(self, start: int) -> dict[str, Any]:
        """The briefed comments from `start`, 100 to a page, the cursor the
        next page's start."""
        end = start + 100
        return {
            "totalCount": len(self.briefed),
            "pageInfo": {"hasNextPage": end < len(self.briefed), "endCursor": str(end)},
            "nodes": self.briefed[start:end],
        }

    def served(
        self, name: str, args: list[str], kwargs: dict[str, Any], answer: Any
    ) -> Any:
        self.reads[name] = self.reads.get(name, 0) + 1
        self.tokens[name] = kwargs.get("env_overrides")
        if self.fail == name:
            return subprocess.CompletedProcess(args, 1, "", "gh: boom (HTTP 502)")
        return subprocess.CompletedProcess(args, 0, json.dumps(answer), "")

    def field_values(self) -> list[dict[str, Any]]:
        """Each field's value the events leave, as `issueFieldValues` nodes."""
        values: dict[object, str] = {}
        for event in self.events:
            issue_field: dict[str, Any] = event.get("issueField") or {}
            field: object = issue_field.get("fullDatabaseId")
            value = event.get("newValue", event.get("value"))
            if event["__typename"] == "IssueFieldRemovedEvent":
                values.pop(field, None)
            elif isinstance(value, str):
                values[field] = value
        return [
            {"name": value, "field": {"fullDatabaseId": field}}
            for field, value in values.items()
        ]

    def _ok(self, args: list[str], answer: Any) -> subprocess.CompletedProcess[str]:
        return subprocess.CompletedProcess(args, 0, json.dumps(answer), "")

    def _serve_graphql(
        self, args: list[str], kwargs: dict[str, Any]
    ) -> subprocess.CompletedProcess[str]:
        if f"query={ve.SPLIT_CHILD_QUERY}" in args:
            return self._ok(args, {"data": {"repository": {"issue": {"parent": None}}}})
        if f"query={ve.ACTIONS_ISSUE_QUERY}" in args:
            return self._ok(args, {"data": {"repository": {"issue": self.issue}}})
        if f"query={ve.OWN_AGENT_ISSUE_QUERY}" in args:
            return self.served(
                "issue", args, kwargs, {"data": {"repository": {"issue": self.issue}}}
            )
        if f"query={ve.BRIEFED_ISSUE_QUERY}" in args:
            issue = self.issue | {"comments": self.comment_page(0)}
            return self.served(
                "briefed", args, kwargs, {"data": {"repository": {"issue": issue}}}
            )
        if f"query={ve.COMMENT_PAGE_QUERY}" in args:
            after = next(a for a in args if a.startswith("after="))
            page = self.comment_page(int(after.removeprefix("after=")))
            answer = {
                "data": {"repository": {"issue": {"number": ISSUE, "comments": page}}}
            }
            return self.served("comment-page", args, kwargs, answer)
        if f"query={ve.merge_policy.ISSUE_STATUS_QUERY}" in args:
            nodes = {
                "issueFieldValues": {"nodes": self.field_values()},
                "timelineItems": {"nodes": self.events},
            }
            return self.served(
                "events", args, kwargs, {"data": {"repository": {"issue": nodes}}}
            )
        raise AssertionError(f"unexpected query: {args}")

    def _serve_issue_rest(
        self, args: list[str], kwargs: dict[str, Any]
    ) -> subprocess.CompletedProcess[str] | None:
        if f"repos/{REPO}/issues/{ISSUE}/comments?per_page=100" in args:
            return self.served("comments", args, kwargs, [self.comments])
        if f"repos/{REPO}/issues/{ISSUE}/events?per_page=100" in args:
            return self.served("issue-events", args, kwargs, [self.issue_events])
        if any(a == f"repos/{REPO}/issues/{ISSUE}/issue-field-values" for a in args):
            assert f"X-GitHub-Api-Version: {ve.merge_policy.FIELD_API_VERSION}" in args
            rows = [
                {"issue_field_id": OTHER_FIELD, "single_select_option": {"id": SMALL}}
            ]
            if self.option is not None:
                rows.append(
                    {
                        "issue_field_id": SIZE_FIELD,
                        "single_select_option": {"id": self.option},
                    }
                )
            return self.served("values", args, kwargs, rows)
        return None

    def _serve_contents(
        self, args: list[str], kwargs: dict[str, Any]
    ) -> subprocess.CompletedProcess[str] | None:
        if args == [
            "api",
            f"repos/{REPO}/contents/{ve.merge_policy.CONFIG_PATH}?ref={MAIN_TIP}",
        ]:
            if self.config_absent:
                return subprocess.CompletedProcess(
                    args, 1, "", "gh: Not Found (HTTP 404)"
                )
            content = base64.b64encode(self.config.encode()).decode()
            return self.served(
                "config",
                args,
                kwargs,
                {"type": "file", "encoding": "base64", "content": content},
            )
        if self.config_absent and args == [
            "api",
            f"repos/{REPO}/contents?ref={MAIN_TIP}",
        ]:
            return self._ok(args, [])
        for a in args:
            if a.startswith(f"repos/{REPO}/contents/{ve.ADMISSION_RULES_PATH}?"):
                return self.served("rules", args, kwargs, self.rules)
            if a.startswith(f"repos/{REPO}/contents/{ve.TRUSTED_ACTORS_PATH}?"):
                if "Accept: application/vnd.github.raw" in args:
                    return self._ok(args, ACTORS)
                content = base64.b64encode(json.dumps(ACTORS).encode()).decode()
                return self._ok(
                    args, {"type": "file", "encoding": "base64", "content": content}
                )
            if a.startswith(f"repos/{REPO}/contents/{ve.RECURRING_SCHEDULE_PATH}?"):
                return self._ok(args, {"items": []})
        return None

    def _serve_binding_or_team(
        self, args: list[str]
    ) -> subprocess.CompletedProcess[str] | None:
        if f"repos/{REPO}/contents/{tracker_binding.YAML_PATH}" in args:
            if self.fail == "binding":
                return subprocess.CompletedProcess(
                    args, 1, "", "gh: Server Error (HTTP 502)"
                )
            if self.binding is None:
                return subprocess.CompletedProcess(
                    args, 1, "", "gh: Not Found (HTTP 404)"
                )
            return subprocess.CompletedProcess(args, 0, self.binding, "")
        team = f"repos/{REPO}/contents/{ve.merge_policy.repo_config.YAML_CONFIG_PATH}?"
        if any(a.startswith(team) for a in args):
            return subprocess.CompletedProcess(args, 1, "", "gh: Not Found (HTTP 404)")
        return None

    def __call__(
        self, args: list[str], **kwargs: Any
    ) -> subprocess.CompletedProcess[str]:
        if args == ["api", f"repos/{REPO}"]:
            return self._ok(args, {"default_branch": "main"})
        if args == ["api", f"repos/{REPO}/git/ref/heads/main"]:
            return self._ok(
                args,
                {
                    "ref": "refs/heads/main",
                    "object": {"sha": MAIN_TIP, "type": "commit"},
                },
            )
        if args[:2] == ["api", "graphql"]:
            return self._serve_graphql(args, kwargs)
        res = (
            self._serve_issue_rest(args, kwargs)
            or self._serve_contents(args, kwargs)
            or self._serve_binding_or_team(args)
        )
        if res is not None:
            return res
        raise AssertionError(f"unexpected gh call: {args}")


def recorded(author: dict[str, Any]) -> dict[str, Any]:
    return {
        "number": ISSUE,
        "author_login": author["login"],
        "author_id": author["databaseId"],
        "author_type": author["__typename"],
        "last_edited_at": None,
        "editor_login": None,
        "editor_id": None,
        "editor_type": None,
        "spec_comments": [],
    }


@dataclass(frozen=True)
class _JudgeSpec:
    author: dict[str, Any] | None = None
    editor: dict[str, Any] | None = None
    body: str = "## Done when\n\n- [ ] The thing is done.\n"
    labels: list[str] | None = None
    labels_total: int | None = None
    option: int | None = SMALL
    events: list[dict[str, Any]] | None = None
    rules: dict[str, Any] | None = None
    fail: str | None = None
    config: str = CONFIG
    identity: str | None = IDENTITY
    comments: list[dict[str, Any]] | None = None
    issue_events: list[dict[str, Any]] | None = None
    briefed: list[dict[str, Any]] | None = None


def judge(**kwargs: Any) -> tuple[bool, FakeGitHub]:
    spec = _JudgeSpec(**kwargs)
    author = APP if spec.author is None else spec.author
    names = ["source: improvement"] if spec.labels is None else spec.labels
    issue = {
        "title": "Tidy the thing",
        "body": spec.body,
        "author": author,
        "lastEditedAt": EDITED if spec.editor else None,
        "editor": spec.editor,
        "labels": {
            "totalCount": len(names)
            if spec.labels_total is None
            else spec.labels_total,
            "nodes": [{"name": name} for name in names],
        },
    }
    fake = FakeGitHub(
        FakeGitHubState(
            issue=issue,
            option=spec.option,
            events=[field_event(APP)] if spec.events is None else spec.events,
            rules={"task-list": "- [ ] "} if spec.rules is None else spec.rules,
            fail=spec.fail,
            config=spec.config,
            comments=spec.comments,
            issue_events=spec.issue_events,
            briefed=spec.briefed,
        )
    )
    with (
        mock.patch.dict("os.environ", {}, clear=False) as env,
        mock.patch.object(postmerge, "gh_capture", side_effect=fake),
        mock.patch.object(policy_gh, "gh_capture", side_effect=fake),
    ):
        env.pop("BABYSIT_RUN_CACHE", None)
        reader = ve.Reader(
            REPO,
            "main",
            agent_identity=spec.identity,
            actions_token="actions-token",  # noqa: S106 -- dummy test token
        )
        return reader._trusted_spec({"linked_issues": [recorded(author)]}), fake


def issue_status_events_fold() -> str:
    """issue-status-events.mjs's field-event fold (`eventsFrom`, `settersOf`)
    as module-local source for node parity tests."""
    source = ISSUE_STATUS_EVENTS.read_text(encoding="utf-8")
    return source[
        source.index("function eventsFrom(nodes) {") : source.index(
            "export const ISSUE_PAGE_SIZE = 25;"
        )
    ]
