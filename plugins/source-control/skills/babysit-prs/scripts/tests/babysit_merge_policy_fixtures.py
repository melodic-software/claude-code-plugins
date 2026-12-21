"""Shared fixtures, fakes, and mixins for `test_babysit_merge_policy_*` and `test_babysit_issue_status`."""

from __future__ import annotations

import base64
import contextlib
import io
import json
import os
import pathlib
import re
import subprocess
import sys
import unittest
from datetime import UTC, datetime
from typing import Any, ClassVar
from unittest import mock

_TESTS_DIR = str(pathlib.Path(__file__).resolve().parent)
_SCRIPTS_DIR = str(pathlib.Path(__file__).resolve().parent.parent)


def ensure_test_paths() -> None:
    for path in (_SCRIPTS_DIR, _TESTS_DIR):
        if path not in sys.path:
            sys.path.insert(0, path)


def clear_git_env() -> None:
    """Drop inherited git hook variables before importing `babysit_gh` or `policy`."""
    for leaked in (
        "GIT_DIR",
        "GIT_WORK_TREE",
        "GIT_INDEX_FILE",
        "GIT_COMMON_DIR",
        "GIT_PREFIX",
        "GIT_OBJECT_DIRECTORY",
        "GIT_CONFIG",
    ):
        os.environ.pop(leaked, None)
    os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
    os.environ["GIT_CONFIG_NOSYSTEM"] = "1"


ensure_test_paths()
clear_git_env()

import babysit_merge_policy as policy  # noqa: E402
import babysit_merge_policy_config as policy_config  # noqa: E402
import babysit_merge_policy_dependabot as policy_dependabot  # noqa: E402
import babysit_merge_policy_eligibility as policy_eligibility  # noqa: E402
import babysit_merge_policy_gh as policy_gh  # noqa: E402
import babysit_merge_policy_lane as policy_lane  # noqa: E402
import babysit_merge_policy_queue as policy_queue  # noqa: E402
import babysit_merge_policy_standards as policy_standards  # noqa: E402
import babysit_postmerge  # noqa: E402

_MODULE_PATCH_STACK: list[contextlib.ExitStack] = []


def start_policy_module() -> None:
    patches = contextlib.ExitStack()
    patches.enter_context(
        mock.patch.object(babysit_postmerge, "_role_label", return_value="needs-human")
    )
    patches.enter_context(
        mock.patch.object(
            babysit_postmerge,
            "_merge_hold_labels",
            return_value=policy.MERGE_HOLD_LABELS,
        )
    )
    patches.enter_context(
        mock.patch.object(babysit_postmerge, "_hold_states", return_value=())
    )
    _MODULE_PATCH_STACK.append(patches)


def stop_policy_module() -> None:
    _MODULE_PATCH_STACK.pop().close()


REPO = "owner/repo"
SHA = "a" * 40
MAIN_SHA = "c" * 40
CONFIG_SHA = "d" * 40
IDENTITY = "agent-lanes[bot]"
OPERATOR = "operator"
PR_CREATED = "2026-10-12T12:00:00Z"
DEMOTION_BODY = (
    "<!-- babysit-merge-demotion sha=" + "b" * 40 + " signal=dispatch -->\nPR #5"
)
REVERT_BODY = (
    "<!-- babysit-merge-demotion sha=" + "b" * 40 + " signal=revert -->\n"
    "- Reverted pull request: https://github.com/o/r/pull/5"
)

PIPELINE = """\
merge:
  rung: C2
  authority: local-babysit
  agent-identity: agent-lanes[bot]
  diff-check:
    denied-paths: [".github/**", "docs/conventions/pr-pipeline.yaml"]
    max-changed-lines: 200
"""
LANE_PIPELINE = PIPELINE.replace("local-babysit", "pr-merge").replace(
    "  diff-check:",
    "  report-only: true\n  require-verifier-verdict: true\n  diff-check:",
)
SOURCE_CONTROL = "babysit_loop_merge: c2-mechanical\n"
TEAM_YAML = "docs/conventions/source-control.yaml"
UNSET_YAML = (TEAM_YAML, policy.tracker_binding.YAML_PATH)
STANDARDS_SHA = "5" * 40
STANDARDS_REPO = "example-org/standards"
OPTED_IN = (
    f"trusted_actors_source: standards\n{policy.STANDARDS_REPO_KEY}: {STANDARDS_REPO}\n"
)
STANDARDS_HEAD = {"ref": "refs/heads/main", "object": {"sha": STANDARDS_SHA}}
dependabot = policy.dependabot
NEXT_STANDARDS_REPO = "example-org/standards-next"

LANE_DENIED = (
    ".github/**",
    "docs/conventions/**",
    "plugins/source-control/skills/babysit-prs/**",
    ".claude/**",
    "plugins/*/skills/**",
    "plugins/*/agents/**",
)
ISSUE_HOLDS = ("needs-human", "needs-owner-decision", "needs-reporter-info")

ISSUE = 40
ENABLED_AT = "2026-10-10T00:00:00Z"
IDENTITY_ONLY = {
    "hosts": {
        "github.com": [
            {
                "login": IDENTITY,
                "active": True,
                "host": "github.com",
                "state": "success",
            }
        ]
    }
}
PROMOTED = policy.Promotion(dict.fromkeys(policy.PROMOTABLE_CELLS, "promoted"), None)

GREEN_HEAD = "c" * 40
MAIN_TIP = "d" * 40
GREEN_RUNS_PATH = f"repos/{REPO}/actions/workflows/pr-require-checks.yml/runs"
NOW = datetime.fromisoformat("2026-11-02T12:00:00Z")

OWNER_LOGIN = "kyle-sexton"
OWNER_ID = 153232337
ADOPT_NOW = datetime(2026, 10, 12, 12, tzinfo=UTC)
IDLE = "2026-10-11T11:00:00Z"
FRESH = "2026-10-11T13:00:00Z"
NOW_ISH = "2026-10-11T14:00:00Z"
REMOVED = "2026-10-11T13:30:00Z"
SEEN = "2026-10-11T12:50:00Z"
HEAD = "c" * 40
DEPENDABOT_EMAIL = "49699333+dependabot[bot]@users.noreply.github.com"


def _validate_options(options: dict[str, Any], allowed: frozenset[str]) -> None:
    unknown = set(options) - allowed
    if unknown:
        raise TypeError(f"unexpected option(s): {sorted(unknown)}")


def standards_cleared(case: unittest.TestCase) -> None:
    for cache in ("_READS_STANDARDS", "_STANDARDS_SHA", "_STANDARDS_TEXT"):
        case.enterContext(
            mock.patch.object(
                policy_standards, cache, type(getattr(policy_standards, cache))()
            )
        )


def serve_policy(
    gh: Any, sha: str, answer: Any, standards: str = STANDARDS_REPO
) -> None:
    """Make REPO's team YAML at `sha` name `standards`, whose main is
    STANDARDS_SHA and whose Dependabot policy answers `answer` (text, a
    payload or an HTTP status)."""
    gh.rest[f"repos/{REPO}/contents/{TEAM_YAML}?ref={sha}"] = file_payload(
        f"{policy.STANDARDS_REPO_KEY}: {standards}\n"
    )
    gh.rest[f"repos/{standards}/git/ref/heads/main"] = STANDARDS_HEAD
    gh.rest[
        f"repos/{standards}/contents/{dependabot.STANDARDS_POLICY}?ref={STANDARDS_SHA}"
    ] = file_payload(answer) if isinstance(answer, str) else answer
    gh.rest[f"repos/{standards}/contents?ref={STANDARDS_SHA}"] = []


def ok(payload: Any) -> subprocess.CompletedProcess[str]:
    return subprocess.CompletedProcess([], 0, json.dumps(payload), "")


def http_error(status: int) -> subprocess.CompletedProcess[str]:
    return subprocess.CompletedProcess([], 1, "", f"gh: request failed (HTTP {status})")


def file_payload(text: str) -> dict[str, Any]:
    return {
        "type": "file",
        "encoding": "base64",
        "content": base64.encodebytes(text.encode()).decode(),
    }


class RawText(str):
    """A REST answer that is a file's own text: a raw-media-type read. gh prints
    it as it is, except that it writes control characters other than tab and the
    line ends as `^` and a letter when the media type ends in `+json`."""

    def printed(self, args: list[str]) -> str:
        if not any(a.startswith("Accept:") and a.endswith("+json") for a in args):
            return str(self)
        return re.sub(
            "[^\t\n\v\r -\x7f\xa0-\U0010ffff]",
            lambda found: "^" + chr(ord(found[0]) % 0x80 + 0x40),
            self,
        )


class Answers(list):
    """REST answers given one per call, in order; the last repeats."""


TIMEOUT = object()


class GhFake:
    """A gh seam answering REST endpoints and named GraphQL operations.

    `rest` maps an endpoint to a payload, a `RawText` printed as it is, or to
    an int HTTP status for a failure. `graphql` maps an operation name to a
    payload or to a callable of the query's string variables, which may return a
    whole gh result. Any other call fails the test, except a read of a
    `UNSET_YAML` file no test set: that file is absent from a readable tree.
    """

    def __init__(self) -> None:
        self.rest: dict[str, Any] = {}
        self.graphql: dict[str, Any] = {}
        self.calls: list[list[str]] = []

    def _answer_graphql(self, args: list[str]) -> subprocess.CompletedProcess[str]:
        query = next(a for a in args if a.startswith("query="))
        variables = dict(
            a.split("=", 1)
            for a in args[2:]
            if a not in ("-f", "-F") and not a.startswith("query=")
        )
        for name, answer in self.graphql.items():
            if f"query {name}" in query:
                if isinstance(answer, int):
                    return http_error(answer)
                got = answer(variables) if callable(answer) else answer
                return (
                    got
                    if isinstance(got, subprocess.CompletedProcess)
                    else ok({"data": got})
                )
        raise AssertionError(f"unexpected graphql call: {query[:80]}")

    def _missing_rest_response(
        self, args: list[str], endpoint: str
    ) -> subprocess.CompletedProcess[str]:
        for unset in UNSET_YAML:
            prefix, _, ref = endpoint.partition(f"/contents/{unset}?ref=")
            if ref:
                self.rest.setdefault(f"{prefix}/contents?ref={ref}", [])
                return http_error(404)
        raise AssertionError(f"unexpected gh call: {args}")

    def _answer_rest(self, args: list[str]) -> subprocess.CompletedProcess[str]:
        endpoint = args[1]
        if endpoint not in self.rest:
            return self._missing_rest_response(args, endpoint)
        answer = self.rest[endpoint]
        if isinstance(answer, Answers):
            answer = answer.pop(0) if len(answer) > 1 else answer[0]
        if answer is TIMEOUT:
            raise RuntimeError(f"gh api {endpoint} timed out after 60s")
        if isinstance(answer, int):
            return http_error(answer)
        if isinstance(answer, RawText):
            return subprocess.CompletedProcess([], 0, answer.printed(args), "")
        return ok([answer] if "--paginate" in args else answer)

    def __call__(
        self, args: list[str], *, binary: bool = False, **_: Any
    ) -> subprocess.CompletedProcess[Any]:
        """One answer, its output as `run_command` returns it: bytes as they
        are with `binary`, else text with each line end as a newline."""
        proc = self._answer(args)
        out = (
            proc.stdout.encode("utf-8", "surrogateescape")
            if binary
            else proc.stdout.replace("\r\n", "\n").replace("\r", "\n")
        )
        return subprocess.CompletedProcess(args, proc.returncode, out, proc.stderr)

    def _answer(self, args: list[str]) -> subprocess.CompletedProcess[str]:
        self.calls.append(args)
        if args[:2] == ["api", "graphql"]:
            return self._answer_graphql(args)
        return self._answer_rest(args)

    def install(self, case: unittest.TestCase) -> GhFake:
        patcher = mock.patch.object(policy_gh, "gh_capture", self)
        patcher.start()
        case.addCleanup(patcher.stop)
        return self


def permissions(table: dict[str, str]) -> Any:
    return lambda login: table.get(login)


HUMANS = permissions({OPERATOR: "admin", "maintainer": "write", "reader": "read"})


def user(login: str) -> dict[str, str]:
    return {"__typename": "User", "login": login}


def bot(login: str) -> dict[str, str]:
    return {"__typename": "Bot", "login": login}


def config_fake(
    case: unittest.TestCase,
    pipeline: str | int | None,
    team: str | int | None = SOURCE_CONTROL,
) -> GhFake:
    """Contents reads at SHA: text, an HTTP status, or None for an absent file."""
    gh = GhFake().install(case)
    gh.rest[f"repos/{REPO}/contents?ref={SHA}"] = []
    for path, value in ((policy.CONFIG_PATH, pipeline), (TEAM_YAML, team)):
        endpoint = f"repos/{REPO}/contents/{path}?ref={SHA}"
        gh.rest[endpoint] = (
            404
            if value is None
            else (value if isinstance(value, int) else file_payload(value))
        )
    return gh


def green_run(**fields: Any) -> dict[str, Any]:
    return {
        "id": 500,
        "conclusion": "success",
        "run_attempt": 1,
        "head_branch": "main",
        "head_sha": GREEN_HEAD,
        "head_repository": {"full_name": REPO},
        "event": "workflow_dispatch",
        "actor": {"login": "github-actions[bot]"},
        "triggering_actor": {"login": "github-actions[bot]"},
        "created_at": "2026-10-12T11:00:00Z",
    } | fields


def green_runs(
    event: str,
    page: int = 1,
    since: str = "2026-10-12T10:00:00Z",
    until: str = "2026-10-19T10:00:00Z",
) -> str:
    return (
        f"{GREEN_RUNS_PATH}?branch=main&event={event}&status=success"
        f"&created={since}..{until}&per_page=100&page={page}"
    )


SCHEDULE_RUNS = green_runs("schedule")
DISPATCH_RUNS = green_runs("workflow_dispatch")


def later_spans() -> list[str]:
    start = datetime.fromisoformat("2026-10-12T10:00:00Z")
    stamp = lambda t: t.strftime("%Y-%m-%dT%H:%M:%SZ")  # noqa: E731
    out: list[str] = []
    for span in range(1, policy.GREEN_SPANS):
        since = start + span * policy.GREEN_SPAN
        if since > NOW:
            break
        out.extend(
            green_runs(
                event, since=stamp(since), until=stamp(since + policy.GREEN_SPAN)
            )
            for event in ("schedule", "workflow_dispatch")
        )
    return out


def demotion_fake(case: unittest.TestCase, **issue: Any) -> GhFake:
    record = {
        "number": 9,
        "state": "CLOSED",
        "body": DEMOTION_BODY,
        "createdAt": "2026-10-12T10:00:00Z",
        "author": bot("agent-lanes"),
        "userContentEdits": {"totalCount": 0, "nodes": []},
        "timelineItems": {
            "nodes": [
                {
                    "createdAt": "2026-10-12T12:00:00Z",
                    "actor": user(OPERATOR),
                    "closer": None,
                }
            ]
        },
    } | issue
    gh = GhFake().install(case)

    def by_author(variables: dict[str, str]) -> dict[str, Any]:
        nodes = (
            [
                {
                    "number": 9,
                    "body": record["body"],
                    "lastEditedAt": issue.get("lastEditedAt"),
                }
            ]
            if variables["a"] == IDENTITY
            else []
        )
        return {
            "repository": {
                "issues": {
                    "pageInfo": {"hasNextPage": False, "endCursor": None},
                    "nodes": nodes,
                }
            }
        }

    gh.graphql["PolicyIssuesByAuthor"] = by_author
    gh.graphql["PolicyDemotionRecords"] = {"repository": {"i9": record}}
    gh.graphql["PolicyDemotionRecord"] = {"repository": {"issue": record}}
    empty = {"pageInfo": {"hasNextPage": False}, "nodes": []}
    gh.graphql["PolicyRecordLift"] = {
        "repository": {"issue": {"timelineItems": empty, "comments": empty}}
    }
    for listing in later_spans():
        gh.rest[listing] = {"workflow_runs": []}
    gh.rest[SCHEDULE_RUNS] = gh.rest[DISPATCH_RUNS] = {"workflow_runs": []}
    return gh


def read_demotion() -> Any:
    return policy.read_demotion(
        REPO, agent_identity=IDENTITY, permission=HUMANS, now=NOW
    )


def gate(refusal: str | None = None, verified: Any = None) -> policy.PostMergeGate:
    return policy.PostMergeGate(refusal, {"ok": refusal is None}, verified)


def merge_pages(pages: list[list[dict[str, Any]]], *, endless: bool = False) -> Any:
    def answer(variables: dict[str, str]) -> dict[str, Any]:
        index = int(variables["c"][1:]) + 1 if "c" in variables else 0
        more = endless or index + 1 < len(pages)
        page = {
            "pageInfo": {"hasNextPage": more, "endCursor": f"p{index}"},
            "nodes": pages[index] if index < len(pages) else [],
        }
        return {"repository": {"pullRequests": page}}

    return answer


def merged(
    number: int, actor: Any, enqueuer: Any, updated: str = "2026-10-12T09:00:00Z"
) -> dict[str, Any]:
    return {
        "number": number,
        "mergedAt": updated,
        "updatedAt": updated,
        "headRefOid": "c" * 40,
        "mergeCommit": {"oid": "d" * 40},
        "timelineItems": {"nodes": [{"actor": actor, "enqueuer": enqueuer}]},
    }


def refs_answer(*issues: dict[str, Any], pulls: tuple[int, ...] = ()) -> Any:
    """The PolicyRefsIssue answer: each issue node by number, a pull request
    for each number in `pulls`, and for any other number GitHub's NOT_FOUND
    answer, as a live read of a missing number returned it: gh exits 1."""
    by_number = {issue["number"]: issue for issue in issues}

    def answer(variables: dict[str, str]) -> Any:
        number = int(variables["n"])
        if number in pulls:
            node: dict[str, Any] = {"__typename": "PullRequest"}
        elif number in by_number:
            node = {"__typename": "Issue"} | by_number[number]
        else:
            missing = {
                "data": {"repository": {"issueOrPullRequest": None}},
                "errors": [
                    {"type": "NOT_FOUND", "path": ["repository", "issueOrPullRequest"]}
                ],
            }
            return subprocess.CompletedProcess(
                [], 1, json.dumps(missing), "gh: Could not resolve"
            )
        return {"repository": {"issueOrPullRequest": node}}

    return answer


def owner_pr(**changes: Any) -> dict[str, Any]:
    pr = {
        "number": 7,
        "base": {"sha": SHA},
        "head": {"sha": HEAD, "ref": "feat/x"},
        "changed_files": 1,
        "draft": False,
        "user": {"login": OWNER_LOGIN, "id": OWNER_ID, "type": "User"},
        "created_at": IDLE,
        "updated_at": IDLE,
        "labels": [{"name": "enhancement"}],
        "body": "Closes #41\n\nA plain body.",
    }
    pr.update(changes)
    return pr


def dependabot_commit(
    update_type: str = "semver-minor",
    *,
    author: tuple[str, str] = ("dependabot[bot]", DEPENDABOT_EMAIL),
    message: str | None = None,
    login: str | None = None,
    sha: str = "d" * 40,
) -> dict[str, Any]:
    name, email = author
    version = "2.0.0" if update_type == "semver-major" else "1.3.0"
    message = message or (
        "build(deps): bump x\n\n---\nupdated-dependencies:\n"
        f"- dependency-name: x\n  dependency-version: {version}\n"
        f"  update-type: version-update:{update_type}\n...\n"
    )
    return {
        "sha": sha,
        "author": {"login": login} if login else None,
        "commit": {
            "message": message,
            "author": {"name": name, "email": email},
            "committer": {"email": "noreply@github.com"},
            "verification": {"verified": True},
        },
    }


def eligibility_fake(
    case: unittest.TestCase,
    *,
    pr: dict[str, Any] | None = None,
    issue: dict[str, Any] | None = None,
    issues: list[dict[str, Any]] | None = None,
) -> GhFake:
    linked = {
        "number": ISSUE,
        "lastEditedAt": None,
        "author": user(OPERATOR),
        "repository": {"nameWithOwner": REPO},
        "labels": {"totalCount": 1, "nodes": [{"name": "work-class: mechanical"}]},
    } | (issue or {})
    nodes = [linked] if issues is None else issues
    pull = {
        "number": 7,
        "createdAt": PR_CREATED,
        "lastEditedAt": None,
        "isCrossRepository": False,
        "author": bot("agent-lanes"),
        "headRepositoryOwner": {"login": "owner"},
        "labels": {"totalCount": 0, "nodes": []},
        "closingIssuesReferences": {"totalCount": len(nodes), "nodes": nodes},
    } | (pr or {})
    gh = GhFake().install(case)
    gh.graphql["PolicyEligibility"] = {"repository": {"pullRequest": pull}}
    gh.rest[f"repos/{REPO}/issues/{ISSUE}/timeline?per_page=100"] = [
        {
            "event": "labeled",
            "label": {"name": "work-class: mechanical"},
            "actor": {"login": OPERATOR, "type": "User"},
            "created_at": "2026-10-11T09:00:00Z",
        },
    ]
    gh.rest[f"repos/{REPO}/issues/{ISSUE}/comments?per_page=100"] = [
        lease_comment(IDENTITY, "2026-10-12T11:00:00Z")
    ]
    return gh


def lease_comment(
    holder: str, created_at: str, poster: dict[str, str] | None = None
) -> dict[str, Any]:
    """A REST issue comment carrying a work-item lease; `user` is the REST user
    object of whoever posted it, the identity's App by default."""
    lease = {"holder": holder, "acquired_at": created_at}
    return {
        "body": f"{policy.LEASE_MARKER}{json.dumps(lease)} -->",
        "created_at": created_at,
        "user": poster or {"login": IDENTITY, "type": "Bot"},
    }


def eligibility(admission: str = "agent-ready") -> Any:
    return policy.eligibility(
        REPO, 7, agent_identity=IDENTITY, permission=HUMANS, admission=lambda: admission
    )


class VouchHoldMixin:
    """Runs with `merge.vouch-provenance-hold` true; a test sets
    `self.vouch_holds.return_value = False` for the default."""

    vouch_holds: Any

    def setUp(self) -> None:
        super().setUp()  # type: ignore[misc]
        patcher = mock.patch.object(
            policy_config, "vouch_provenance_holds", return_value=True
        )
        self.vouch_holds = patcher.start()
        self.addCleanup(patcher.stop)  # type: ignore[attr-defined]

    def switched_off(self) -> contextlib.AbstractContextManager[io.StringIO]:
        """The switch off, with stderr captured for its log line."""
        self.vouch_holds.return_value = False
        return contextlib.redirect_stderr(io.StringIO())


class AssessMixin:
    """Shared local-babysit assess fixtures (non-TestCase mixin)."""

    def fake(self, pipeline: str | None = PIPELINE) -> GhFake:
        case: Any = self
        gh = config_fake(case, pipeline)
        gh.rest[f"repos/{REPO}/pulls/1"] = {
            "number": 1,
            "node_id": "PR_1",
            "base": {"ref": "trunk", "sha": SHA},
            "head": {"ref": "feat", "sha": "e" * 40},
        }
        gh.rest[f"repos/{REPO}"] = {"default_branch": "trunk"}
        gh.rest[f"repos/{REPO}/git/ref/heads/trunk"] = {"object": {"sha": SHA}}
        return gh

    def readable(self) -> GhFake:
        gh = self.fake()
        gh.rest["status"] = IDENTITY_ONLY
        variables = f"repos/{REPO}/actions/variables"
        gh.rest[f"{variables}?per_page=1"] = {"variables": []}
        gh.rest[f"repos/{REPO}/actions/organization-variables?per_page=100"] = {
            "variables": [{"name": "AUTOMATION_LANES_ENABLED", "value": "true"}]
        }
        gh.rest[f"{variables}/AUTOMATION_LANES_REPO_ENABLED"] = {"value": "true"}
        gh.rest[f"{variables}/AUTOMATION_LANES_ENABLED"] = 404
        gh.rest[f"{variables}/CLAUDE_LANES_MERGE_RUNG_CAP"] = 404
        empty = {"pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": []}
        gh.graphql["PolicyIssuesByAuthor"] = {"repository": {"issues": empty}}
        history = f"repos/{REPO}/commits?sha={SHA}&path=docs%2Fconventions%2Fpr-pipeline.yaml&per_page=100&page=1"
        gh.rest[history] = [{"sha": SHA, "commit": {"committer": {"date": ENABLED_AT}}}]
        return gh

    def assess(self, **kwargs: Any) -> policy.UnattendedPolicy:
        kwargs.setdefault("acting_login", IDENTITY)
        return policy.assess(REPO, 1, **kwargs)

    def all_clear(self, work_class: str | None = "C2") -> contextlib.ExitStack:
        case: Any = self
        stack = contextlib.ExitStack()
        case.addCleanup(stack.close)
        stack.enter_context(
            mock.patch.object(
                policy_queue, "in_flight", return_value=policy.InFlight(True, None)
            )
        )
        stack.enter_context(
            mock.patch.object(
                policy_eligibility,
                "eligibility",
                return_value=policy.Eligibility(True, None, work_class, ISSUE),
            )
        )
        return stack


class LaneAssessMixin(AssessMixin):
    """Shared pr-merge lane assess fixtures extending `AssessMixin`."""

    def readable(self) -> GhFake:
        gh = AssessMixin.readable(self)
        gh.rest[f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={SHA}"] = file_payload(
            LANE_PIPELINE
        )
        return gh

    def lane_clear(self) -> mock.Mock:
        case: Any = self
        stack = contextlib.ExitStack()
        case.addCleanup(stack.close)
        stack.enter_context(
            mock.patch.object(
                policy_queue, "in_flight", return_value=policy.InFlight(True, None)
            )
        )
        lane = stack.enter_context(
            mock.patch.object(
                policy_lane,
                "lane_eligibility",
                return_value=policy.Eligibility(True, None, "C2"),
            )
        )
        stack.enter_context(
            mock.patch.object(
                policy_eligibility, "eligibility", side_effect=AssertionError
            )
        )
        return lane

    def lane_assess(self, **kwargs: Any) -> policy.UnattendedPolicy:
        kwargs.setdefault("lane_kill_switch", "proceed")
        kwargs.setdefault("lane_rung_cap", "")
        return self.assess(authority="pr-merge", **kwargs)

    def unreadable_variables(self) -> GhFake:
        gh = self.readable()
        for path in (
            "actions/variables?per_page=1",
            "actions/organization-variables?per_page=100",
            "actions/variables/CLAUDE_LANES_MERGE_RUNG_CAP",
        ):
            gh.rest[f"repos/{REPO}/{path}"] = 403
        return gh


_LANE_FAKE_OPTIONS = frozenset(
    {
        "labels",
        "files",
        "pr_labels",
        "closing",
        "author",
        "base_ref",
        "body",
        "timeline",
    }
)


class LaneEligibilityBaseMixin:
    """Shared GraphQL/REST fixtures for pr-merge lane eligibility suites."""

    ISSUE = 41
    TIMELINE = f"repos/{REPO}/issues/41/timeline?per_page=100"
    FILES = f"repos/{REPO}/pulls/7/files?per_page=100"
    COMMENTS = f"repos/{REPO}/issues/41/comments?per_page=100"
    paths: list[str]

    def issue_node(
        self, number: int = 41, labels: list[str] | None = None, repository: str = REPO
    ) -> dict[str, Any]:
        names = [] if labels is None else labels
        return {
            "number": number,
            "lastEditedAt": None,
            "repository": {"nameWithOwner": repository},
            "labels": {"totalCount": len(names), "nodes": [{"name": n} for n in names]},
        }

    def fake(self, **options: Any) -> GhFake:
        _validate_options(options, _LANE_FAKE_OPTIONS)
        closing = options.get("closing")
        issues = (
            [self.issue_node(labels=options.get("labels"))]
            if closing is None
            else closing
        )
        names = options.get("pr_labels") or []
        timeline = options.get("timeline", ())

        case: Any = self
        gh = GhFake().install(case)
        gh.rest[f"repos/{REPO}"] = {"default_branch": "main"}
        gh.rest[self.TIMELINE] = list(timeline) if timeline != 502 else 502
        gh.graphql["PolicyEligibility"] = {
            "repository": {
                "pullRequest": {
                    "number": 7,
                    "body": options.get("body"),
                    "baseRefName": options.get("base_ref", "main"),
                    "createdAt": PR_CREATED,
                    "lastEditedAt": "2026-10-12T13:00:00Z",
                    "isCrossRepository": False,
                    "author": options.get("author") or bot("agent-lanes"),
                    "headRepositoryOwner": {"login": "owner"},
                    "labels": {
                        "totalCount": len(names),
                        "nodes": [{"name": n} for n in names],
                    },
                    "closingIssuesReferences": {
                        "totalCount": len(issues),
                        "nodes": issues,
                    },
                }
            }
        }
        files = options.get("files")
        self.paths = ["docs/guide.md"] if files is None else files
        gh.rest[self.FILES] = [{"filename": p} for p in self.paths]
        return gh


class AdoptOwnerMixin(LaneEligibilityBaseMixin):
    """Shared helpers for `AdoptIdleOwnerPullRequests` and `AdoptRequeuedOwnerPullRequests`."""

    COMMIT = f"repos/{REPO}/commits/{HEAD}"
    SUITES = f"repos/{REPO}/commits/{HEAD}/check-suites?app_id=15368&per_page=100"
    PR_TIMELINE = f"repos/{REPO}/issues/7/timeline?per_page=100"

    def fake_lane(self, **options: Any) -> GhFake:
        return self.fake(**options)

    def eligibility(self, pr: dict[str, Any], **kwargs: Any) -> Any:
        args: dict[str, Any] = {
            "denied_paths": LANE_DENIED,
            "agent_identity": IDENTITY,
            "adoption_idle_hours": 24,
            "adoption_owner_ids": (OWNER_ID,),
            "spec_from_body_ids": (OWNER_ID,),
            "human_gated": "needs-human",
            "now": ADOPT_NOW,
            "issue_holds": ISSUE_HOLDS,
        }
        args.update(kwargs)
        return policy.lane_eligibility(REPO, 7, pr=pr, **args)

    def idle_activity(self, gh: GhFake, timeline: Any = (), pushed: str = IDLE) -> None:
        gh.rest[self.PR_TIMELINE] = list(timeline) if timeline != 502 else 502
        gh.rest[self.SUITES] = {
            "total_count": 1,
            "check_suites": [{"head_branch": "feat/x", "created_at": pushed}],
        }

    def owner_fake(
        self, committed: str = IDLE, timeline: Any = (), pushed: str = IDLE
    ) -> GhFake:
        gh = self.fake_lane(author=user(OWNER_LOGIN))
        gh.rest[self.COMMIT] = {
            "sha": HEAD,
            "commit": {"committer": {"date": committed}},
        }
        self.idle_activity(gh, timeline, pushed)
        return gh


_DEPENDABOT_FAKE_OPTIONS = frozenset(
    {
        "commits",
        "ci",
        "gate",
        "comments",
        "author",
        "cross",
        "pushes",
        "files",
        "review_only",
        "registry",
    }
)


class DependabotFixturesMixin:
    """Shared constants and builders for Dependabot eligibility suites."""

    HEAD = "e" * 40
    COMMITS = f"repos/{REPO}/pulls/7/commits?per_page=100"
    ACTIVITY = f"repos/{REPO}/activity?ref=refs%2Fheads%2Fdependabot%2Fnpm_and_yarn%2Fx-1.3.0&per_page=100"
    CI = f"repos/{REPO}/commits/{'e' * 40}/check-runs?check_name=ci-status&app_id=15368&filter=latest&per_page=100"
    GATE = f"repos/{REPO}/commits/{'e' * 40}/check-runs?check_name=CI%20Status&app_id=15368&filter=latest&per_page=100"
    FOREIGN_PUSH: ClassVar[list[Any]] = [
        {
            "activity_type": "push",
            "after": "e" * 40,
            "actor": {"login": "maintainer", "type": "User"},
        },
        {
            "activity_type": "branch_creation",
            "after": "d" * 40,
            "actor": {"login": "dependabot[bot]", "type": "Bot"},
        },
    ]
    registry_calls: list[str]
    commits: list[dict[str, Any]]
    files: list[dict[str, Any]]

    def build_fake(self, **options: Any) -> GhFake:
        _validate_options(options, _DEPENDABOT_FAKE_OPTIONS)
        case: Any = self
        gh = GhFake().install(case)
        registry = options.get("registry")
        pages = (
            {
                "https://registry.npmjs.org/x": {
                    "versions": {"1.2.0": {}, "1.3.0": {}},
                    "time": {
                        "1.2.0": "2026-09-01T00:00:00Z",
                        "1.3.0": "2026-10-01T00:00:00Z",
                    },
                }
            }
            if registry is None
            else registry
        )
        self.registry_calls = []

        def read(url: str, _accept: str) -> Any:
            self.registry_calls.append(url)
            if url not in pages:
                raise OSError(f"HTTP 404 {url}")
            return pages[url]

        patcher = mock.patch.object(policy_dependabot, "_registry_json", read)
        patcher.start()
        case.addCleanup(patcher.stop)
        standards_cleared(case)
        review_only = options.get("review_only")
        serve_policy(
            gh,
            SHA,
            json.dumps(
                {
                    "autoMerge": {
                        "reviewOnly": (
                            [self.entry(dependency="y")]
                            if review_only is None
                            else review_only
                        )
                    }
                }
            ),
        )
        gh.graphql["PolicyEligibility"] = {
            "repository": {
                "pullRequest": {
                    "number": 7,
                    "isCrossRepository": options.get("cross", False),
                    "author": options.get("author") or bot("dependabot"),
                    "headRepositoryOwner": {"login": "owner"},
                }
            }
        }
        commits = options.get("commits")
        self.commits = [dependabot_commit()] if commits is None else commits
        gh.rest[self.COMMITS] = self.commits
        ci = options.get("ci")
        gh.rest[self.CI] = {
            "check_runs": (
                [{"status": "completed", "conclusion": "success"}] if ci is None else ci
            )
        }
        gh.rest[self.GATE] = {"check_runs": options.get("gate") or []}
        gh.rest[f"repos/{REPO}/issues/7/comments?per_page=100"] = (
            options.get("comments") or []
        )
        gh.rest[f"repos/{REPO}/pulls/7/reviews?per_page=100"] = []
        gh.rest[f"repos/{REPO}/pulls/7/comments?per_page=100"] = []
        first = str(self.commits[0].get("sha")) if self.commits else self.HEAD
        dep = {"login": "dependabot[bot]", "type": "Bot"}
        pushes = options.get("pushes")
        gh.rest[self.ACTIVITY] = (
            [
                {
                    "activity_type": "push",
                    "before": first,
                    "after": self.HEAD,
                    "actor": dep,
                },
                {
                    "activity_type": "branch_creation",
                    "before": "0" * 40,
                    "after": first,
                    "actor": dep,
                },
            ]
            if pushes is None
            else pushes
        )
        gh.rest[f"repos/{REPO}/contents/.github/dependabot.yml?ref={SHA}"] = (
            file_payload(
                "updates:\n  - package-ecosystem: npm\n    directory: /\n"
                "  - package-ecosystem: pip\n    directory: /\n"
            )
        )
        files = options.get("files")
        self.files = [{"filename": "package-lock.json"}] if files is None else files
        gh.rest[f"repos/{REPO}/pulls/7/files?per_page=100"] = self.files
        return gh

    @staticmethod
    def entry(**fields: str) -> dict[str, str]:
        return {
            "repository": REPO,
            "ecosystem": "npm",
            "directory": "/",
            "dependency": "x",
            "reviewed": "2026-10-17",
            "basis": "runs with a secret",
            "control": "docs/x.md#control",
            **fields,
        }

    def marker(
        self, head: str | None = None, verdict: str = "merge", login: str = IDENTITY
    ) -> dict[str, Any]:
        return {
            "id": 9,
            "created_at": "2026-10-16T12:00:00Z",
            "user": {"login": login, "type": "Bot"},
            "body": (
                "<!-- pr-unblock:review-dependency-round "
                f"head={head or self.HEAD} verdict={verdict} run=55-1 -->"
            ),
        }


class DependabotEligibilityMixin(DependabotFixturesMixin):
    """Adds `fake` and `eligibility` aliases for Dependabot eligibility tests."""

    def fake(self, **options: Any) -> GhFake:
        return self.build_fake(**options)

    def eligibility(self, title: str = "build(deps): bump x", **options: Any) -> Any:
        pr = {
            "number": 7,
            "title": title,
            "body": "",
            "commits": len(self.commits),
            "changed_files": len(self.files),
            "base": {"sha": SHA},
            "head": {"sha": self.HEAD, "ref": "dependabot/npm_and_yarn/x-1.3.0"},
            "user": {"login": "dependabot[bot]", "type": "Bot"},
        }
        options.setdefault("main_sha", SHA)
        return policy.dependabot_eligibility(
            REPO, 7, pr=pr, agent_identity=IDENTITY, **options
        )
