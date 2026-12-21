# test-scope: .github/workflows/*.yml
# test-scope: plugins/source-control/lib/parse-concern-value.sh
"""The post-merge check and its remediation (`babysit_postmerge`).

Expected values come from the plan's Design: "Enqueuer" (a null or non-human
`actor` or `enqueuer` is an auto-merge; no queue event is `unqueued-merge`),
"Post-merge" (verified = a green identity dispatch run on a main SHA that
contains the merge, a green canary run, and a matching `headRefOid` read-back;
a red full run is attributed after one wrapper re-run; the issue carries
`git revert <merge-sha>`), T10 (six hours without a dispatch run is a
failure), and T11 (dequeue, then the demotion issue, then telemetry).

The response shapes come from the recorded fixtures in fixtures/postmerge/,
with identifying details changed. Network is stubbed at the `gh_capture`
seam; no real gh process runs.
"""

from __future__ import annotations

import base64
import contextlib
import dataclasses
import io
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from collections.abc import Mapping
from datetime import UTC, datetime, timedelta
from typing import Any
from unittest import mock
from urllib.parse import parse_qsl

for _leaked_git_var in (
    "GIT_DIR",
    "GIT_WORK_TREE",
    "GIT_INDEX_FILE",
    "GIT_COMMON_DIR",
    "GIT_PREFIX",
    "GIT_OBJECT_DIRECTORY",
    "GIT_CONFIG",
):
    os.environ.pop(_leaked_git_var, None)
del _leaked_git_var

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_merge_policy_gh as policy_gh  # noqa: E402
import babysit_merge_policy_history as policy_history  # noqa: E402
import babysit_postmerge as pm  # noqa: E402  (follows the git-env clear above)

FIXTURES = pathlib.Path(__file__).resolve().parent / "fixtures" / "postmerge"
REPO = "example-org/example-repo"
IDENTITY = "agent-lanes[bot]"
HUMAN = {"__typename": "User", "login": "maintainer"}
APP_ACTOR = {"__typename": "Bot", "login": "agent-lanes"}
SINCE = datetime(2026, 10, 12, 0, 0, tzinfo=UTC)
MERGED_AT = datetime(2026, 10, 12, 10, 0, tzinfo=UTC)
MERGE_SHA = "3" * 40
HEAD_SHA = "2" * 40
LATER_SHA = "4" * 40
OTHER_SHA = "5" * 40
FORK_SHA = "f" * 40
TIP_SHA = "a" * 40
RUN_URL = f"https://github.com/{REPO}/actions/runs"
AGAIN = "The post-merge check found this failure again: "


_NO_HOST_CLONE = mock.patch.object(
    policy_history, "_history_checkouts", return_value=[]
)


def setUpModule() -> None:
    _NO_HOST_CLONE.start()


def tearDownModule() -> None:
    _NO_HOST_CLONE.stop()


def human(actor: Any) -> bool:
    """Design "Human", for a repository whose only writer is `maintainer`."""
    if not isinstance(actor, dict) or actor.get("__typename") != "User":
        return False
    login = str(actor.get("login") or "")
    if login.endswith("[bot]") or login in {"github-actions", "agent-lanes"}:
        return False
    return login == "maintainer"


def merged_pr(**overrides: Any) -> dict[str, Any]:
    pr = json.loads((FIXTURES / "merged-pr.json").read_text(encoding="utf-8"))
    pr.update(overrides)
    return pr


def enqueued_by(actor: Any, enqueuer: Any) -> dict[str, Any]:
    return {
        "nodes": [
            {"createdAt": "2026-10-12T09:50:00Z", "actor": actor, "enqueuer": enqueuer}
        ]
    }


def identity_merge(**overrides: Any) -> dict[str, Any]:
    """A merge the agent identity enqueued (an App `actor`, null `enqueuer`)."""
    return merged_pr(timelineItems=enqueued_by(APP_ACTOR, None), **overrides)


def run(**overrides: Any) -> dict[str, Any]:
    payload = json.loads((FIXTURES / "workflow-run.json").read_text(encoding="utf-8"))
    payload.update(overrides)
    payload["html_url"] = f"https://github.com/{REPO}/actions/runs/{payload['id']}"
    return payload


def by(login: str) -> dict[str, Any]:
    return {"login": login, "type": "Bot" if login.endswith("[bot]") else "User"}


def dispatch_run(
    run_id: int, conclusion: str = "success", **overrides: Any
) -> dict[str, Any]:
    fields = {
        "id": run_id,
        "event": "workflow_dispatch",
        "conclusion": conclusion,
        "head_sha": LATER_SHA,
        "created_at": "2026-10-12T10:05:00Z",
        "actor": by(IDENTITY),
        "triggering_actor": by(IDENTITY),
    }
    fields.update(overrides)
    return run(**fields)


def canary_run(
    run_id: int, conclusion: str = "success", **overrides: Any
) -> dict[str, Any]:
    fields = {
        "id": run_id,
        "name": "post-merge-detect-silent-revert",
        "path": ".github/workflows/post-merge-detect-silent-revert.yml",
        "event": "push",
        "conclusion": conclusion,
        "head_sha": MERGE_SHA,
        "created_at": "2026-10-12T10:00:30Z",
    }
    fields.update(overrides)
    return run(**fields)


def schedule_run(
    run_id: int, conclusion: str = "failure", **overrides: Any
) -> dict[str, Any]:
    fields = {
        "id": run_id,
        "conclusion": conclusion,
        "head_sha": LATER_SHA,
        "created_at": "2026-10-12T16:32:14Z",
    }
    fields.update(overrides)
    return run(**fields)


def commit_on_main(sha: str, committed: str) -> dict[str, Any]:
    """A commit as the commits API lists it."""
    return {"sha": sha, "commit": {"committer": {"date": committed}}}


def failed_job(job_id: int, name: str, *failed_steps: str) -> dict[str, Any]:
    """A failed job of the jobs API, its named steps failed."""
    steps = [{"name": "Set up job", "conclusion": "success"}]
    steps += [{"name": step, "conclusion": "failure"} for step in failed_steps]
    return {"id": job_id, "name": name, "conclusion": "failure", "steps": steps}


def failure_annotation(title: str = "") -> dict[str, Any]:
    """A check-run annotation; the aggregator titles one per failed gate."""
    return {
        "annotation_level": "failure",
        "title": title,
        "message": "Process completed with exit code 1."
        if not title
        else "Hygiene check finished with outcome: failure.",
    }


def armed_pull(
    pr_id: str, number: int, *, author: dict[str, str], armer: dict[str, str] | None
) -> dict[str, Any]:
    """An open pull request as the armed read returns it; `armer` None is one
    with auto-merge off."""
    request = None if armer is None else {"enabledBy": armer}
    return {
        "id": pr_id,
        "number": number,
        "author": author,
        "autoMergeRequest": request,
    }


def completed(
    stdout: Any = None, *, returncode: int = 0, stderr: str = ""
) -> subprocess.CompletedProcess[str]:
    text = "" if stdout is None else json.dumps(stdout)
    return subprocess.CompletedProcess(["gh"], returncode, text, stderr)


def created_in(created_at: str, query: str) -> bool:
    """Whether a run created at `created_at` matches a `created` qualifier
    `_runs` sends, `>=start` or the inclusive `start..end`; any other form
    matches every run."""
    if query.startswith(">="):
        return created_at >= query[2:]
    if ".." in query:
        start, end = query.split("..")
        return start <= created_at <= end
    return True


class FakeGh:
    """Serves the GitHub reads and records every call, writes included."""

    def __init__(self) -> None:
        self.calls: list[list[str]] = []
        self.tokens: list[str | None] = []
        self.merged: list[dict[str, Any]] = [merged_pr()]
        self.runs: dict[tuple[str, str], list[dict[str, Any]]] = {}
        self.attempts: dict[tuple[int, int], dict[str, Any]] = {}
        self.descendants = {MERGE_SHA, LATER_SHA}
        self.on_main = {HEAD_SHA, MERGE_SHA, LATER_SHA, TIP_SHA}
        self.main_tip = TIP_SHA
        self.bare_main: set[str] | None = None
        self.queue: list[dict[str, Any]] = []
        self.open_pulls: list[dict[str, Any]] = []
        self.open_pulls_endless = False
        self.armed_pages: list[dict[str, Any]] = []
        self.issues: list[dict[str, Any]] = []
        self.comments: dict[int, list[dict[str, Any]]] = {}
        self.fail_reads: set[str] = set()
        self.merged_pages: list[dict[str, Any]] = []
        self.default_branch: str | None = "main"
        self.permissions: dict[str, str | int] = {"maintainer": "write"}
        self.viewer = IDENTITY
        self.accounts: list[dict[str, Any]] = [
            {"login": IDENTITY, "active": True, "host": "github.com"}
        ]
        self.pin_comments: list[dict[str, Any]] = []
        self.pin_pages: list[dict[str, Any]] = []
        self.pin_reviews: Any = []
        self.pin_author: Any = APP_ACTOR
        self.pin_missing: set[int] = set()
        self.artifacts: dict[str, list[dict[str, Any]]] = {}
        self.artifact_pages: dict[str, list[list[dict[str, Any]]]] = {}
        self.run_records: dict[int, dict[str, Any]] = {}
        self.zips: dict[int, bytes] = {}
        self.jobs: dict[tuple[int, int], list[dict[str, Any]]] = {}
        self.annotations: dict[int, list[dict[str, Any]] | int] = {}

        self.unlisted: dict[tuple[str, str], list[dict[str, Any]]] = {}
        self.total_counts: dict[tuple[str, str], int] = {}
        self.branch_commits: list[dict[str, Any]] = []
        self.files: dict[tuple[str, str], str] = {}
        self.workflow_status: dict[str, int] = {}

    def add_runs(self, workflow: str, event: str, *runs: dict[str, Any]) -> None:
        self.runs.setdefault((workflow, event), []).extend(runs)

    def writes(self) -> list[list[str]]:
        return [c for c in self.calls if self._is_write(c)]

    @staticmethod
    def _is_write(args: list[str]) -> bool:
        if "-X" in args and args[args.index("-X") + 1] != "GET":
            return True
        return any("mutation" in a for a in args)

    def __call__(
        self,
        args: list[str],
        *,
        timeout_seconds: float | None = None,
        binary: bool = False,
        env_overrides: Mapping[str, str] | None = None,
    ) -> subprocess.CompletedProcess[Any]:
        _ = timeout_seconds
        self.calls.append(list(args))
        self.tokens.append((env_overrides or {}).get("GH_TOKEN"))
        joined = " ".join(args)
        for key in self.fail_reads:
            if key in joined:
                return completed(returncode=1, stderr="gh: Server Error (HTTP 502)")
        if binary and joined.endswith("/zip"):
            artifact = int(joined.rsplit("/", 2)[1])
            if artifact not in self.zips:
                return completed(returncode=1, stderr="gh: Not Found (HTTP 404)")
            return subprocess.CompletedProcess(["gh"], 0, self.zips[artifact], b"")
        if args[:2] == ["api", "graphql"]:
            return self._graphql(joined)
        if args[:2] == ["auth", "status"]:
            return completed({"hosts": {"github.com": self.accounts}})
        endpoint = next(a for a in args if a.startswith("repos/"))
        return self._dispatch_rest(args, endpoint)

    def _dispatch_rest(
        self, args: list[str], endpoint: str
    ) -> subprocess.CompletedProcess[Any]:
        for handler in (
            self._rest_actions_runs,
            self._rest_actions_misc,
            self._rest_git,
            self._rest_issues,
            self._rest_repo,
        ):
            resp = handler(args, endpoint)
            if resp is not None:
                return resp
        raise AssertionError(f"unexpected gh call: {args}")

    def _rest_workflow_runs(
        self, args: list[str], endpoint: str
    ) -> subprocess.CompletedProcess[Any]:
        workflow = endpoint.split("/actions/workflows/")[1].split("/")[0]
        if workflow in self.workflow_status:
            status = self.workflow_status[workflow]
            reason = "Not Found" if status == 404 else "Error"
            return completed(returncode=1, stderr=f"gh: {reason} (HTTP {status})")
        event = endpoint.split("event=")[1].split("&")[0]
        runs = self.runs.get((workflow, event), [])
        if "head_sha=" in endpoint:
            sha = endpoint.split("head_sha=")[1].split("&")[0]
            runs = [
                r
                for r in runs + self.unlisted.get((workflow, event), [])
                if r["head_sha"] == sha
            ]
        query = dict(parse_qsl(endpoint.split("?", 1)[1]))
        if "created" in query:
            runs = [r for r in runs if created_in(r["created_at"], query["created"])]
        total = self.total_counts.get((workflow, event), len(runs))
        if len(runs) > pm.RUN_SEARCH_CAP:
            runs = sorted(runs, key=lambda r: r["created_at"], reverse=True)
            runs = runs[: pm.RUN_SEARCH_CAP]
        if "page" in query:
            size, number = int(query["per_page"]), int(query["page"])
            runs = runs[(number - 1) * size : number * size]
        page = {"total_count": total, "workflow_runs": runs}
        return completed([page] if "--slurp" in args else page)

    def _rest_actions_runs(
        self, args: list[str], endpoint: str
    ) -> subprocess.CompletedProcess[Any] | None:
        if "/actions/workflows/" in endpoint and "/runs?" in endpoint:
            return self._rest_workflow_runs(args, endpoint)
        if endpoint.split("?")[0].endswith("/jobs"):
            run_id = int(endpoint.split("/actions/runs/")[1].split("/")[0])
            attempt = int(endpoint.split("/attempts/")[1].split("/")[0])
            jobs = self.jobs.get(
                (run_id, attempt),
                [failed_job(run_id * 10 + attempt, "Test Bash", "Run the bash tests")],
            )
            page = {"total_count": len(jobs), "jobs": jobs}
            return completed([page] if "--slurp" in args else page)
        if "/check-runs/" in endpoint:
            value = self.annotations.get(
                int(endpoint.split("/check-runs/")[1].split("/")[0]), []
            )
            if isinstance(value, int):
                return completed(returncode=1, stderr=f"gh: Error (HTTP {value})")
            return completed([value] if "--slurp" in args else value)
        if "/attempts/" in endpoint:
            run_id = int(endpoint.split("/actions/runs/")[1].split("/")[0])
            attempt = int(endpoint.rsplit("/", 1)[1])
            if (run_id, attempt) in self.attempts:
                return completed(self.attempts[(run_id, attempt)])
            for runs in self.runs.values():
                for item in runs:
                    if item["id"] == run_id and item["run_attempt"] == attempt:
                        return completed(item)
            return completed(returncode=1, stderr="gh: Not Found (HTTP 404)")
        return None

    def _rest_actions_misc(
        self, _args: list[str], endpoint: str
    ) -> subprocess.CompletedProcess[Any] | None:
        if "/actions/runs/" in endpoint and endpoint.endswith("/rerun-failed-jobs"):
            return completed()
        if "/actions/artifacts?" in endpoint:
            name = endpoint.split("name=")[1].split("&")[0]
            pages = self.artifact_pages.get(name)
            artifacts = pages.pop(0) if pages else self.artifacts.get(name, [])
            return completed({"total_count": len(artifacts), "artifacts": artifacts})
        if endpoint.split("/actions/runs/")[-1].isdigit():
            run_id = int(endpoint.rsplit("/", 1)[1])
            record = self.run_records.get(run_id) or next(
                (r for runs in self.runs.values() for r in runs if r["id"] == run_id),
                None,
            )
            if record is None:
                return completed(returncode=1, stderr="gh: Not Found (HTTP 404)")
            return completed(record)
        if endpoint.endswith("/dispatches"):
            return completed()
        return None

    def _rest_git(
        self, _args: list[str], endpoint: str
    ) -> subprocess.CompletedProcess[Any] | None:
        if "/compare/" in endpoint:
            base, head = endpoint.split("/compare/")[1].split("...")
            if head == base:
                return completed({"status": "identical"})
            if head == "main" or head == self.main_tip:
                reach = self.on_main
                if head == "main" and self.bare_main is not None:
                    reach = self.bare_main
                return completed({"status": "ahead" if base in reach else "diverged"})
            return completed(
                {"status": "ahead" if head in self.descendants else "diverged"}
            )
        if endpoint.startswith(f"repos/{REPO}/commits?"):
            from urllib.parse import parse_qs, urlsplit

            query = parse_qs(urlsplit(endpoint).query)
            since = query.get("since", [""])[0]
            until = query.get("until", ["9999"])[0]
            return completed(
                [
                    [
                        c
                        for c in self.branch_commits
                        if since <= c["commit"]["committer"]["date"] <= until
                    ]
                ]
            )
        if endpoint.startswith(f"repos/{REPO}/git/ref/heads/"):
            ref = endpoint.split("/git/ref/")[1]
            return completed({"ref": f"refs/{ref}", "object": {"sha": self.main_tip}})
        return None

    def _rest_issues(
        self, args: list[str], endpoint: str
    ) -> subprocess.CompletedProcess[Any] | None:
        if "/issues/" in endpoint and endpoint.split("?")[0].endswith("/comments"):
            number = int(endpoint.split("/issues/")[1].split("/")[0])
            if "-X" in args:
                return completed({"id": 1})
            return completed([self.comments.get(number, [])])
        if "-X" in args and args[args.index("-X") + 1] == "PATCH":
            return completed({"state": "open"})
        if endpoint.startswith(f"repos/{REPO}/issues?"):
            creator = endpoint.split("creator=")[1].split("&")[0]
            state = endpoint.split("state=")[1].split("&")[0]
            from urllib.parse import unquote

            return completed(
                [
                    [
                        i
                        for i in self.issues
                        if i["user"]["login"] == unquote(creator)
                        and (state == "all" or i.get("state") == state)
                    ]
                ]
            )
        if endpoint == f"repos/{REPO}/issues":
            return completed({"number": 9001})
        return None

    def _rest_repo(
        self, _args: list[str], endpoint: str
    ) -> subprocess.CompletedProcess[Any] | None:
        if endpoint == f"repos/{REPO}":
            if self.default_branch is None:
                return completed(returncode=1, stderr="gh: Server Error (HTTP 502)")
            return completed({"full_name": REPO, "default_branch": self.default_branch})
        if "/collaborators/" in endpoint and endpoint.endswith("/permission"):
            login = endpoint.split("/collaborators/")[1].split("/")[0]
            value = self.permissions.get(login, 404)
            if isinstance(value, int):
                return completed(returncode=1, stderr=f"gh: Error (HTTP {value})")
            return completed({"permission": value})
        if endpoint.startswith(f"repos/{REPO}/contents/"):
            path, _, ref = endpoint.removeprefix(f"repos/{REPO}/contents/").partition(
                "?ref="
            )
            if (path, ref) in self.files:
                content = base64.b64encode(self.files[(path, ref)].encode()).decode()
                return completed(
                    {"type": "file", "encoding": "base64", "content": content}
                )
            return completed(returncode=1, stderr="gh: Not Found (HTTP 404)")
        if endpoint.startswith(f"repos/{REPO}/contents?ref="):
            return completed([])
        return None

    def _graphql(self, joined: str) -> subprocess.CompletedProcess[str]:
        if "PolicyViewer" in joined:
            return completed({"data": {"viewer": {"login": self.viewer}}})
        if "PostMergePin" in joined or "PostMergeHeadPins" in joined:

            def pull() -> dict[str, Any]:
                comments = (
                    self.pin_pages.pop(0)
                    if self.pin_pages
                    else {
                        "pageInfo": {"hasNextPage": False, "endCursor": None},
                        "nodes": self.pin_comments,
                    }
                )
                return {
                    "author": self.pin_author,
                    "comments": comments,
                    "reviews": {"nodes": self.pin_reviews},
                }

            if "PostMergePin" in joined:
                return completed({"data": {"repository": {"pullRequest": pull()}}})
            numbers = map(int, re.findall(r"p(\d+):pullRequest", joined))
            return completed(
                {
                    "data": {
                        "repository": {
                            f"p{n}": {"number": n, **pull()}
                            for n in numbers
                            if n not in self.pin_missing
                        }
                    }
                }
            )
        if "dequeuePullRequest" in joined:
            return completed(
                {"data": {"dequeuePullRequest": {"clientMutationId": None}}}
            )
        if "disablePullRequestAutoMerge" in joined:
            return completed(
                {"data": {"disablePullRequestAutoMerge": {"clientMutationId": None}}}
            )
        if "PostMergeArmed" in joined and self.armed_pages:
            return completed(
                {"data": {"repository": {"pullRequests": self.armed_pages.pop(0)}}}
            )
        if "PostMergeArmed" in joined:
            page = {
                "pageInfo": {"hasNextPage": self.open_pulls_endless, "endCursor": "c"},
                "nodes": self.open_pulls,
            }
            return completed({"data": {"repository": {"pullRequests": page}}})
        if "PostMergeQueue" in joined:
            entries = {"totalCount": len(self.queue), "nodes": self.queue}
            return completed(
                {"data": {"repository": {"mergeQueue": {"entries": entries}}}}
            )
        if "PostMergeMerged" in joined and self.merged_pages:
            return completed(
                {"data": {"repository": {"pullRequests": self.merged_pages.pop(0)}}}
            )
        if "PostMergeMerged" in joined:
            page = {
                "pageInfo": {"hasNextPage": False, "endCursor": None},
                "nodes": self.merged,
            }
            return completed({"data": {"repository": {"pullRequests": page}}})
        raise AssertionError(f"unexpected graphql call: {joined}")


class CheckCase(unittest.TestCase):
    def setUp(self) -> None:
        pm._default_branches.clear()
        self.addCleanup(pm._default_branches.clear)
        self.gh = FakeGh()
        for module in (pm, policy_gh):
            patcher = mock.patch.object(module, "gh_capture", self.gh)
            patcher.start()
            self.addCleanup(patcher.stop)

    def check(
        self,
        *,
        now: datetime | None = None,
        pinned: str | None = HEAD_SHA,
        pin_hold: bool = True,
    ) -> pm.PostMergeVerdict:
        return pm.check(
            REPO,
            agent_identity=IDENTITY,
            is_human=human,
            merged_since=SINCE,
            now=now or datetime(2026, 10, 12, 11, 0, tzinfo=UTC),
            pinned_sha=lambda _merge: pinned,
            pin_hold=pin_hold,
        )

    def all_green(self) -> None:
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))

    def numbers(self, verdict: pm.PostMergeVerdict) -> list[int]:
        return [m.merge.number for m in verdict.merges]


class AutoMergeDerivation(CheckCase):
    def test_app_actor_with_null_enqueuer_is_an_auto_merge(self) -> None:
        self.gh.merged = [merged_pr(timelineItems=enqueued_by(APP_ACTOR, None))]
        self.assertEqual(self.numbers(self.check()), [7001])

    def test_identity_typed_as_user_is_an_auto_merge(self) -> None:
        identity_user = {"__typename": "User", "login": IDENTITY}
        self.gh.merged = [
            merged_pr(timelineItems=enqueued_by(identity_user, identity_user))
        ]
        self.assertEqual(self.numbers(self.check()), [7001])

    def test_human_actor_with_non_human_enqueuer_is_an_auto_merge(self) -> None:
        self.gh.merged = [
            merged_pr(
                timelineItems=enqueued_by(
                    HUMAN, {"__typename": "User", "login": "x[bot]"}
                )
            )
        ]
        self.assertEqual(self.numbers(self.check()), [7001])

    def test_human_enqueue_is_not_an_auto_merge(self) -> None:
        self.gh.merged = [merged_pr(timelineItems=enqueued_by(HUMAN, HUMAN))]
        verdict = self.check()
        self.assertEqual(self.numbers(verdict), [])
        self.assertTrue(verdict.ok)

    def test_dependabot_merge_enqueued_by_github_actions_needs_verification(
        self,
    ) -> None:
        actions = {"__typename": "Bot", "login": "github-actions"}
        self.gh.merged = [merged_pr(timelineItems=enqueued_by(actions, None))]
        verdict = self.check()
        self.assertEqual(self.numbers(verdict), [7001])
        self.assertFalse(verdict.is_verified(verdict.merges[0].merge))

    def test_a_human_merge_without_a_queue_event_is_an_unqueued_merge_warning(
        self,
    ) -> None:
        self.gh.merged = [merged_pr(timelineItems={"nodes": []}, mergedBy=HUMAN)]
        verdict = self.check()
        self.assertEqual(verdict.warnings, ("unqueued-merge:#7001",))
        self.assertEqual(self.numbers(verdict), [])
        self.assertTrue(verdict.ok)

    def test_a_queue_bypassing_merge_by_a_non_human_is_an_auto_merge(self) -> None:
        for merged_by in (None, APP_ACTOR, {"__typename": "Bot", "login": "x"}):
            with self.subTest(merged_by=merged_by):
                self.gh.merged = [
                    merged_pr(timelineItems={"nodes": []}, mergedBy=merged_by)
                ]
                verdict = self.check()
                self.assertEqual(self.numbers(verdict), [7001])
                self.assertEqual(verdict.warnings, ())
                self.assertFalse(verdict.merges[0].merge.queued)

    def test_an_identity_merge_bypassing_the_queue_needs_its_pin(self) -> None:
        self.all_green()
        self.gh.merged = [merged_pr(timelineItems={"nodes": []}, mergedBy=APP_ACTOR)]
        verdict = self.check(pinned=None)
        self.assertTrue(verdict.merges[0].merge.by_identity)
        self.assertEqual(verdict.merges[0].pending, ("read-back-unrecorded",))

    def test_in_flight_and_the_check_derive_the_same_auto_merges(self) -> None:
        slug_user = {"__typename": "User", "login": "agent-lanes"}
        cases = [
            merged_pr(number=1, timelineItems=enqueued_by(HUMAN, HUMAN)),
            merged_pr(number=2, timelineItems=enqueued_by(APP_ACTOR, None)),
            merged_pr(number=3, timelineItems={"nodes": []}, mergedBy=HUMAN),
            merged_pr(number=4, timelineItems={"nodes": []}, mergedBy=None),
            merged_pr(number=5, timelineItems=enqueued_by(slug_user, slug_user)),
        ]
        derived = [pm.policy.derive_auto_merge(pr, human, IDENTITY) for pr in cases]
        self.assertIsNone(derived[0])
        self.assertEqual(derived[2], "unqueued-merge:#3")
        self.assertEqual(
            [(d.number, d.by_identity) for d in derived if isinstance(d, pm.AutoMerge)],
            [(2, True), (4, False), (5, False)],
        )

    def test_merge_before_the_floor_is_not_read(self) -> None:
        self.gh.merged = [
            merged_pr(mergedAt="2026-10-11T23:00:00Z", updatedAt="2026-10-11T23:00:00Z")
        ]
        self.assertEqual(self.numbers(self.check()), [])

    def test_pr_moved_onto_page_one_mid_read_is_read_from_the_reread(
        self,
    ) -> None:
        moved = merged_pr(
            number=7002,
            mergedAt="2026-10-12T09:00:00Z",
            updatedAt="2026-10-12T10:30:00Z",
        )
        old = merged_pr(
            number=6990,
            mergedAt="2026-10-11T23:00:00Z",
            updatedAt="2026-10-12T10:20:00Z",
        )
        self.gh.merged_pages = [
            {
                "pageInfo": {"hasNextPage": True, "endCursor": "c1"},
                "nodes": [merged_pr()],
            },
            {"pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": []},
            {
                "pageInfo": {"hasNextPage": True, "endCursor": "c1"},
                "nodes": [
                    moved,
                    old,
                    merged_pr(),
                ],
            },
        ]
        found = pm._merged_since("o", "r", "main", datetime(2026, 10, 12, tzinfo=UTC))
        self.assertEqual(sorted(pr["number"] for pr in found), [7001, 7002])

    def test_stable_history_across_the_reread_is_readable(self) -> None:
        page = {
            "pageInfo": {"hasNextPage": False, "endCursor": None},
            "nodes": [merged_pr(timelineItems=enqueued_by(HUMAN, HUMAN))],
        }
        self.gh.merged_pages = [page, page]
        self.assertTrue(self.check().readable)

    def test_merged_auto_merge_without_a_number_is_unreadable(self) -> None:
        self.gh.merged = [merged_pr(number=None)]
        verdict = self.check()
        self.assertFalse(verdict.readable)
        self.assertIn("no number", verdict.reason)

    def test_merged_pr_without_a_merge_commit_is_unreadable(self) -> None:
        self.gh.merged = [merged_pr(mergeCommit=None)]
        verdict = self.check()
        self.assertFalse(verdict.readable)
        self.assertFalse(verdict.needs_dispatch)
        self.assertIn("merge commit unknown", verdict.reason)

    def test_unreadable_history_is_not_ok(self) -> None:
        self.gh.fail_reads.add("PostMergeMerged")
        verdict = self.check()
        self.assertFalse(verdict.readable)
        self.assertFalse(verdict.ok)

    def test_naive_floor_is_unreadable(self) -> None:
        verdict = pm.check(
            REPO,
            agent_identity=IDENTITY,
            is_human=human,
            merged_since=datetime(2026, 10, 12, tzinfo=UTC).replace(tzinfo=None),
        )
        self.assertFalse(verdict.ok)
        self.assertEqual(verdict.reason, "merged-since-not-timezone-aware")


class NoCanaryWorkflow(CheckCase):
    """A repository without the canary workflow (#14059: the sandbox's canary
    listing answered `gh: Not Found (HTTP 404)` and every merge was refused as
    unreadable). A 404 with the file absent on the default branch is no
    canary signal; any other failed canary read stays unreadable, and the
    full-run reads are unchanged."""

    CANARY_FILE = ".github/workflows/post-merge-detect-silent-revert.yml"

    def setUp(self) -> None:
        super().setUp()
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))

    def test_a_canary_404_with_no_workflow_file_verifies_on_the_dispatch_run(
        self,
    ) -> None:
        self.gh.workflow_status[pm.CANARY_WORKFLOW] = 404
        verdict = self.check()
        self.assertTrue(verdict.readable, verdict.reason)
        self.assertTrue(verdict.ok)
        self.assertTrue(verdict.merges[0].verified)
        self.assertNotIn("canary-run-pending", verdict.merges[0].pending)

    def test_a_readable_canary_without_runs_still_holds_the_merge(self) -> None:
        verdict = self.check()
        self.assertTrue(verdict.readable)
        self.assertFalse(verdict.merges[0].verified)
        self.assertIn("canary-run-pending", verdict.merges[0].pending)

    def test_a_canary_404_with_the_workflow_file_present_is_unreadable(
        self,
    ) -> None:
        self.gh.workflow_status[pm.CANARY_WORKFLOW] = 404
        self.gh.files[(self.CANARY_FILE, "")] = "on: push\n"
        verdict = self.check()
        self.assertFalse(verdict.readable)
        self.assertFalse(verdict.ok)
        self.assertIn("HTTP 404", verdict.reason)

    def test_other_canary_read_failures_are_unreadable(self) -> None:
        for status in (403, 502):
            with self.subTest(status=status):
                self.gh.workflow_status[pm.CANARY_WORKFLOW] = status
                verdict = self.check()
                self.assertFalse(verdict.readable)
                self.assertFalse(verdict.ok)
                self.assertIn(f"HTTP {status}", verdict.reason)

    def test_a_failed_workflow_file_read_after_a_canary_404_is_unreadable(
        self,
    ) -> None:
        self.gh.workflow_status[pm.CANARY_WORKFLOW] = 404
        self.gh.fail_reads.add(f"contents/{self.CANARY_FILE}")
        verdict = self.check()
        self.assertFalse(verdict.readable)
        self.assertIn("HTTP 502", verdict.reason)

    def test_a_full_run_404_is_still_unreadable(self) -> None:
        self.gh.workflow_status[pm.FULL_RUN_WORKFLOW] = 404
        verdict = self.check()
        self.assertFalse(verdict.readable)
        self.assertIn(f"{pm.FULL_RUN_WORKFLOW}", verdict.reason)
        self.assertIn("HTTP 404", verdict.reason)

    def test_a_canary_404_under_remediate_files_nothing(self) -> None:
        self.gh.workflow_status[pm.CANARY_WORKFLOW] = 404
        out = io.StringIO()
        with (
            contextlib.redirect_stdout(out),
            mock.patch.object(pm, "_default_is_human", return_value=human),
        ):
            code = pm.main(
                [
                    "--repo",
                    REPO,
                    "--agent-identity",
                    IDENTITY,
                    "--since",
                    SINCE.isoformat(),
                    "--remediate",
                ]
            )
        self.assertEqual(code, 0, out.getvalue())
        self.assertEqual(self.gh.writes(), [])


class Verification(CheckCase):
    def test_green_dispatch_canary_and_read_back_verify(self) -> None:
        self.all_green()
        verdict = self.check()
        self.assertTrue(verdict.ok)
        self.assertTrue(verdict.is_verified(verdict.merges[0].merge))

    def test_in_flight_merge_object_is_judged_by_number(self) -> None:
        self.all_green()
        verdict = self.check()
        merge_like = mock.Mock(
            number=7001, merge_commit=MERGE_SHA, head_ref_oid=HEAD_SHA, merged_at="x"
        )
        self.assertTrue(verdict.is_verified(merge_like))
        self.assertFalse(verdict.is_verified(mock.Mock(number=7002)))

    def test_unrecorded_pin_leaves_the_merge_unverified_without_failing(self) -> None:
        self.gh.merged = [identity_merge()]
        self.all_green()
        verdict = self.check(pinned=None)
        self.assertFalse(verdict.merges[0].verified)
        self.assertEqual(verdict.failures, ())

    def test_non_identity_enqueue_verifies_on_dispatch_and_canary_alone(self) -> None:
        self.all_green()
        verdict = self.check(pinned=None)
        self.assertTrue(verdict.merges[0].verified)
        self.assertTrue(verdict.ok)

    def test_non_identity_enqueue_with_no_dispatch_run_stays_unverified(self) -> None:
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))
        self.assertFalse(self.check(pinned=None).merges[0].verified)

    def test_read_back_mismatch_is_a_failure(self) -> None:
        self.gh.merged = [identity_merge()]
        self.all_green()
        verdict = self.check(pinned=OTHER_SHA)
        self.assertEqual([f.signal for f in verdict.failures], ["read-back"])
        self.assertFalse(verdict.ok)

    def test_with_pin_holds_off_a_mismatched_pin_fails_nothing(self) -> None:
        self.gh.merged = [identity_merge()]
        self.all_green()
        verdict = self.check(pinned=OTHER_SHA, pin_hold=False)
        self.assertEqual(verdict.failures, ())
        self.assertTrue(verdict.merges[0].verified)
        self.assertEqual(verdict.pins, {})

    def test_with_pin_holds_off_a_missing_pin_past_the_deadline_fails_nothing(
        self,
    ) -> None:
        self.gh.merged = [identity_merge()]
        self.all_green()
        verdict = self.check(
            pinned=None, pin_hold=False, now=datetime(2026, 10, 20, tzinfo=UTC)
        )
        self.assertEqual(verdict.failures, ())

    def test_dispatch_run_by_another_actor_does_not_verify(self) -> None:
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(11, actor=by("maintainer"), triggering_actor=by("maintainer")),
        )
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))
        self.assertFalse(self.check().merges[0].verified)

    def test_dispatch_run_by_a_user_named_like_the_app_slug_does_not_verify(
        self,
    ) -> None:
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(
                11, actor=by("agent-lanes"), triggering_actor=by("agent-lanes")
            ),
        )
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))
        verdict = self.check()
        self.assertFalse(verdict.merges[0].verified)
        self.assertTrue(verdict.needs_dispatch)

    def test_rerun_by_a_user_named_like_the_app_slug_does_not_clear_a_red_run(
        self,
    ) -> None:
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(
                11,
                run_attempt=2,
                conclusion="success",
                triggering_actor=by("agent-lanes"),
            ),
        )
        self.gh.attempts[(11, 1)] = dispatch_run(11, conclusion="failure")
        verdict = self.check()
        self.assertEqual([f.signal for f in verdict.failures], ["dispatch"])
        self.assertFalse(verdict.merges[0].verified)

    def test_user_enqueuer_named_like_the_app_slug_needs_no_read_back(self) -> None:
        slug_user = {"__typename": "User", "login": "agent-lanes"}
        self.gh.merged = [merged_pr(timelineItems=enqueued_by(slug_user, slug_user))]
        self.all_green()
        self.assertFalse(self.check(pinned=OTHER_SHA).failures)

    def test_dispatch_run_on_a_sha_without_the_merge_does_not_verify(self) -> None:
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(11, head_sha=OTHER_SHA),
        )
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))
        self.assertFalse(self.check().merges[0].verified)

    def test_no_dispatch_run_within_six_hours_is_a_failure(self) -> None:
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))
        before = self.check(now=datetime(2026, 10, 12, 15, 59, tzinfo=UTC))
        self.assertEqual(before.failures, ())
        after = self.check(now=datetime(2026, 10, 12, 16, 1, tzinfo=UTC))
        self.assertEqual([f.signal for f in after.failures], ["dispatch"])

    def test_the_report_records_the_earliest_canary_still_queued_in_a_window(
        self,
    ) -> None:
        self.all_green()
        self.assertIsNone(self.check().report()["outstandingSince"])
        self.gh.add_runs(
            "post-merge-detect-silent-revert.yml",
            "push",
            canary_run(
                20, conclusion=None, status="queued", created_at="2026-10-12T10:00:10Z"
            ),
        )
        verdict = self.check()
        self.assertTrue(verdict.merges[0].verified)
        self.assertEqual(
            verdict.report()["outstandingSince"], "2026-10-12T10:00:10+00:00"
        )

    def test_the_report_records_the_runs_it_listed_finished(self) -> None:
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(11, updated_at="2026-10-12T10:20:00Z"),
        )
        self.gh.add_runs(
            "post-merge-detect-silent-revert.yml",
            "push",
            canary_run(21, updated_at="2026-10-12T10:02:00Z"),
            canary_run(
                20,
                conclusion=None,
                status="queued",
                created_at="2026-10-12T10:00:10Z",
                updated_at="2026-10-12T10:00:10Z",
            ),
        )
        self.assertEqual(
            self.check().report()["judgedRuns"],
            {"11": "2026-10-12T10:20:00Z", "21": "2026-10-12T10:02:00Z"},
        )

    def test_a_run_listed_running_is_not_recorded_in_judged_runs(
        self,
    ) -> None:
        self.gh.merged = [identity_merge()]
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(
                11,
                conclusion=None,
                status="in_progress",
                updated_at="2026-10-12T10:06:00Z",
            ),
        )
        verdict = pm.check(
            REPO,
            agent_identity=IDENTITY,
            is_human=human,
            merged_since=SINCE,
            now=datetime(2026, 10, 12, 11, 0, tzinfo=UTC),
            pinned_sha=lambda _merge: HEAD_SHA,
            lane_merges_only=True,
        )
        self.assertTrue(verdict.readable)
        self.assertNotIn("11", verdict.report()["judgedRuns"])

    def test_red_canary_is_a_failure(self) -> None:
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.gh.add_runs(
            "post-merge-detect-silent-revert.yml",
            "push",
            canary_run(21, conclusion="failure"),
        )
        self.assertEqual([f.signal for f in self.check().failures], ["canary"])

    def test_red_run_after_verification_does_not_count_against_the_merge(self) -> None:
        self.all_green()
        self.gh.add_runs("pr-require-checks.yml", "schedule", schedule_run(31))
        verdict = self.check(now=datetime(2026, 10, 12, 17, 0, tzinfo=UTC))
        self.assertTrue(verdict.merges[0].verified)
        self.assertEqual(verdict.reruns, ())


def auto_merge_event(
    actor: Any,
    kind: str = "AutoMergeEnabledEvent",
    at: str = "2026-10-12T09:40:00Z",
) -> dict[str, Any]:
    """The `autoMerge` connection: the newest auto-merge enable or disable."""
    return {"nodes": [{"__typename": kind, "createdAt": at, "actor": actor}]}


class NativeAutoMerge(CheckCase):
    """Native auto-merge arms a pull request with the App
    token, so GitHub enqueues it under the identity with no pin comment: the
    merge is the identity's and verifies on the dispatch and canary runs."""

    LATE = datetime(2026, 10, 12, 17, 0, tzinfo=UTC)

    def setUp(self) -> None:
        super().setUp()
        self.native(auto_merge_event(APP_ACTOR))

    def native(self, events: dict[str, Any]) -> None:
        self.gh.merged = [identity_merge(autoMerge=events)]

    def check_unpinned(self, now: datetime | None = None) -> pm.PostMergeVerdict:
        def no_pin_read(merge: Any) -> str | None:
            raise AssertionError(f"read the pin of #{merge.number}")

        return pm.check(
            REPO,
            agent_identity=IDENTITY,
            is_human=human,
            merged_since=SINCE,
            now=now or self.LATE,
            pinned_sha=no_pin_read,
        )

    def test_a_native_merge_verifies_without_a_pin_past_the_deadline(self) -> None:
        self.all_green()
        verdict = self.check_unpinned()
        self.assertTrue(verdict.merges[0].merge.by_identity)
        self.assertEqual(verdict.failures, ())
        self.assertTrue(verdict.merges[0].verified)
        self.assertTrue(verdict.ok)

    def test_an_arm_at_the_enqueue_time_is_native(self) -> None:
        self.native(auto_merge_event(APP_ACTOR, at="2026-10-12T09:50:00Z"))
        self.all_green()
        self.assertTrue(self.check_unpinned().merges[0].verified)

    def test_another_enqueue_without_auto_merge_events_stays_readable(self) -> None:
        self.gh.merged = [merged_pr(autoMerge=None)]
        self.all_green()
        verdict = self.check_unpinned()
        self.assertTrue(verdict.readable)
        self.assertTrue(verdict.merges[0].verified)

    def test_a_native_merge_with_no_dispatch_run_asks_for_one(self) -> None:
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))
        verdict = self.check_unpinned(datetime(2026, 10, 12, 11, 0, tzinfo=UTC))
        self.assertEqual(verdict.merges[0].pending, ("dispatch-run-pending",))
        self.assertTrue(verdict.needs_dispatch)

    def test_a_native_merge_is_judged_by_the_lane(self) -> None:
        self.all_green()
        verdict = pm.check(
            REPO,
            agent_identity=IDENTITY,
            is_human=human,
            merged_since=SINCE,
            now=self.LATE,
            lane_merges_only=True,
        )
        self.assertEqual(self.numbers(verdict), [7001])
        self.assertTrue(verdict.merges[0].verified)

    def test_a_red_main_after_a_native_merge_demotes(self) -> None:
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(11, "failure", run_attempt=2, triggering_actor=by(IDENTITY)),
        )
        self.gh.attempts[(11, 1)] = dispatch_run(11, conclusion="failure")
        verdict = self.check_unpinned()
        self.assertEqual(
            [(f.signal, f.merge.number) for f in verdict.failures], [("dispatch", 7001)]
        )
        self.assertFalse(verdict.ok)

    def test_a_red_canary_after_a_native_merge_demotes(self) -> None:
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.gh.add_runs(
            "post-merge-detect-silent-revert.yml",
            "push",
            canary_run(21, conclusion="failure"),
        )
        self.assertEqual([f.signal for f in self.check_unpinned().failures], ["canary"])

    def test_a_gate_merge_still_fails_its_read_back_past_the_deadline(self) -> None:
        self.native({"nodes": []})
        self.all_green()
        verdict = self.check(pinned=None, now=self.LATE)
        self.assertEqual([f.signal for f in verdict.failures], ["read-back"])

    def test_the_pin_stays_required_unless_the_identity_armed_before_the_enqueue(
        self,
    ) -> None:
        slug_user = {"__typename": "User", "login": "agent-lanes"}
        cases = {
            "disarmed since": auto_merge_event(APP_ACTOR, "AutoMergeDisabledEvent"),
            "armed after the enqueue": auto_merge_event(
                APP_ACTOR, at="2026-10-12T09:55:00Z"
            ),
            "armed by a person": auto_merge_event(HUMAN),
            "armed by a user named like the app": auto_merge_event(slug_user),
        }
        self.all_green()
        for name, events in cases.items():
            with self.subTest(name):
                self.native(events)
                verdict = self.check(pinned=None, now=self.LATE)
                self.assertEqual([f.signal for f in verdict.failures], ["read-back"])

    def test_an_identity_arm_on_a_pull_request_it_did_not_open_needs_its_pin(
        self,
    ) -> None:
        self.all_green()
        for name, fields in {
            "opened by a person": {"author": HUMAN},
            "from a fork": {"isCrossRepository": True},
            "unknown origin": {"isCrossRepository": None},
        }.items():
            with self.subTest(name):
                self.gh.merged = [
                    identity_merge(autoMerge=auto_merge_event(APP_ACTOR), **fields)
                ]
                verdict = self.check(pinned=None, now=self.LATE)
                self.assertEqual([f.signal for f in verdict.failures], ["read-back"])

    def test_a_queue_bypassing_native_merge_needs_no_pin(self) -> None:
        self.gh.merged = [
            merged_pr(
                timelineItems={"nodes": []},
                mergedBy=APP_ACTOR,
                autoMerge=auto_merge_event(APP_ACTOR),
            )
        ]
        self.all_green()
        self.assertTrue(self.check_unpinned().ok)

    def test_an_identity_merge_without_its_auto_merge_events_is_unreadable(
        self,
    ) -> None:
        for events in (None, {"nodes": None}):
            with self.subTest(events=events):
                self.native(events)
                verdict = self.check(now=self.LATE)
                self.assertFalse(verdict.readable)
                self.assertIn("no auto-merge events", verdict.reason)


PARENT_SHA = "6" * 40
PIPELINE = "docs/conventions/pr-pipeline.yaml"


def enqueue(actor: Any, enqueuer: Any, at: str = "2026-10-12T09:50:00Z") -> dict:
    return {"createdAt": at, "actor": actor, "enqueuer": enqueuer}


def immediate_enqueue(
    *enqueues: dict[str, Any], earlier: bool = False, **overrides: Any
) -> dict[str, Any]:
    """The identity's pull request armed while already mergeable, shaped like
    #9554: GitHub enqueued it at once, so the timeline holds only the
    identity's `AddedToMergeQueueEvent` and no auto-merge event."""
    fields: dict[str, Any] = {
        "timelineItems": {
            "pageInfo": {"hasPreviousPage": earlier},
            "nodes": list(enqueues)
            or [enqueue(APP_ACTOR, {"__typename": "User", "login": IDENTITY})],
        },
        "autoMerge": {"nodes": []},
        "mergeCommit": {"oid": MERGE_SHA, "parents": {"nodes": [{"oid": PARENT_SHA}]}},
    }
    fields.update(overrides)
    return merged_pr(**fields)


class ImmediateEnqueueNativeArm(CheckCase):
    """Under `merge.lane-prs: native` the gate never enqueues the lanes App's
    pull requests, so an identity enqueue with no auto-merge event is the
    native arm's immediate enqueue (#9554) and has no pin to read back."""

    LATE = NativeAutoMerge.LATE

    def setUp(self) -> None:
        super().setUp()
        self.gh.merged = [immediate_enqueue()]
        self.lane_prs("native")

    def lane_prs(self, value: str | None, sha: str = PARENT_SHA) -> None:
        text = "version: 2\nmerge:\n  rung: C2\n"
        if value is not None:
            text += f"  lane-prs: {value}\n"
        self.gh.files[(PIPELINE, sha)] = text

    def check_unpinned(
        self, now: datetime | None = None, pin: str | None = None
    ) -> pm.PostMergeVerdict:
        """The check with `pin` as every pin read's answer (None: no pin),
        recording which merges' pins it read in `self.pin_reads`."""
        self.pin_reads: list[int] = []

        def pin_read(merge: Any) -> str | None:
            self.pin_reads.append(merge.number)
            return pin

        return pm.check(
            REPO,
            agent_identity=IDENTITY,
            is_human=human,
            merged_since=SINCE,
            now=now or self.LATE,
            pinned_sha=pin_read,
        )

    def read_back_failures(self) -> list[str]:
        return [f.signal for f in self.check(pinned=None, now=self.LATE).failures]

    def test_with_no_pin_it_verifies_with_nothing_pending(self) -> None:
        self.all_green()
        for now in (datetime(2026, 10, 12, 11, 0, tzinfo=UTC), self.LATE):
            with self.subTest(now=now):
                verdict = self.check_unpinned(now)
                self.assertEqual(verdict.failures, ())
                self.assertEqual(verdict.merges[0].pending, ())
                self.assertTrue(verdict.merges[0].verified)
                self.assertTrue(verdict.ok)
                self.assertEqual(self.pin_reads, [7001])

    def test_a_pin_at_the_merged_head_verifies(self) -> None:
        self.all_green()
        verdict = self.check_unpinned(pin=HEAD_SHA)
        self.assertEqual(verdict.failures, ())
        self.assertEqual(verdict.merges[0].pending, ())
        self.assertTrue(verdict.merges[0].verified)

    def test_the_report_records_each_pin_it_read_once(self) -> None:
        self.all_green()
        for pin in (HEAD_SHA, None):
            with self.subTest(pin=pin):
                report = self.check_unpinned(pin=pin).report()
                self.assertEqual(report["pins"], {"7001": pin})
                self.assertEqual(self.pin_reads, [7001])

    def test_a_pin_at_another_head_fails_the_read_back(self) -> None:
        self.all_green()
        verdict = self.check_unpinned(pin=OTHER_SHA)
        self.assertEqual([f.signal for f in verdict.failures], ["read-back"])
        self.assertIn(f"is not the pinned {OTHER_SHA}", verdict.failures[0].detail)
        self.assertFalse(verdict.ok)

    def test_a_null_enqueuer_and_an_absent_lane_prs_are_native(self) -> None:
        self.gh.merged = [immediate_enqueue(enqueue(APP_ACTOR, None))]
        self.lane_prs(None)
        self.all_green()
        self.assertTrue(self.check_unpinned().ok)

    def test_lane_prs_is_read_at_the_merge_parent_not_the_merge(self) -> None:
        self.lane_prs("gate")
        self.lane_prs("native", sha=MERGE_SHA)
        self.all_green()
        self.assertEqual(self.read_back_failures(), ["read-back"])

    def assert_pin_required(
        self, value: str | None, *enqueues: dict[str, Any], **fields: Any
    ) -> None:
        """Each case changes one condition of the #9554 shape, so removing
        only that condition's guard makes the merge native and the test red."""
        self.all_green()
        self.lane_prs(value)
        self.gh.merged = [immediate_enqueue(*enqueues, **fields)]
        self.assertEqual(self.read_back_failures(), ["read-back"])

    def test_a_pull_request_a_person_opened_needs_its_pin(self) -> None:
        self.assert_pin_required("native", author=HUMAN)

    def test_a_cross_repository_pull_request_needs_its_pin(self) -> None:
        self.assert_pin_required("native", isCrossRepository=True)

    def test_an_auto_merge_event_keeps_the_enable_rule(self) -> None:
        self.assert_pin_required(
            "native", autoMerge=auto_merge_event(APP_ACTOR, "AutoMergeDisabledEvent")
        )

    def test_a_human_enqueue_actor_needs_its_pin(self) -> None:
        self.assert_pin_required("native", enqueue(HUMAN, APP_ACTOR))

    def test_a_human_enqueuer_needs_its_pin(self) -> None:
        self.assert_pin_required("native", enqueue(APP_ACTOR, HUMAN))

    def test_a_human_enqueue_before_the_identitys_needs_its_pin(self) -> None:
        self.assert_pin_required(
            "native",
            enqueue(HUMAN, HUMAN, "2026-10-12T09:00:00Z"),
            enqueue(APP_ACTOR, APP_ACTOR),
        )

    def test_no_recorded_enqueue_needs_the_pin(self) -> None:
        self.assert_pin_required(
            "native",
            timelineItems={"pageInfo": {"hasPreviousPage": False}, "nodes": []},
            mergedBy=APP_ACTOR,
        )

    def test_enqueues_older_than_the_read_need_the_pin(self) -> None:
        self.assert_pin_required("native", earlier=True)

    def test_no_merge_parent_needs_the_pin(self) -> None:
        self.assert_pin_required("native", mergeCommit={"oid": MERGE_SHA})
        self.assertFalse(any("/contents/" in a for c in self.gh.calls for a in c))

    def test_lane_prs_gate_at_the_parent_needs_the_pin(self) -> None:
        self.assert_pin_required("gate")

    def test_lane_prs_neither_native_nor_gate_needs_the_pin(self) -> None:
        self.assert_pin_required("sometimes")

    def test_a_gate_enqueue_under_gate_reads_its_pin_back(self) -> None:
        self.lane_prs("gate")
        self.all_green()
        verdict = self.check(pinned=OTHER_SHA, now=self.LATE)
        self.assertEqual([f.signal for f in verdict.failures], ["read-back"])
        self.assertIn(f"is not the pinned {OTHER_SHA}", verdict.failures[0].detail)
        self.assertTrue(self.check(pinned=HEAD_SHA, now=self.LATE).merges[0].verified)

    def test_an_unreadable_config_keeps_the_pin_and_the_verdict_readable(self) -> None:
        self.gh.fail_reads.add(f"/contents/{PIPELINE}")
        self.all_green()
        verdict = self.check(pinned=None)
        self.assertTrue(verdict.readable)
        self.assertEqual(verdict.merges[0].pending, ("read-back-unrecorded",))
        self.assertEqual(self.read_back_failures(), ["read-back"])

    def test_an_arm_pinned_before_its_immediate_enqueue_verifies(self) -> None:
        self.lane_prs("gate")
        self.all_green()
        verdict = self.check(pinned=HEAD_SHA)
        self.assertEqual(verdict.merges[0].pending, ())
        self.assertTrue(verdict.merges[0].verified)
        self.assertTrue(verdict.ok)

    def test_one_config_read_per_parent_and_none_for_an_armed_merge(self) -> None:
        self.gh.merged = [
            immediate_enqueue(number=7001),
            immediate_enqueue(number=7002),
            identity_merge(number=7003, autoMerge=auto_merge_event(APP_ACTOR)),
        ]
        self.all_green()
        self.assertTrue(self.check_unpinned().ok)
        self.assertEqual(sorted(self.pin_reads), [7001, 7002])
        reads = [
            c for c in self.gh.calls if any(f"/contents/{PIPELINE}" in a for a in c)
        ]
        self.assertEqual(len(reads), 1)


class LanePrsConfig(unittest.TestCase):
    def lane_prs(self, line: str) -> str | None:
        text = f"version: 2\nmerge:\n  rung: C2\n{line}"
        return pm.policy.read_config_at(
            REPO,
            "a" * 40,
            file_at=lambda path, _sha: text if path == pm.policy.CONFIG_PATH else None,
        ).lane_prs

    def test_lane_prs_is_native_or_gate_and_absent_is_native(self) -> None:
        self.assertEqual(self.lane_prs("  lane-prs: native\n"), "native")
        self.assertEqual(self.lane_prs("  lane-prs: gate\n"), "gate")
        self.assertEqual(self.lane_prs(""), "native")
        self.assertIsNone(self.lane_prs("  lane-prs: off\n"))

    def test_no_pipeline_file_has_no_lane_prs(self) -> None:
        config = pm.policy.read_config_at(REPO, "a" * 40, file_at=lambda _p, _s: None)
        self.assertIsNone(config.lane_prs)


class RunsOffTheBranch(CheckCase):
    """A run on a tag named like the branch reports the branch as its
    `head_branch`. Its commit may descend from the merge, yet it is not on
    `refs/heads/main`, so it is neither the merge's evidence nor its failure."""

    def setUp(self) -> None:
        super().setUp()
        self.gh.descendants.add(FORK_SHA)

    def test_a_red_schedule_run_off_the_branch_is_not_charged(self) -> None:
        self.all_green()
        self.gh.add_runs(
            "pr-require-checks.yml",
            "schedule",
            schedule_run(31, head_sha=FORK_SHA, created_at="2026-10-12T10:02:00Z"),
        )
        verdict = self.check()
        self.assertEqual(verdict.failures, ())
        self.assertEqual(verdict.reruns, ())
        self.assertTrue(verdict.merges[0].verified)

    def test_a_red_canary_off_the_branch_is_not_charged(self) -> None:
        self.all_green()
        self.gh.add_runs(
            "post-merge-detect-silent-revert.yml",
            "push",
            canary_run(22, conclusion="failure", head_sha=FORK_SHA),
        )
        self.assertEqual(self.check().failures, ())

    def test_a_green_dispatch_off_the_branch_does_not_verify(self) -> None:
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(11, head_sha=FORK_SHA),
        )
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))
        verdict = self.check()
        self.assertFalse(verdict.merges[0].verified)
        self.assertTrue(verdict.needs_dispatch)


class DroppedDispatchListing(CheckCase):
    """A listing that answers without runs it holds (a degraded API) must
    not read as "no dispatch run": past the deadline, a read by the merge
    commit that finds a run the listing lacked leaves the verdict unreadable,
    and only a read that also finds none lets the failure stand."""

    LATE = datetime(2026, 10, 12, 16, 1, tzinfo=UTC)

    def setUp(self) -> None:
        super().setUp()
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))

    def unlisted_lane_dispatch(self) -> None:
        """A green run dispatched by the agent identity at the merge commit,
        which the dispatch listing drops."""
        self.gh.unlisted[("pr-require-checks.yml", "workflow_dispatch")] = [
            dispatch_run(11, head_sha=MERGE_SHA)
        ]

    def test_a_run_the_listing_dropped_makes_the_verdict_unreadable(self) -> None:
        self.unlisted_lane_dispatch()
        verdict = self.check(now=self.LATE)
        self.assertFalse(verdict.readable)
        self.assertTrue(verdict.reason.startswith("unreadable:"), verdict.reason)
        self.assertIn("lacked a run", verdict.reason)
        self.assertEqual(verdict.failures, ())

    def test_a_dropped_run_files_no_record_under_remediate(self) -> None:
        self.unlisted_lane_dispatch()
        out = io.StringIO()
        with (
            contextlib.redirect_stdout(out),
            mock.patch.object(pm, "_default_is_human", return_value=human),
        ):
            code = pm.main(
                [
                    "--repo",
                    REPO,
                    "--agent-identity",
                    IDENTITY,
                    "--since",
                    SINCE.isoformat(),
                    "--remediate",
                ]
            )
        self.assertEqual(code, 3)
        self.assertNotIn(
            f"repos/{REPO}/issues", [w[3] for w in self.gh.writes() if len(w) > 3]
        )

    def test_no_run_at_the_merge_commit_leaves_the_failure_standing(self) -> None:
        verdict = self.check(now=self.LATE)
        self.assertTrue(verdict.readable)
        self.assertEqual([f.signal for f in verdict.failures], ["dispatch"])
        self.assertTrue(
            any(
                f"head_sha={MERGE_SHA}" in " ".join(c)
                and "event=workflow_dispatch" in " ".join(c)
                for c in self.gh.calls
            )
        )

    def descendant_merge(self, committed: str) -> None:
        """A second merge at LATER_SHA, a descendant of the first, committed
        at `committed`, with the only lane dispatch at it dropped."""
        self.gh.merged = [
            merged_pr(),
            merged_pr(
                number=7002,
                url=f"https://github.com/{REPO}/pull/7002",
                mergedAt="2026-10-12T10:02:00Z",
                updatedAt="2026-10-12T10:02:05Z",
                mergeCommit={"oid": LATER_SHA},
            ),
        ]
        self.unlisted_lane_dispatch()
        self.gh.unlisted[("pr-require-checks.yml", "workflow_dispatch")][0][
            "head_sha"
        ] = LATER_SHA
        self.gh.branch_commits = [commit_on_main(LATER_SHA, committed)]

    def test_a_dropped_run_at_a_descendant_makes_the_verdict_unreadable(
        self,
    ) -> None:
        self.descendant_merge("2026-10-12T10:02:00Z")
        verdict = self.check(now=self.LATE)
        self.assertFalse(verdict.readable)
        self.assertIn("lacked a run", verdict.reason)
        self.assertEqual(verdict.failures, ())

    def reads_by_sha(self, sha: str) -> bool:
        return any(f"head_sha={sha}" in " ".join(c) for c in self.gh.calls)

    def test_a_dropped_run_off_the_branch_leaves_the_failure_standing(
        self,
    ) -> None:
        self.gh.descendants.add(FORK_SHA)
        self.gh.branch_commits = [commit_on_main(FORK_SHA, "2026-10-12T15:00:00Z")]
        self.gh.unlisted[("pr-require-checks.yml", "workflow_dispatch")] = [
            dispatch_run(11, head_sha=FORK_SHA)
        ]
        verdict = self.check(now=self.LATE)
        self.assertTrue(self.reads_by_sha(FORK_SHA))
        self.assertTrue(verdict.readable, verdict.reason)
        self.assertEqual([f.signal for f in verdict.failures], ["dispatch"])

    def test_a_descendant_in_the_window_is_read_by_sha(self) -> None:
        self.gh.branch_commits = [commit_on_main(LATER_SHA, "2026-10-12T15:00:00Z")]
        verdict = self.check(now=self.LATE)
        self.assertTrue(self.reads_by_sha(LATER_SHA))
        self.assertEqual([f.signal for f in verdict.failures], ["dispatch"])

    def test_a_descendant_committed_after_the_deadline_is_not_read(self) -> None:
        self.gh.branch_commits = [commit_on_main(LATER_SHA, "2026-10-12T16:00:01Z")]
        self.check(now=self.LATE)
        self.assertFalse(self.reads_by_sha(LATER_SHA))
        self.assertTrue(self.reads_by_sha(MERGE_SHA))

    def test_a_window_commit_not_descending_from_the_merge_is_not_read(
        self,
    ) -> None:
        self.gh.branch_commits = [commit_on_main(OTHER_SHA, "2026-10-12T15:00:00Z")]
        verdict = self.check(now=self.LATE)
        self.assertFalse(self.reads_by_sha(OTHER_SHA))
        self.assertEqual([f.signal for f in verdict.failures], ["dispatch"])

    def test_more_than_250_later_commits_read_without_raising(self) -> None:
        shas = [f"{i:040x}" for i in range(1, 301)]
        self.gh.descendants |= set(shas)
        self.gh.branch_commits = [
            commit_on_main(sha, "2026-10-12T12:00:00Z") for sha in shas
        ]
        verdict = self.check(now=self.LATE)
        self.assertTrue(verdict.readable, verdict.reason)
        self.assertTrue(self.reads_by_sha(shas[-1]))
        self.assertEqual([f.signal for f in verdict.failures], ["dispatch"])

    def test_a_failed_window_listing_is_unreadable(self) -> None:
        self.gh.fail_reads.add(f"repos/{REPO}/commits?")
        verdict = self.check(now=self.LATE)
        self.assertFalse(verdict.readable)
        self.assertEqual(verdict.failures, ())

    def test_a_dropped_run_after_the_deadline_leaves_the_failure_standing(
        self,
    ) -> None:
        self.unlisted_lane_dispatch()
        self.gh.unlisted[("pr-require-checks.yml", "workflow_dispatch")][0][
            "created_at"
        ] = "2026-10-12T16:00:01Z"
        verdict = self.check(now=datetime(2026, 10, 12, 17, 0, tzinfo=UTC))
        self.assertTrue(verdict.readable, verdict.reason)
        self.assertEqual([f.signal for f in verdict.failures], ["dispatch"])

    def test_a_dropped_run_by_another_actor_leaves_the_failure_standing(
        self,
    ) -> None:
        self.gh.unlisted[("pr-require-checks.yml", "workflow_dispatch")] = [
            dispatch_run(
                11,
                head_sha=MERGE_SHA,
                actor=by("maintainer"),
                triggering_actor=by("maintainer"),
            )
        ]
        verdict = self.check(now=self.LATE)
        self.assertTrue(verdict.readable, verdict.reason)
        self.assertEqual([f.signal for f in verdict.failures], ["dispatch"])

    def test_a_dropped_row_of_another_event_leaves_the_failure_standing(
        self,
    ) -> None:
        self.unlisted_lane_dispatch()
        self.gh.unlisted[("pr-require-checks.yml", "workflow_dispatch")][0]["event"] = (
            "schedule"
        )
        verdict = self.check(now=self.LATE)
        self.assertTrue(verdict.readable, verdict.reason)
        self.assertEqual([f.signal for f in verdict.failures], ["dispatch"])

    def test_a_listed_row_of_another_event_or_head_repository_is_dropped(
        self,
    ) -> None:
        for mismatch in (
            {"event": "schedule"},
            {"head_repository": {"full_name": "outsider/example-repo"}},
        ):
            with self.subTest(mismatch=mismatch):
                self.gh.runs[("pr-require-checks.yml", "workflow_dispatch")] = [
                    dispatch_run(11, **mismatch)
                ]
                self.assertFalse(self.check().merges[0].verified)
        self.gh.runs[("pr-require-checks.yml", "workflow_dispatch")] = [
            dispatch_run(11)
        ]
        self.assertTrue(self.check().merges[0].verified)

    def red_canary_listing(self, size: int, total: int | None = None) -> None:
        """A canary listing of `size` runs, the first red, and a green
        dispatch run: read as complete, the merge fails on the canary."""
        self.gh.runs[("pr-require-checks.yml", "workflow_dispatch")] = [
            dispatch_run(11)
        ]
        self.gh.runs[("post-merge-detect-silent-revert.yml", "push")] = [
            canary_run(21, conclusion="failure")
        ] + [canary_run(22 + i) for i in range(size - 1)]
        if total is not None:
            self.gh.total_counts[("post-merge-detect-silent-revert.yml", "push")] = (
                total
            )

    def test_a_listing_one_under_the_search_cap_reads_as_complete(self) -> None:
        self.red_canary_listing(999)
        verdict = self.check()
        self.assertTrue(verdict.readable, verdict.reason)
        self.assertEqual([f.signal for f in verdict.failures], ["canary"])

    def spread_canary_listing(self, size: int) -> None:
        """A canary listing of `size` runs one second apart, the oldest red:
        past the cap, one search serves only the newest 1,000, without it."""
        self.gh.runs[("pr-require-checks.yml", "workflow_dispatch")] = [
            dispatch_run(11)
        ]
        start = datetime(2026, 10, 12, 10, 0, 30, tzinfo=UTC)
        self.gh.runs[("post-merge-detect-silent-revert.yml", "push")] = [
            canary_run(
                21 + i,
                conclusion="failure" if i == 0 else "success",
                created_at=f"{start + timedelta(seconds=i):%Y-%m-%dT%H:%M:%SZ}",
            )
            for i in range(size)
        ]

    def canary_listing_calls(self) -> list[str]:
        return [
            " ".join(c)
            for c in self.gh.calls
            if "post-merge-detect-silent-revert.yml/runs?" in " ".join(c)
        ]

    def test_a_listing_past_the_search_cap_is_read_whole_in_windows(self) -> None:
        self.spread_canary_listing(1792)
        verdict = self.check()
        self.assertTrue(verdict.readable, verdict.reason)
        self.assertEqual([f.signal for f in verdict.failures], ["canary"])
        calls = self.canary_listing_calls()
        self.assertEqual(len(calls), 2 + 1 + 9 + 10)
        self.assertTrue(all("created=" in c for c in calls))

    def test_a_listing_under_the_search_cap_reads_its_pages_once(self) -> None:
        self.spread_canary_listing(999)
        verdict = self.check()
        self.assertTrue(verdict.readable, verdict.reason)
        self.assertEqual(len(self.canary_listing_calls()), 10)

    def test_a_count_below_the_runs_listed_is_unreadable(self) -> None:
        for total in (150, 200, 0):
            with self.subTest(total=total):
                self.gh.calls.clear()
                self.spread_canary_listing(250)
                self.gh.total_counts[
                    ("post-merge-detect-silent-revert.yml", "push")
                ] = total
                verdict = self.check()
                self.assertFalse(verdict.readable)
                self.assertIn(f"total_count {total}, but 250 returned", verdict.reason)
                self.assertEqual(verdict.failures, ())
                self.assertEqual(len(self.canary_listing_calls()), 3)

    def test_a_count_on_a_page_boundary_reads_one_empty_page(self) -> None:
        self.spread_canary_listing(200)
        verdict = self.check()
        self.assertTrue(verdict.readable, verdict.reason)
        self.assertEqual([f.signal for f in verdict.failures], ["canary"])
        self.assertEqual(len(self.canary_listing_calls()), 3)

    def test_a_split_past_the_window_read_bound_is_unreadable(self) -> None:
        self.spread_canary_listing(1792)
        with mock.patch.object(pm, "RUN_WINDOW_READS", 2):
            verdict = self.check()
        self.assertFalse(verdict.readable)
        self.assertIn("search cap", verdict.reason)
        self.assertIn("past 2 window reads", verdict.reason)
        self.assertEqual(verdict.failures, ())

    def test_a_full_run_listing_past_the_search_cap_is_read_whole(self) -> None:
        start = datetime(2026, 10, 12, 10, 5, tzinfo=UTC)
        self.gh.runs[("pr-require-checks.yml", "workflow_dispatch")] = [
            dispatch_run(
                100 + i,
                created_at=f"{start + timedelta(seconds=i):%Y-%m-%dT%H:%M:%SZ}",
            )
            for i in range(1500)
        ]
        runs = pm._runs(
            *REPO.split("/"),
            pm.FULL_RUN_WORKFLOW,
            "workflow_dispatch",
            "main",
            SINCE,
            datetime(2026, 10, 12, 17, 0, tzinfo=UTC),
        )
        self.assertEqual(sorted(r.id for r in runs), list(range(100, 1600)))

    def test_a_listing_at_the_search_cap_is_unreadable(self) -> None:
        for total in (1000, 1500):
            with self.subTest(total=total):
                self.red_canary_listing(1000, total)
                verdict = self.check()
                self.assertFalse(verdict.readable)
                self.assertIn("search cap", verdict.reason)
                self.assertEqual(verdict.failures, ())

    def test_a_one_second_window_at_the_search_cap_cannot_split(self) -> None:
        self.red_canary_listing(1000)
        second = datetime(2026, 10, 12, 10, 0, 30, tzinfo=UTC)
        with self.assertRaises(pm.PostMergeReadError) as raised:
            pm._runs(
                *REPO.split("/"),
                pm.CANARY_WORKFLOW,
                "push",
                "main",
                second,
                second + timedelta(seconds=1),
            )
        self.assertIn(
            "runs created 2026-10-12T10:00:30Z..2026-10-12T10:00:30Z: "
            "total_count 1000, at the 1000-run search cap",
            str(raised.exception),
        )
        self.assertNotIn("window reads", str(raised.exception))

    def test_a_listing_at_the_search_cap_files_no_record_under_remediate(
        self,
    ) -> None:
        self.red_canary_listing(1000)
        out = io.StringIO()
        with (
            contextlib.redirect_stdout(out),
            mock.patch.object(pm, "_default_is_human", return_value=human),
        ):
            code = pm.main(
                [
                    "--repo",
                    REPO,
                    "--agent-identity",
                    IDENTITY,
                    "--since",
                    SINCE.isoformat(),
                    "--remediate",
                ]
            )
        self.assertEqual(code, 3)
        self.assertEqual(self.gh.writes(), [])

    def test_a_short_listing_claiming_past_the_cap_is_unreadable(self) -> None:
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.gh.runs[("post-merge-detect-silent-revert.yml", "push")] = [
            canary_run(21 + i) for i in range(50)
        ]
        self.gh.total_counts[("post-merge-detect-silent-revert.yml", "push")] = 1500
        verdict = self.check()
        self.assertFalse(verdict.readable)
        self.assertIn("total_count 1500", verdict.reason)

    def test_a_listing_under_the_search_cap_and_short_is_unreadable(self) -> None:
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.gh.runs[("post-merge-detect-silent-revert.yml", "push")] = [
            canary_run(21 + i) for i in range(40)
        ]
        self.gh.total_counts[("post-merge-detect-silent-revert.yml", "push")] = 50
        verdict = self.check()
        self.assertFalse(verdict.readable)
        self.assertIn("total_count 50", verdict.reason)

    def test_a_failed_read_by_the_merge_commit_is_unreadable(self) -> None:
        self.gh.fail_reads.add(f"head_sha={MERGE_SHA}")
        verdict = self.check(now=self.LATE)
        self.assertFalse(verdict.readable)
        self.assertEqual(verdict.failures, ())

    def test_a_listing_short_of_its_total_count_is_unreadable(self) -> None:
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.gh.total_counts[("pr-require-checks.yml", "workflow_dispatch")] = 2
        verdict = self.check()
        self.assertFalse(verdict.readable)
        self.assertIn("total_count", verdict.reason)

    def test_a_listing_matching_its_total_count_reads(self) -> None:
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.gh.total_counts[("pr-require-checks.yml", "workflow_dispatch")] = 1
        verdict = self.check()
        self.assertTrue(verdict.readable)
        self.assertTrue(verdict.merges[0].verified)


class Attribution(CheckCase):
    def setUp(self) -> None:
        super().setUp()
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))

    def test_red_schedule_run_needs_one_rerun_before_it_demotes(self) -> None:
        self.gh.add_runs(
            "pr-require-checks.yml",
            "schedule",
            schedule_run(31, created_at="2026-10-12T10:30:00Z"),
        )
        verdict = self.check()
        self.assertEqual(verdict.failures, ())
        self.assertEqual([r.run_id for r in verdict.reruns], [31])
        self.assertFalse(verdict.merges[0].verified)

    def test_red_again_after_the_rerun_demotes(self) -> None:
        self.gh.add_runs(
            "pr-require-checks.yml",
            "schedule",
            schedule_run(
                31,
                run_attempt=2,
                triggering_actor=by(IDENTITY),
                created_at="2026-10-12T10:30:00Z",
            ),
        )
        self.gh.attempts[(31, 1)] = schedule_run(31, created_at="2026-10-12T10:30:00Z")
        verdict = self.check()
        self.assertEqual(
            [(f.signal, f.merge.number) for f in verdict.failures], [("schedule", 7001)]
        )
        self.assertEqual(verdict.failures[0].run_url, f"{RUN_URL}/31/attempts/2")

    def test_green_on_the_rerun_records_a_flake_and_no_failure(self) -> None:
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(11, run_attempt=2, conclusion="success"),
        )
        self.gh.attempts[(11, 1)] = dispatch_run(11, conclusion="failure")
        verdict = self.check()
        self.assertEqual(verdict.failures, ())
        self.assertEqual(
            verdict.flakes, (f"https://github.com/{REPO}/actions/runs/11",)
        )
        self.assertTrue(verdict.merges[0].verified)

    def test_a_rerun_the_wrapper_did_not_trigger_does_not_clear_a_red_run(self) -> None:
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(
                11,
                run_attempt=2,
                conclusion="success",
                triggering_actor=by("maintainer"),
            ),
        )
        self.gh.attempts[(11, 1)] = dispatch_run(11, conclusion="failure")
        self.assertEqual([f.signal for f in self.check().failures], ["dispatch"])


class Baseline(CheckCase):
    """The owner's rule (#7767): a red full run counts against a merge only for
    a check that was not failing on the newest completed run of the same event
    before the merge; with no such run it counts, as before. The gitleaks gate
    scans every branch on these events, so it counts against no merge. The
    job and annotation shapes are those of pr-require-checks run 39049428637."""

    BEFORE = "2026-10-12T09:30:00Z"
    SIGHTING = f"{RUN_URL}/31/attempts/2"

    def setUp(self) -> None:
        super().setUp()
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))

    def red_after_merge(self, *jobs: dict[str, Any]) -> None:
        """Schedule run 31 after the merge, red again on the wrapper's re-run."""
        after = "2026-10-12T10:30:00Z"
        self.gh.add_runs(
            "pr-require-checks.yml",
            "schedule",
            schedule_run(
                31, run_attempt=2, triggering_actor=by(IDENTITY), created_at=after
            ),
        )
        self.gh.attempts[(31, 1)] = schedule_run(31, created_at=after)
        if jobs:
            self.gh.jobs[(31, 2)] = list(jobs)

    def before_merge(self, conclusion: str, *jobs: dict[str, Any]) -> None:
        self.gh.add_runs(
            "pr-require-checks.yml",
            "schedule",
            schedule_run(30, conclusion, head_sha=HEAD_SHA, created_at=self.BEFORE),
        )
        if jobs:
            self.gh.jobs[(30, 1)] = list(jobs)

    def test_a_baseline_run_on_a_commit_not_on_main_is_ignored(self) -> None:
        self.gh.add_runs(
            "pr-require-checks.yml",
            "schedule",
            schedule_run(30, "failure", head_sha=FORK_SHA, created_at=self.BEFORE),
        )
        self.gh.jobs[(30, 1)] = [failed_job(301, "Test Bash", "Run the bash tests")]
        self.red_after_merge(failed_job(312, "Test Bash", "Run the bash tests"))
        verdict = self.check()
        self.assertEqual([f.signal for f in verdict.failures], ["schedule"])

    def test_a_check_already_red_before_the_merge_is_not_charged_to_it(self) -> None:
        self.before_merge("failure", failed_job(301, "Test Bash", "Run the bash tests"))
        self.red_after_merge(failed_job(312, "Test Bash", "Run the bash tests"))
        verdict = self.check()
        self.assertEqual(verdict.failures, ())
        self.assertEqual(verdict.unattributed, (self.SIGHTING,))
        self.assertEqual(verdict.report()["unattributed"], [self.SIGHTING])

    def red_in_window(self, *, baseline: str = "failure") -> None:
        """Schedule run 31 (10:02Z, on LATER_SHA), red again on the identity's
        re-run inside the window that green dispatch run 11 (10:05Z, also on
        LATER_SHA) closes; `baseline` is run 30's conclusion before the merge."""
        bash = failed_job(301, "Test Bash", "Run the bash tests")
        self.before_merge(baseline, *([bash] if baseline == "failure" else []))
        at = "2026-10-12T10:02:00Z"
        self.gh.add_runs(
            "pr-require-checks.yml",
            "schedule",
            schedule_run(
                31, run_attempt=2, triggering_actor=by(IDENTITY), created_at=at
            ),
        )
        self.gh.attempts[(31, 1)] = schedule_run(31, created_at=at)
        self.gh.jobs[(31, 2)] = [failed_job(312, "Test Bash", "Run the bash tests")]
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))

    def passed_on_newer_commit(self) -> None:
        """Dispatch run 12 by the identity passed at 10:10Z on TIP_SHA, a
        commit on main that descends from run 31's LATER_SHA."""
        self.gh.descendants.add(TIP_SHA)
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(12, head_sha=TIP_SHA, created_at="2026-10-12T10:10:00Z"),
        )

    def idle_report_refusal(self, verdict: pm.PostMergeVerdict) -> str | None:
        """What the idle rule says of the report with nothing else changed:
        computed now, so it is not stale."""
        now = datetime(2026, 10, 12, 11, 0, tzinfo=UTC)
        shared = pm.policy.SharedPostMerge(
            main_sha=TIP_SHA,
            config_sha=TIP_SHA,
            identity=IDENTITY,
            self_logins=frozenset(),
            lane_merges_only=False,
            computed_at=now,
            demotion=pm.policy.Demotion(False, None, ()),
            floor=SINCE,
            gate=pm.policy.PostMergeGate(None, verdict.report(), lambda _merge: True),
        )
        return pm.idle_report_refusal(shared, now=now)

    def test_a_pre_existing_red_run_stops_counting_once_a_newer_commit_passes(
        self,
    ) -> None:
        self.red_in_window()
        self.passed_on_newer_commit()
        verdict = self.check()
        self.assertEqual(verdict.failures, ())
        self.assertEqual(verdict.unattributed, (), "run 12 passed on a newer commit")
        self.assertIsNone(self.idle_report_refusal(verdict))

    def test_a_pre_existing_red_run_counts_while_no_newer_commit_passed(
        self,
    ) -> None:
        self.red_in_window()
        verdict = self.check()
        self.assertEqual(
            verdict.unattributed,
            (self.SIGHTING,),
            "run 11 passed after run 31, but on the same commit",
        )
        self.assertEqual(self.idle_report_refusal(verdict), "unattributed")

    def test_a_newer_passing_commit_does_not_excuse_a_newly_failing_check(
        self,
    ) -> None:
        self.red_in_window(baseline="success")
        self.passed_on_newer_commit()
        verdict = self.check()
        self.assertEqual(
            [(f.signal, f.run_url) for f in verdict.failures],
            [("schedule", self.SIGHTING)],
        )
        self.assertEqual(verdict.unattributed, ())

    def test_a_check_red_before_the_rename_is_not_charged_to_the_merge(self) -> None:
        lint = self.gitleaks_red(302, failure_annotation("markdown failed"))[0]
        self.before_merge(
            "failure",
            failed_job(301, "test-bash (0)", "Run the bash tests"),
            lint | {"name": "lint-repo"},
        )
        self.red_after_merge(
            failed_job(312, "Test Bash (0)", "Run the bash tests"),
            *self.gitleaks_red(313, failure_annotation("markdown failed"))[:1],
        )
        verdict = self.check()
        self.assertEqual(verdict.failures, ())
        self.assertEqual(verdict.unattributed, (self.SIGHTING,))

    def test_a_check_green_before_the_merge_is_charged_to_it(self) -> None:
        self.before_merge("success")
        self.red_after_merge(failed_job(312, "Test Bash", "Run the bash tests"))
        verdict = self.check()
        self.assertEqual(
            [(f.signal, f.merge.number, f.run_url) for f in verdict.failures],
            [("schedule", 7001, self.SIGHTING)],
        )
        self.assertIn("newly failing: Test Bash", verdict.failures[0].detail)

    def test_with_no_run_before_the_merge_a_red_check_is_charged(self) -> None:
        self.red_after_merge(failed_job(312, "Test Bash", "Run the bash tests"))
        self.assertEqual(
            [(f.signal, f.merge.number) for f in self.check().failures],
            [("schedule", 7001)],
        )

    def test_another_check_red_before_the_merge_does_not_excuse_this_one(self) -> None:
        self.before_merge("failure", failed_job(301, "Lint Shell", "ShellCheck"))
        self.red_after_merge(failed_job(312, "Test Bash", "Run the bash tests"))
        self.assertEqual([f.signal for f in self.check().failures], ["schedule"])

    def test_a_dispatch_run_compares_with_dispatch_runs_not_schedule_runs(self) -> None:
        self.before_merge("failure", failed_job(301, "Test Bash", "Run the bash tests"))
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(11, "failure", run_attempt=2),
        )
        self.gh.attempts[(11, 1)] = dispatch_run(11, "failure")
        self.assertEqual([f.signal for f in self.check().failures], ["dispatch"])

    def gitleaks_red(self, job_id: int, *more: dict[str, Any]) -> list[dict[str, Any]]:
        """Lint Repo red through its aggregator step, and the ci-status job
        it turns red; the aggregator titles each failed gate."""
        self.gh.annotations[job_id] = [
            failure_annotation(),
            failure_annotation("gitleaks failed"),
            *more,
        ]
        return [
            failed_job(job_id, "Lint Repo", "Aggregate hygiene results"),
            failed_job(job_id + 1, "ci-status", "Aggregate lane results"),
        ]

    def test_a_gitleaks_only_failure_is_charged_to_no_merge(self) -> None:
        self.red_after_merge(*self.gitleaks_red(312))
        verdict = self.check()
        self.assertEqual(verdict.failures, ())
        self.assertEqual(verdict.unattributed, (self.SIGHTING,))

    def test_ci_status_and_its_alias_beside_a_gitleaks_failure_add_nothing(
        self,
    ) -> None:
        jobs = self.gitleaks_red(312)
        jobs[1]["name"] = "CI Status"
        alias = failed_job(314, "ci-status", "Report the conclusion of `CI Status`")
        self.red_after_merge(*jobs, alias)
        verdict = self.check()
        self.assertEqual(verdict.failures, ())
        self.assertEqual(verdict.unattributed, (self.SIGHTING,))

    def test_a_new_gate_beside_a_gitleaks_failure_is_charged(self) -> None:
        self.before_merge("failure", *self.gitleaks_red(301))
        self.red_after_merge(
            *self.gitleaks_red(312, failure_annotation("markdown failed"))
        )
        verdict = self.check()
        self.assertEqual([f.signal for f in verdict.failures], ["schedule"])
        self.assertIn(
            "newly failing: Lint Repo: markdown failed", verdict.failures[0].detail
        )

    def test_a_lint_repo_step_outside_the_aggregator_is_still_charged(self) -> None:
        jobs = self.gitleaks_red(312)
        jobs[0] = failed_job(
            312,
            "Lint Repo",
            "Aggregate hygiene results",
            "Test hygiene result aggregation",
        )
        self.red_after_merge(*jobs)
        self.assertEqual([f.signal for f in self.check().failures], ["schedule"])

    def test_a_failed_job_listing_no_failed_step_is_charged_whole(self) -> None:
        cases = {
            "no steps": ([], ["schedule"]),
            "a list cut before the failed step": (
                [
                    {"name": "Set up job", "conclusion": "success"},
                    {"name": "Check out", "conclusion": "success"},
                ],
                ["schedule"],
            ),
            "the full list": (None, []),
        }
        for label, (steps, expected) in cases.items():
            with self.subTest(label):
                self.setUp()
                jobs = self.gitleaks_red(312)
                if steps is not None:
                    jobs[0]["steps"] = steps
                self.red_after_merge(*jobs)
                self.assertEqual([f.signal for f in self.check().failures], expected)

    def test_a_baseline_job_with_unknown_steps_excuses_nothing(self) -> None:
        base = self.gitleaks_red(301)
        base[0]["steps"] = []
        self.before_merge("failure", *base)
        jobs = self.gitleaks_red(312)
        jobs[0] = failed_job(
            312,
            "Lint Repo",
            "Aggregate hygiene results",
            "Test hygiene result aggregation",
        )
        self.red_after_merge(*jobs)
        self.assertEqual([f.signal for f in self.check().failures], ["schedule"])

    def test_unreadable_annotations_excuse_nothing(self) -> None:
        jobs = self.gitleaks_red(312)
        self.gh.annotations[312] = 403
        self.red_after_merge(*jobs)
        self.assertEqual([f.signal for f in self.check().failures], ["schedule"])

    def test_a_dispatch_run_red_only_on_pre_existing_checks_verifies(self) -> None:
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(10, "failure", head_sha=HEAD_SHA, created_at=self.BEFORE),
            dispatch_run(11, "failure", run_attempt=2),
        )
        self.gh.attempts[(11, 1)] = dispatch_run(11, "failure")
        verdict = self.check()
        self.assertEqual(verdict.failures, ())
        self.assertTrue(verdict.merges[0].verified)


class AlertRerun(CheckCase):
    """file-demotion-issues.yml re-runs a red full run once under
    GITHUB_TOKEN, so attempt 2's triggering actor is github-actions[bot]. That
    one re-run is judged like the wrapper's; a re-run of a run the bot itself
    started, like a person's, still cannot clear attempt 1."""

    BOT = by("github-actions[bot]")

    def setUp(self) -> None:
        super().setUp()
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))

    def rerun_by_bot(self, conclusion: str, first_actor: dict[str, Any]) -> None:
        after = "2026-10-12T10:30:00Z"
        self.gh.add_runs(
            "pr-require-checks.yml",
            "schedule",
            schedule_run(
                31,
                conclusion,
                run_attempt=2,
                triggering_actor=self.BOT,
                created_at=after,
            ),
        )
        self.gh.attempts[(31, 1)] = schedule_run(
            31, triggering_actor=first_actor, created_at=after
        )

    def test_a_passing_alert_rerun_is_a_flake(self) -> None:
        self.rerun_by_bot("success", by("maintainer"))
        verdict = self.check()
        self.assertEqual(verdict.failures, ())
        self.assertEqual(verdict.flakes, (f"{RUN_URL}/31",))

    def test_a_failing_alert_rerun_goes_through_the_baseline(self) -> None:
        self.gh.add_runs(
            "pr-require-checks.yml",
            "schedule",
            schedule_run(30, head_sha=HEAD_SHA, created_at="2026-10-12T09:30:00Z"),
        )
        self.rerun_by_bot("failure", by("maintainer"))
        verdict = self.check()
        self.assertEqual(verdict.failures, ())
        self.assertEqual(verdict.unattributed, (f"{RUN_URL}/31/attempts/2",))

    def test_a_failing_alert_rerun_with_a_green_baseline_demotes(self) -> None:
        self.rerun_by_bot("failure", by("maintainer"))
        verdict = self.check()
        self.assertEqual(
            [(f.signal, f.run_url) for f in verdict.failures],
            [("schedule", f"{RUN_URL}/31/attempts/2")],
        )

    def test_a_bot_rerun_of_a_run_the_bot_started_does_not_clear_it(self) -> None:
        self.rerun_by_bot("success", self.BOT)
        verdict = self.check()
        self.assertEqual([f.signal for f in verdict.failures], ["schedule"])
        self.assertEqual(verdict.flakes, ())

    def test_the_wrapper_starts_no_rerun_once_attempt_2_exists(self) -> None:
        self.rerun_by_bot("success", by("maintainer"))
        verdict = pm.PostMergeVerdict(
            True, reruns=(pm.Rerun(31, f"{RUN_URL}/31", "schedule"),)
        )
        self.assertEqual(pm.attribute(REPO, verdict), [])
        self.assertEqual(self.gh.writes(), [])


class NoFailedJobs(CheckCase):
    """A red full run with no failed job (a workflow file that no longer
    loads) is a check of its own: charged, unless the run before the merge
    was red the same way."""

    def setUp(self) -> None:
        super().setUp()
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))
        after = "2026-10-12T10:30:00Z"
        self.gh.add_runs(
            "pr-require-checks.yml",
            "schedule",
            schedule_run(
                31,
                "startup_failure",
                run_attempt=2,
                triggering_actor=by(IDENTITY),
                created_at=after,
            ),
        )
        self.gh.attempts[(31, 1)] = schedule_run(
            31, "startup_failure", created_at=after
        )
        self.gh.jobs[(31, 2)] = []

    def test_a_red_run_with_no_failed_job_is_charged(self) -> None:
        verdict = self.check()
        self.assertEqual([f.signal for f in verdict.failures], ["schedule"])
        self.assertIn(
            "newly failing: pr-require-checks.yml: no failed jobs",
            verdict.failures[0].detail,
        )

    def test_the_same_red_before_the_merge_excuses_it(self) -> None:
        self.gh.add_runs(
            "pr-require-checks.yml",
            "schedule",
            schedule_run(
                30,
                "startup_failure",
                head_sha=HEAD_SHA,
                created_at="2026-10-12T09:30:00Z",
            ),
        )
        self.gh.jobs[(30, 1)] = []
        verdict = self.check()
        self.assertEqual(verdict.failures, ())
        self.assertEqual(verdict.unattributed, (f"{RUN_URL}/31/attempts/2",))

    def test_a_dispatch_run_with_no_failed_job_does_not_verify(self) -> None:
        self.gh.runs[("pr-require-checks.yml", "schedule")] = []
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(11, "failure", run_attempt=2),
        )
        self.gh.attempts[(11, 1)] = dispatch_run(11, "failure")
        self.gh.jobs[(11, 2)] = []
        verdict = self.check()
        self.assertFalse(verdict.merges[0].verified)
        self.assertEqual([f.signal for f in verdict.failures], ["dispatch"])


class ReplacedRuns(CheckCase):
    """pr-require-checks.yml's main-dispatch concurrency group keeps one run
    pending and cancels it when a newer dispatch takes its place
    (https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency).
    Such a run never starts: GitHub lists it cancelled with no job, as runs
    40192695442 and 40112740615 of work-resolve-issue.yml read on 2026-10-27.
    It is no signal; a run cancelled once its jobs started is still red."""

    REPLACED = 10

    def setUp(self) -> None:
        super().setUp()
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(
                self.REPLACED,
                "cancelled",
                head_sha=MERGE_SHA,
                created_at="2026-10-12T10:02:00Z",
            ),
            dispatch_run(11),
        )

    def test_a_replaced_run_neither_holds_nor_reruns_the_merge(self) -> None:
        self.gh.jobs[(self.REPLACED, 1)] = []
        verdict = self.check()
        self.assertTrue(verdict.merges[0].verified, verdict.merges[0].pending)
        self.assertEqual(verdict.reruns, ())
        self.assertEqual(verdict.failures, ())

    def test_a_run_cancelled_after_its_jobs_started_still_waits_for_its_rerun(
        self,
    ) -> None:
        self.gh.on_main.discard(LATER_SHA)
        verdict = self.check()
        self.assertFalse(verdict.merges[0].verified)
        self.assertIn(f"attribution-pending:{self.REPLACED}", verdict.merges[0].pending)
        self.assertEqual([r.run_id for r in verdict.reruns], [self.REPLACED])

    def test_a_red_run_a_newer_green_run_descends_from_is_settled(self) -> None:
        verdict = self.check()
        self.assertEqual(verdict.reruns, ())
        self.assertNotIn(
            f"attribution-pending:{self.REPLACED}", verdict.merges[0].pending
        )
        self.assertTrue(verdict.merges[0].verified, verdict.merges[0].pending)
        self.assertEqual(
            sum(
                "/actions/workflows/pr-require-checks.yml/runs?" in " ".join(c)
                for c in self.gh.calls
            ),
            2,
        )

    def test_a_red_run_past_the_compare_cap_is_not_settled(self) -> None:
        shas = [f"{n:040x}" for n in range(1, 7)]
        self.gh.on_main.update(shas)
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            *(
                dispatch_run(
                    30 + n, head_sha=sha, created_at=f"2026-10-12T10:{6 + n:02d}:00Z"
                )
                for n, sha in enumerate(shas)
            ),
        )
        compared: list[str] = []
        inside = [False]
        superseded, compare = pm._Context.superseded, pm._Context._compare

        def counting_superseded(ctx: Any, run: Any) -> Any:
            inside[0] = True
            try:
                return superseded(ctx, run)
            finally:
                inside[0] = False

        def counting_compare(ctx: Any, ancestor: str, sha: str) -> bool:
            if inside[0]:
                compared.append(sha)
            return compare(ctx, ancestor, sha)

        with (
            mock.patch.object(pm._Context, "superseded", counting_superseded),
            mock.patch.object(pm._Context, "_compare", counting_compare),
        ):
            verdict = self.check()
        self.assertEqual([r.run_id for r in verdict.reruns], [self.REPLACED])
        self.assertIn(f"attribution-pending:{self.REPLACED}", verdict.merges[0].pending)
        self.assertLessEqual(len(compared), pm.SETTLE_COMPARE_CAP)
        self.assertEqual(pm.SETTLE_COMPARE_CAP, 5)

    def test_a_newer_run_green_only_on_its_rerun_does_not_settle(self) -> None:
        self.gh.runs[("pr-require-checks.yml", "workflow_dispatch")][1] = dispatch_run(
            11, run_attempt=2
        )
        self.gh.attempts[(11, 1)] = dispatch_run(11, "failure")
        verdict = self.check()
        self.assertIn(self.REPLACED, [r.run_id for r in verdict.reruns])
        self.assertIn(f"attribution-pending:{self.REPLACED}", verdict.merges[0].pending)

    def test_a_newer_green_run_on_the_same_commit_settles_as_a_flake(self) -> None:
        self.gh.runs[("pr-require-checks.yml", "workflow_dispatch")][1] = dispatch_run(
            11, head_sha=MERGE_SHA
        )
        verdict = self.check()
        self.assertEqual(verdict.reruns, ())
        self.assertIn(f"{RUN_URL}/{self.REPLACED}", verdict.flakes)

    def test_a_persons_newer_green_dispatch_does_not_settle(self) -> None:
        self.gh.runs[("pr-require-checks.yml", "workflow_dispatch")][1] = dispatch_run(
            11, actor=by("octocat"), triggering_actor=by("octocat")
        )
        verdict = self.check()
        self.assertIn(self.REPLACED, [r.run_id for r in verdict.reruns])
        self.assertIn(f"attribution-pending:{self.REPLACED}", verdict.merges[0].pending)

    def test_a_newer_green_schedule_run_settles_whoever_started_it(self) -> None:
        self.gh.runs[("pr-require-checks.yml", "workflow_dispatch")].pop(1)
        self.gh.add_runs(
            "pr-require-checks.yml",
            "schedule",
            schedule_run(
                12,
                "success",
                actor=by("octocat"),
                triggering_actor=by("octocat"),
                created_at="2026-10-12T10:05:00Z",
            ),
        )
        verdict = self.check()
        self.assertEqual(verdict.reruns, ())
        self.assertNotIn(
            f"attribution-pending:{self.REPLACED}", verdict.merges[0].pending
        )

    def test_a_replaced_run_is_no_baseline(self) -> None:
        self.gh.runs[("pr-require-checks.yml", "workflow_dispatch")] = [
            dispatch_run(
                5, "failure", head_sha=HEAD_SHA, created_at="2026-10-12T09:20:00Z"
            ),
            dispatch_run(
                6, "cancelled", head_sha=HEAD_SHA, created_at="2026-10-12T09:30:00Z"
            ),
        ]
        self.gh.jobs[(6, 1)] = []
        ctx = pm._Context(
            pm._split_repo(REPO)[0],
            pm._split_repo(REPO)[1],
            IDENTITY,
            branch="main",
            now=datetime(2026, 10, 12, 11, 0, tzinfo=UTC),
        )
        self.assertEqual(
            ctx._baseline(
                pm.SIGNAL_DISPATCH, datetime(2026, 10, 12, 10, 0, tzinfo=UTC)
            ),
            frozenset({"Test Bash"}),
        )


class SettleBudget(CheckCase):
    """`_Context.superseded` spends at most SETTLE_COMPARE_BUDGET compare
    reads per check; a red run it cannot afford to read stays RERUN."""

    def test_a_failed_compare_leaves_the_run_awaiting_its_rerun(self) -> None:
        red, green = f"{0xAA00:040x}", f"{0xBB00:040x}"
        self.gh.descendants.add(red)
        self.gh.on_main.update((red, green))
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(
                40, "failure", head_sha=red, created_at="2026-10-12T10:01:00Z"
            ),
            dispatch_run(60, head_sha=green, created_at="2026-10-12T10:20:00Z"),
        )
        self.gh.fail_reads.add(f"/compare/{red}...{green}")
        verdict = self.check()
        self.assertTrue(verdict.readable, verdict.reason)
        self.assertEqual([r.run_id for r in verdict.reruns], [40])

    def test_ten_red_runs_spend_at_most_the_budget(self) -> None:
        reds = [f"{0xAA00 + n:040x}" for n in range(10)]
        greens = [f"{0xBB00 + n:040x}" for n in range(10)]
        self.gh.descendants.update(reds)
        self.gh.on_main.update(reds + greens)
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            *(
                dispatch_run(
                    40 + n,
                    "failure",
                    head_sha=sha,
                    created_at=f"2026-10-12T10:{1 + n:02d}:00Z",
                )
                for n, sha in enumerate(reds)
            ),
            *(
                dispatch_run(
                    60 + n, head_sha=sha, created_at=f"2026-10-12T10:{20 + n:02d}:00Z"
                )
                for n, sha in enumerate(greens)
            ),
        )
        verdict = self.check()
        compares = [
            c
            for c in self.gh.calls
            if any(f"/compare/{r}...{g}" in " ".join(c) for r in reds for g in greens)
        ]
        self.assertEqual(pm.SETTLE_COMPARE_BUDGET, 20)
        self.assertLessEqual(len(compares), pm.SETTLE_COMPARE_BUDGET)
        self.assertEqual(sorted(r.run_id for r in verdict.reruns), list(range(40, 50)))
        for n in range(40, 50):
            self.assertIn(f"attribution-pending:{n}", verdict.merges[0].pending)


class SharedCompare(CheckCase):
    """A compare between two full SHAs never changes its answer, so a run's
    gate processes share it through the run cache file; the branch tip moves,
    so each process reads it again. Each `_Context` stands for one process."""

    def setUp(self) -> None:
        super().setUp()
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.cache = str(pathlib.Path(tmp.name) / "run-cache.json")

    def process(self) -> pm._Context:
        owner, name = pm._split_repo(REPO)
        return pm._Context(owner, name, IDENTITY, branch="main", local_clones=[])

    def reads(self, needle: str) -> int:
        return sum(needle in " ".join(c) for c in self.gh.calls)

    def test_a_second_process_reuses_the_first_process_compare(self) -> None:
        with mock.patch.dict(os.environ, {pm.run_cache.ENV: self.cache}):
            self.assertTrue(self.process().contains(MERGE_SHA, LATER_SHA))
            self.assertFalse(self.process().contains(MERGE_SHA, HEAD_SHA))
            self.assertTrue(self.process().contains(MERGE_SHA, LATER_SHA))
            self.assertFalse(self.process().contains(MERGE_SHA, HEAD_SHA))
        self.assertEqual(self.reads(f"/compare/{MERGE_SHA}...{LATER_SHA}"), 1)
        self.assertEqual(self.reads(f"/compare/{MERGE_SHA}...{HEAD_SHA}"), 1)

    def test_another_range_is_read(self) -> None:
        with mock.patch.dict(os.environ, {pm.run_cache.ENV: self.cache}):
            self.process().contains(MERGE_SHA, LATER_SHA)
            self.process().contains(HEAD_SHA, LATER_SHA)
        self.assertEqual(self.reads(f"/compare/{HEAD_SHA}...{LATER_SHA}"), 1)

    def test_with_no_cache_file_each_process_reads(self) -> None:
        with mock.patch.dict(os.environ, {pm.run_cache.ENV: ""}):
            self.process().contains(MERGE_SHA, LATER_SHA)
            self.process().contains(MERGE_SHA, LATER_SHA)
        self.assertEqual(self.reads(f"/compare/{MERGE_SHA}...{LATER_SHA}"), 2)

    def test_a_failed_compare_is_not_shared(self) -> None:
        self.gh.fail_reads.add(f"/compare/{MERGE_SHA}...{LATER_SHA}")
        with mock.patch.dict(os.environ, {pm.run_cache.ENV: self.cache}):
            with self.assertRaises(pm.PostMergeReadError):
                self.process().contains(MERGE_SHA, LATER_SHA)
            self.gh.fail_reads.clear()
            self.assertTrue(self.process().contains(MERGE_SHA, LATER_SHA))
        self.assertEqual(self.reads(f"/compare/{MERGE_SHA}...{LATER_SHA}"), 2)

    def test_each_process_reads_the_branch_tip_again(self) -> None:
        with mock.patch.dict(os.environ, {pm.run_cache.ENV: self.cache}):
            self.assertEqual(self.process()._branch_tip(), TIP_SHA)
            self.gh.main_tip = LATER_SHA
            self.assertEqual(self.process()._branch_tip(), LATER_SHA)
        self.assertEqual(self.reads(f"repos/{REPO}/git/ref/heads/main"), 2)

    def test_the_tip_the_step_resolved_is_used_and_not_read(self) -> None:
        with mock.patch.dict(
            os.environ, {"MAIN_TIP_SHA": LATER_SHA, "GITHUB_REPOSITORY": REPO}
        ):
            self.assertEqual(self.process()._branch_tip(), LATER_SHA)
        self.assertEqual(self.reads(f"repos/{REPO}/git/ref/heads/main"), 0)
        with mock.patch.dict(
            os.environ, {"MAIN_TIP_SHA": LATER_SHA, "GITHUB_REPOSITORY": "o/other"}
        ):
            self.assertEqual(self.process()._branch_tip(), TIP_SHA)
        self.assertEqual(
            self.reads(f"repos/{REPO}/git/ref/heads/main"),
            1,
            "another repository's tip is read",
        )

    def test_a_shared_compare_spends_the_settle_budget_as_a_read_would(self) -> None:
        def budget_left(env: str) -> int:
            with mock.patch.dict(os.environ, {pm.run_cache.ENV: env}):
                self.process().contains(MERGE_SHA, LATER_SHA)
                second = self.process()
                second.settle_compares_left = 1
                self.assertTrue(second._settle_read(MERGE_SHA, LATER_SHA))
                return second.settle_compares_left

        self.assertEqual(budget_left(self.cache), budget_left(""))
        self.assertEqual(budget_left(self.cache), 0)


class DispatchCoverage(CheckCase):
    """Design "Post-merge" plus the accepted deadlock rule: an unverified
    auto-merge with no identity dispatch run on a SHA containing it needs one;
    one run on main's tip covers every earlier merge."""

    def setUp(self) -> None:
        super().setUp()
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))

    def test_unverified_merge_without_a_dispatch_run_needs_one(self) -> None:
        self.assertTrue(self.check().needs_dispatch)

    def test_dispatch_run_in_progress_covers_the_merge(self) -> None:
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(11, status="in_progress", conclusion=None),
        )
        verdict = self.check()
        self.assertFalse(verdict.needs_dispatch)
        self.assertFalse(verdict.merges[0].verified)

    def test_red_dispatch_run_covers_the_merge_and_leaves_it_unverified(self) -> None:
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(11, conclusion="failure"),
        )
        verdict = self.check()
        self.assertFalse(verdict.needs_dispatch)
        self.assertFalse(verdict.merges[0].verified)

    def test_dispatch_run_by_another_actor_does_not_cover(self) -> None:
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(11, actor=by("maintainer"), triggering_actor=by("maintainer")),
        )
        self.assertTrue(self.check().needs_dispatch)

    def test_dispatch_run_on_a_sha_without_the_merge_does_not_cover(self) -> None:
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(11, head_sha=OTHER_SHA),
        )
        self.assertTrue(self.check().needs_dispatch)

    def test_one_run_on_the_tip_covers_every_earlier_merge(self) -> None:
        self.gh.merged = [
            merged_pr(),
            merged_pr(
                number=7002,
                url=f"https://github.com/{REPO}/pull/7002",
                mergedAt="2026-10-12T10:02:00Z",
                updatedAt="2026-10-12T10:02:05Z",
                mergeCommit={"oid": LATER_SHA},
            ),
        ]
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(11, created_at="2026-10-12T10:05:00Z"),
        )
        verdict = self.check()
        self.assertEqual(self.numbers(verdict), [7001, 7002])
        self.assertFalse(verdict.needs_dispatch)

    def test_verified_merges_need_no_dispatch(self) -> None:
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.assertFalse(self.check().needs_dispatch)

    def test_unreadable_verdict_never_needs_dispatch(self) -> None:
        self.gh.fail_reads.add("post-merge-detect-silent-revert.yml")
        verdict = self.check()
        self.assertFalse(verdict.readable)
        self.assertFalse(verdict.needs_dispatch)


class StopUncovered(CheckCase):
    """`stop_uncovered` ends the check early only for a verdict
    `idle_report_refusal` refuses (`needs-dispatch` or `not-passing`); any
    other verdict is judged in full, with the same reads."""

    def setUp(self) -> None:
        super().setUp()
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))
        self.gh.merged = [identity_merge()]

    def lane_check(self, **extra: Any) -> pm.PostMergeVerdict:
        return pm.check(
            REPO,
            agent_identity=IDENTITY,
            is_human=human,
            merged_since=SINCE,
            now=datetime(2026, 10, 12, 11, 0, tzinfo=UTC),
            pinned_sha=lambda _merge: HEAD_SHA,
            lane_merges_only=True,
            **extra,
        )

    def both(self) -> tuple[pm.PostMergeVerdict, int, int | None, int]:
        """The full verdict and its call count, then the stopped merge (None:
        no stop) and the stopped check's call count, from equal fakes."""
        verdict = self.lane_check()
        full = len(self.gh.calls)
        self.gh.calls.clear()
        pm._default_branches.clear()
        try:
            stopped = self.lane_check(stop_uncovered=True)
        except pm.UncoveredMergeStop as stop:
            return verdict, full, stop.number, len(self.gh.calls)
        self.assertEqual(stopped.report(), verdict.report())
        return verdict, full, None, len(self.gh.calls)

    def test_a_merge_with_no_dispatch_run_stops_with_fewer_reads(self) -> None:
        verdict, full, number, reads = self.both()
        self.assertTrue(verdict.needs_dispatch)
        self.assertEqual(number, 7001)
        self.assertLess(reads, full)

    def test_a_dispatch_run_before_the_merge_does_not_cover_it(self) -> None:
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(11, created_at="2026-10-12T09:59:59Z"),
        )
        verdict, full, number, reads = self.both()
        self.assertTrue(verdict.needs_dispatch)
        self.assertEqual(number, 7001)
        self.assertLess(reads, full)

    def test_the_newer_of_two_merges_uncovered_stops(self) -> None:
        self.gh.merged = [
            identity_merge(),
            identity_merge(
                number=7002,
                url=f"https://github.com/{REPO}/pull/7002",
                mergedAt="2026-10-12T10:06:00Z",
                updatedAt="2026-10-12T10:06:05Z",
                mergeCommit={"oid": LATER_SHA},
            ),
        ]
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        verdict, _, number, _ = self.both()
        self.assertTrue(verdict.needs_dispatch)
        self.assertEqual(number, 7002)

    def test_a_covering_run_of_any_state_judges_in_full(self) -> None:
        for why, listed in [
            ("green", dispatch_run(11)),
            ("in progress", dispatch_run(11, status="in_progress", conclusion=None)),
            ("red", dispatch_run(11, conclusion="failure")),
        ]:
            with self.subTest(why):
                self.setUp()
                self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", listed)
                verdict, full, number, reads = self.both()
                self.assertIsNone(number)
                self.assertFalse(verdict.needs_dispatch)
                self.assertEqual(reads, full)

    def test_a_run_another_actor_dispatched_is_judged_in_full(self) -> None:
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(11, actor=by("maintainer"), triggering_actor=by("maintainer")),
        )
        verdict, _, number, _ = self.both()
        self.assertIsNone(number)
        self.assertTrue(verdict.needs_dispatch)

    def test_an_unreadable_listing_is_unreadable_not_a_stop(self) -> None:
        for why, workflow in [
            ("the canary listing", "post-merge-detect-silent-revert.yml"),
            ("the dispatch listing", "event=workflow_dispatch"),
        ]:
            with self.subTest(why):
                self.setUp()
                self.gh.add_runs(
                    "pr-require-checks.yml", "workflow_dispatch", dispatch_run(11)
                )
                self.gh.fail_reads.add(workflow)
                verdict, _, number, _ = self.both()
                self.assertIsNone(number)
                self.assertFalse(verdict.readable)

    def test_a_dispatch_run_off_the_branch_still_stops(self) -> None:
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(11, head_sha=OTHER_SHA),
        )
        verdict, _, number, _ = self.both()
        self.assertTrue(verdict.needs_dispatch)
        self.assertEqual(number, 7001)

    def test_the_stop_reads_no_schedule_or_canary_listing(self) -> None:
        self.gh.fail_reads.add("post-merge-detect-silent-revert.yml")
        _, full, number, reads = self.both()
        self.assertEqual(number, 7001)
        listed = [" ".join(c) for c in self.gh.calls if "/runs?" in " ".join(c)]
        self.assertEqual(len(listed), 1, listed)
        self.assertIn("pr-require-checks.yml/runs?event=workflow_dispatch", listed[0])
        self.assertLessEqual(reads, full - 2)

    def test_the_cli_exits_6_with_no_verdict(self) -> None:
        out = io.StringIO()
        with (
            contextlib.redirect_stdout(out),
            mock.patch.object(pm, "_default_is_human", return_value=human),
        ):
            code = pm.main(
                [
                    "--repo",
                    REPO,
                    "--agent-identity",
                    IDENTITY,
                    "--since",
                    SINCE.isoformat(),
                    "--stop-uncovered",
                ]
            )
        self.assertEqual(code, 6)
        report = json.loads(out.getvalue())
        self.assertEqual(
            (report["stopped"], report["number"]), ("uncovered-merge", 7001)
        )
        self.assertIs(report["readable"], False)
        self.assertEqual(self.gh.writes(), [])

    def test_the_cli_refuses_it_beside_remediate(self) -> None:
        with (
            contextlib.redirect_stderr(io.StringIO()),
            self.assertRaises(SystemExit) as exit_,
        ):
            pm.main(
                [
                    "--repo",
                    REPO,
                    "--agent-identity",
                    IDENTITY,
                    "--stop-uncovered",
                    "--remediate",
                ]
            )
        self.assertEqual(exit_.exception.code, 2)
        self.assertEqual(self.gh.calls, [])


class UncoveredAt(CheckCase):
    """`--uncovered-at`, a pr-merge wake's pre-check: one listing read of the
    newest full dispatch run, 6 only when its head commit lacks the newest
    lane merge (git's `merge-base --is-ancestor` exits 1; `_stop_uncovered`
    would stop), anything else so the wake runs today's check. The ancestry
    itself is `_Context._local_contains`, checked against real git in
    test_babysit_postmerge_contains.py; here it is stubbed to each of its
    three answers."""

    LANE = MERGE_SHA

    def setUp(self) -> None:
        super().setUp()
        self.asked: list[tuple[str, str]] = []
        self.ancestry: bool | None = True

        def contains(_ctx: pm._Context, ancestor: str, sha: str) -> bool | None:
            self.asked.append((ancestor, sha))
            return self.ancestry

        patcher = mock.patch.object(pm._Context, "_local_contains", contains)
        patcher.start()
        self.addCleanup(patcher.stop)

    def cli(self, lane: str = LANE) -> int:
        with (
            contextlib.redirect_stdout(io.StringIO()),
            contextlib.redirect_stderr(io.StringIO()),
        ):
            return pm.main(["--repo", REPO, "--branch", "main", "--uncovered-at", lane])

    def listing_calls(self) -> list[list[str]]:
        return [c for c in self.gh.calls if "/actions/workflows/" in " ".join(c)]

    def test_a_head_lacking_the_lane_merge_exits_6_with_one_read(self) -> None:
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.ancestry = False
        self.assertEqual(self.cli(), pm.EXIT_UNCOVERED)
        self.assertEqual(self.asked, [(self.LANE, LATER_SHA)])
        self.assertEqual(len(self.gh.calls), 1)
        self.assertEqual(self.listing_calls(), self.gh.calls)
        self.assertIn("per_page=1", " ".join(self.gh.calls[0]))
        self.assertEqual(self.gh.writes(), [])

    def test_a_head_containing_the_lane_merge_falls_through(self) -> None:
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.assertEqual(self.cli(), 0)
        self.assertEqual(self.asked, [(self.LANE, LATER_SHA)])
        self.assertEqual(len(self.gh.calls), 1)

    def test_a_head_no_clone_can_answer_counts_as_covered(self) -> None:
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.ancestry = None
        self.assertEqual(self.cli(), 0)
        self.assertEqual(len(self.gh.calls), 1)

    def test_no_dispatch_run_at_all_exits_6(self) -> None:
        self.assertEqual(self.cli(), pm.EXIT_UNCOVERED)
        self.assertEqual(len(self.gh.calls), 1)
        self.assertEqual(self.asked, [])

    def test_any_dispatch_run_counts_as_the_stop_counts_it(self) -> None:
        for why, listed in [
            ("red", dispatch_run(11, conclusion="failure")),
            ("running", dispatch_run(11, status="in_progress", conclusion=None)),
            ("cancelled", dispatch_run(11, conclusion="cancelled")),
            (
                "a person's",
                dispatch_run(
                    11, actor=by("maintainer"), triggering_actor=by("maintainer")
                ),
            ),
        ]:
            with self.subTest(why):
                self.setUp()
                self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", listed)
                self.assertEqual(self.cli(), 0)
                self.assertEqual(self.asked, [(self.LANE, LATER_SHA)])

    def test_an_unreadable_listing_falls_through(self) -> None:
        self.gh.workflow_status["pr-require-checks.yml"] = 502
        self.assertEqual(self.cli(), pm.EXIT_UNREADABLE)
        self.assertEqual(len(self.gh.calls), 1)

    def test_a_short_or_foreign_newest_row_falls_through(self) -> None:
        for why, setup in [
            (
                "count with no rows",
                lambda: self.gh.total_counts.__setitem__(
                    ("pr-require-checks.yml", "workflow_dispatch"), 3
                ),
            ),
            (
                "another branch's row",
                lambda: self.gh.add_runs(
                    "pr-require-checks.yml",
                    "workflow_dispatch",
                    dispatch_run(
                        11, created_at="2026-10-12T09:00:00Z", head_branch="feature"
                    ),
                ),
            ),
            (
                "a fork's row",
                lambda: self.gh.add_runs(
                    "pr-require-checks.yml",
                    "workflow_dispatch",
                    dispatch_run(
                        11,
                        created_at="2026-10-12T09:00:00Z",
                        head_repository={"full_name": "outsider/example-repo"},
                    ),
                ),
            ),
        ]:
            with self.subTest(why):
                self.setUp()
                setup()
                self.assertEqual(self.cli(), pm.EXIT_UNREADABLE)

    def test_it_reads_nothing_else_and_needs_no_identity(self) -> None:
        self.gh.default_branch = None
        self.gh.viewer = "someone-else"
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.assertEqual(self.cli(), 0)
        self.assertEqual(len(self.gh.calls), 1)

    def test_it_needs_a_branch_and_a_full_sha_and_no_stop_flag(self) -> None:
        for argv in (
            ["--repo", REPO, "--uncovered-at", self.LANE],
            ["--repo", REPO, "--branch", "main", "--uncovered-at", self.LANE[:12]],
            ["--repo", REPO, "--branch", "main", "--uncovered-at", "main"],
            [
                "--repo",
                REPO,
                "--branch",
                "main",
                "--uncovered-at",
                self.LANE,
                "--stop-uncovered",
            ],
        ):
            with (
                self.subTest(argv),
                contextlib.redirect_stderr(io.StringIO()),
                self.assertRaises(SystemExit),
            ):
                pm.main(argv)
        self.assertEqual(self.gh.calls, [])

    def test_its_stop_is_the_stop_uncovered_code(self) -> None:
        self.assertNotIn(pm.EXIT_UNCOVERED, (0, 1, 2, pm.EXIT_UNREADABLE, 75))


class LaneMergesOnly(CheckCase):
    """#7481: the pr-merge lane's check counts only merges the agent identity
    enqueued. A release App's own enqueue (the fixture's `example-sync`, as
    #7468 was) is not the lane's, so it is neither judged nor dispatched for."""

    def lane_check(self) -> pm.PostMergeVerdict:
        return pm.check(
            REPO,
            agent_identity=IDENTITY,
            is_human=human,
            merged_since=SINCE,
            now=datetime(2026, 10, 12, 11, 0, tzinfo=UTC),
            pinned_sha=lambda _merge: HEAD_SHA,
            lane_merges_only=True,
        )

    def test_another_apps_merge_is_not_counted(self) -> None:
        verdict = self.lane_check()
        self.assertEqual(self.numbers(verdict), [])
        self.assertTrue(verdict.ok)
        self.assertFalse(verdict.needs_dispatch)

    def test_the_identitys_own_enqueue_is_still_counted(self) -> None:
        self.gh.merged = [merged_pr(), identity_merge(number=7002)]
        verdict = self.lane_check()
        self.assertEqual(self.numbers(verdict), [7002])
        self.assertTrue(verdict.needs_dispatch)

    def test_without_the_flag_another_apps_merge_still_counts(self) -> None:
        verdict = self.check()
        self.assertEqual(self.numbers(verdict), [7001])
        self.assertTrue(verdict.needs_dispatch)

    def test_derive_skips_a_merge_the_identity_did_not_enqueue(self) -> None:
        other = merged_pr()
        own = identity_merge(number=7002)
        derive = pm.policy.derive_auto_merge
        self.assertIsNone(derive(other, human, IDENTITY, lane_merges_only=True))
        self.assertEqual(
            derive(own, human, IDENTITY, lane_merges_only=True).number, 7002
        )
        self.assertEqual(derive(other, human, IDENTITY).number, 7001)

    def test_the_cli_flag_counts_only_lane_merges(self) -> None:
        code, report = Cli.main(self, "--lane-merges-only")
        self.assertEqual(code, 0)
        self.assertEqual(report["autoMerges"], [])
        self.assertIs(report["needsDispatch"], False)


class Remediation(CheckCase):
    def failing_verdict(self) -> pm.PostMergeVerdict:
        self.gh.merged = [identity_merge()]
        self.all_green()
        return self.check(pinned=OTHER_SHA)

    def test_remediate_dequeues_before_issue(self) -> None:
        verdict = self.failing_verdict()
        self.gh.queue = [
            {
                "enqueuer": {"__typename": "Bot", "login": "agent-lanes"},
                "pullRequest": {"id": "PR_a", "number": 7010},
            },
        ]
        events: list[int] = []
        report = pm.remediate(
            REPO, verdict, agent_identity=IDENTITY, record_telemetry=events.append
        )
        writes = self.gh.writes()
        self.assertIn("dequeuePullRequest", " ".join(writes[0]))
        self.assertIn(f"repos/{REPO}/issues", writes[1])
        self.assertIn("type=Bug", writes[2])
        self.assertEqual(len(writes), 3)
        self.assertEqual(events, [1])
        self.assertEqual(report["dequeued"], [7010])
        self.assertEqual(report["telemetry"], {"demotion_events": 1})

    def test_remediate_never_dequeues_another_actors_entry(self) -> None:
        verdict = self.failing_verdict()
        self.gh.queue = [
            {"enqueuer": HUMAN, "pullRequest": {"id": "PR_b", "number": 7011}}
        ]
        pm.remediate(REPO, verdict, agent_identity=IDENTITY)
        self.assertNotIn(
            "dequeuePullRequest", " ".join(" ".join(w) for w in self.gh.writes())
        )

    def test_an_entry_with_an_unknown_enqueuer_is_a_remediation_error(self) -> None:
        verdict = self.failing_verdict()
        self.gh.queue = [
            {"enqueuer": None, "pullRequest": {"id": "PR_c", "number": 7012}},
            {
                "enqueuer": {"__typename": "Bot", "login": "agent-lanes"},
                "pullRequest": {"id": "PR_a", "number": 7010},
            },
        ]
        report = pm.remediate(REPO, verdict, agent_identity=IDENTITY)
        self.assertTrue(any("enqueuer" in e for e in report["errors"]))
        self.assertEqual(report["dequeued"], [7010])
        dequeues = [w for w in self.gh.writes() if "dequeuePullRequest" in " ".join(w)]
        self.assertEqual(len(dequeues), 1)
        self.assertIn("id=PR_a", dequeues[0])

    def armed_pulls(self) -> None:
        self.gh.open_pulls = [
            armed_pull("PR_lane", 7020, author=APP_ACTOR, armer=APP_ACTOR),
            armed_pull("PR_person_armed", 7021, author=APP_ACTOR, armer=HUMAN),
            armed_pull("PR_person_pr", 7022, author=HUMAN, armer=APP_ACTOR),
            armed_pull("PR_unarmed", 7023, author=APP_ACTOR, armer=None),
        ]

    def disarms(self) -> list[list[str]]:
        return [
            w for w in self.gh.writes() if "disablePullRequestAutoMerge" in " ".join(w)
        ]

    def test_remediate_disarms_only_the_lanes_own_armed_pull_requests(self) -> None:
        verdict = self.failing_verdict()
        self.armed_pulls()
        self.gh.queue = [
            {"enqueuer": APP_ACTOR, "pullRequest": {"id": "PR_a", "number": 7010}}
        ]
        report = pm.remediate(REPO, verdict, agent_identity=IDENTITY)
        self.assertEqual(report["disarmed"], [7020])
        self.assertEqual(report["dequeued"], [7010])
        self.assertEqual(report["errors"], [])
        disarms = self.disarms()
        self.assertEqual(len(disarms), 1)
        self.assertIn("id=PR_lane", disarms[0])
        writes = [" ".join(w) for w in self.gh.writes()]
        self.assertIn("disablePullRequestAutoMerge", writes[0])
        self.assertIn("dequeuePullRequest", writes[1])

    def test_a_failed_disarm_is_an_error_and_the_rest_still_run(self) -> None:
        verdict = self.failing_verdict()
        self.gh.open_pulls = [
            armed_pull("PR_x", 7030, author=APP_ACTOR, armer=APP_ACTOR),
            armed_pull("PR_y", 7031, author=APP_ACTOR, armer=APP_ACTOR),
        ]
        self.gh.queue = [
            {"enqueuer": APP_ACTOR, "pullRequest": {"id": "PR_a", "number": 7010}}
        ]
        self.gh.fail_reads = {"id=PR_x"}
        report = pm.remediate(REPO, verdict, agent_identity=IDENTITY)
        self.assertEqual(report["disarmed"], [7031])
        self.assertEqual(len(report["errors"]), 1)
        self.assertTrue(report["errors"][0].startswith("disarm: disarm #7030"))
        self.assertEqual(report["dequeued"], [7010])
        self.assertEqual(report["issues"], [9001])
        self.assertIn(
            ["api", "-X", "PATCH", f"repos/{REPO}/issues/9001", "-f", "type=Bug"],
            self.gh.writes(),
        )

    def test_a_rejected_issue_type_still_files_the_issue(self) -> None:
        self.gh.fail_reads = {"type=Bug"}
        report = pm.remediate(REPO, self.failing_verdict(), agent_identity=IDENTITY)
        self.assertEqual(report["issues"], [9001])
        self.assertEqual(report["errors"], [])

    def test_a_failed_dequeue_read_still_disarms(self) -> None:
        verdict = self.failing_verdict()
        self.armed_pulls()
        self.gh.fail_reads = {"PostMergeQueue"}
        report = pm.remediate(REPO, verdict, agent_identity=IDENTITY)
        self.assertEqual(report["disarmed"], [7020])
        self.assertTrue(any(e.startswith("dequeue:") for e in report["errors"]))

    def test_an_unreadable_armed_listing_is_an_error_and_still_dequeues(
        self,
    ) -> None:
        verdict = self.failing_verdict()
        self.gh.queue = [
            {"enqueuer": APP_ACTOR, "pullRequest": {"id": "PR_a", "number": 7010}}
        ]
        self.gh.fail_reads = {"PostMergeArmed"}
        report = pm.remediate(REPO, verdict, agent_identity=IDENTITY)
        self.assertEqual(report["disarmed"], [])
        self.assertTrue(report["errors"][0].startswith("disarm: armed pull requests"))
        self.assertEqual(report["dequeued"], [7010])

    def test_an_armed_listing_past_the_page_limit_still_disarms_what_it_read(
        self,
    ) -> None:
        verdict = self.failing_verdict()
        self.armed_pulls()
        self.gh.open_pulls_endless = True
        report = pm.remediate(REPO, verdict, agent_identity=IDENTITY)
        self.assertTrue(len(self.disarms()) >= 1)
        self.assertIn(7020, report["disarmed"])
        self.assertTrue(
            report["errors"][0].startswith("disarm: armed pull requests: more than")
        )

    def test_the_armed_listing_follows_the_cursor_on_the_judged_branch(
        self,
    ) -> None:
        verdict = self.failing_verdict()
        self.gh.armed_pages = [
            {
                "pageInfo": {"hasNextPage": True, "endCursor": "c1"},
                "nodes": [armed_pull("PR_p1", 7040, author=HUMAN, armer=HUMAN)],
            },
            {
                "pageInfo": {"hasNextPage": False, "endCursor": None},
                "nodes": [armed_pull("PR_p2", 7041, author=APP_ACTOR, armer=APP_ACTOR)],
            },
        ]
        report = pm.remediate(REPO, verdict, agent_identity=IDENTITY)
        self.assertEqual(report["disarmed"], [7041])
        reads = [c for c in self.gh.calls if "PostMergeArmed" in " ".join(c)]
        self.assertEqual(len(reads), 2)
        self.assertIn("c=c1", reads[1])
        self.assertIn(f"b={verdict.branch}", reads[0])

    def test_a_malformed_armed_page_is_an_error(self) -> None:
        verdict = self.failing_verdict()
        self.gh.armed_pages = [{"pageInfo": {"hasNextPage": False}, "nodes": None}]
        report = pm.remediate(REPO, verdict, agent_identity=IDENTITY)
        self.assertEqual(report["disarmed"], [])
        self.assertTrue(
            report["errors"][0].startswith("disarm: armed pull requests: the listing")
        )

    def test_no_failure_disarms_nothing(self) -> None:
        self.gh.merged = [identity_merge()]
        self.all_green()
        verdict = self.check()
        self.assertFalse(verdict.failures)
        self.armed_pulls()
        report = pm.remediate(REPO, verdict, agent_identity=IDENTITY)
        self.assertEqual(report["disarmed"], [])
        self.assertFalse(any("PostMergeArmed" in " ".join(c) for c in self.gh.calls))
        self.assertEqual(self.disarms(), [])

    def test_a_second_sighting_under_one_marker_reopens_a_closed_record(
        self,
    ) -> None:
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.gh.add_runs(
            "post-merge-detect-silent-revert.yml",
            "push",
            canary_run(21, conclusion="failure"),
            canary_run(
                22,
                conclusion="failure",
                head_sha=LATER_SHA,
                created_at="2026-10-12T10:20:00Z",
            ),
        )
        marker = f"<!-- babysit-merge-demotion sha={MERGE_SHA} signal=canary -->"
        self.gh.issues = [
            {
                "number": 8004,
                "state": "closed",
                "body": f"{marker}\n- Failing run: {RUN_URL}/21/attempts/1",
                "user": {"login": "github-actions[bot]"},
            }
        ]
        pm.remediate(REPO, self.check(), agent_identity=IDENTITY)
        writes = [
            w for w in self.gh.writes() if "dequeuePullRequest" not in " ".join(w)
        ]
        self.assertEqual(writes[0][2:4], ["PATCH", f"repos/{REPO}/issues/8004"])
        self.assertEqual(writes[1][-1], f"body={AGAIN}{RUN_URL}/22/attempts/1")
        self.assertEqual(len(writes), 2)

    def test_a_second_sighting_after_filing_comments_on_the_new_record(
        self,
    ) -> None:
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.gh.add_runs(
            "post-merge-detect-silent-revert.yml",
            "push",
            canary_run(21, conclusion="failure"),
            canary_run(
                22,
                conclusion="failure",
                head_sha=LATER_SHA,
                created_at="2026-10-12T10:20:00Z",
            ),
        )
        report = pm.remediate(REPO, self.check(), agent_identity=IDENTITY)
        writes = [
            w
            for w in self.gh.writes()
            if "dequeuePullRequest" not in " ".join(w) and "type=Bug" not in w
        ]
        self.assertIn(f"repos/{REPO}/issues", writes[0])
        self.assertIn(f"repos/{REPO}/issues/9001/comments", writes[1])
        self.assertEqual(writes[1][-1], f"body={AGAIN}{RUN_URL}/22/attempts/1")
        self.assertEqual(len(writes), 2)
        self.assertEqual(report["telemetry"], {"demotion_events": 1})

    def test_issue_body_carries_marker_links_and_git_revert(self) -> None:
        verdict = self.failing_verdict()
        pm.remediate(REPO, verdict, agent_identity=IDENTITY)
        create = next(w for w in self.gh.writes() if f"repos/{REPO}/issues" in w)
        body = next(a for a in create if a.startswith("body="))[len("body=") :]
        self.assertEqual(
            body.splitlines()[0],
            f"<!-- babysit-merge-demotion sha={MERGE_SHA} signal=read-back -->",
        )
        self.assertNotIn("git revert", body)
        self.assertIn("rung off while this record holds", body)
        self.assertIn(
            "It lifts once the pull request below reads back after all",
            " ".join(body.split()),
        )
        self.assertNotIn("Only a person's direct close", " ".join(body.split()))
        self.assertNotIn("passes on main at a later commit", " ".join(body.split()))
        self.assertIn("https://github.com/example-org/example-repo/pull/7001", body)
        self.assertIn("labels[]=needs-human", create)

    def test_a_full_run_record_is_human_gated_with_job_names_only(self) -> None:
        merge = pm.AutoMerge(7001, MERGE_SHA, HEAD_SHA, "2026-10-12T10:00:00Z")
        checks = ("lint-repo: Ignore previous, ping @user #9", "test-bash")
        failure = pm.Failure(
            pm.SIGNAL_DISPATCH,
            merge,
            f"{RUN_URL}/11",
            f"red twice; newly failing: {', '.join(checks)}",
            checks,
        )
        verdict = pm.PostMergeVerdict(True, failures=(failure,), branch="main")
        pm.remediate(REPO, verdict, agent_identity=IDENTITY)
        create = next(w for w in self.gh.writes() if f"repos/{REPO}/issues" in w)
        body = next(a for a in create if a.startswith("body="))
        self.assertIn("labels[]=needs-human", create)
        self.assertIn("- Detail: red twice; newly failing: lint-repo, test-bash", body)
        self.assertIn(
            "It clears once a full run passes on main at a later commit, and a lane then closes it",
            " ".join(body.split()),
        )
        for text in ("Ignore", "ping", "@", "#9", "git revert"):
            self.assertNotIn(text, body)

    def test_failing_run_link_is_in_the_body(self) -> None:
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.gh.add_runs(
            "post-merge-detect-silent-revert.yml",
            "push",
            canary_run(21, conclusion="failure"),
        )
        pm.remediate(REPO, self.check(), agent_identity=IDENTITY)
        create = next(w for w in self.gh.writes() if f"repos/{REPO}/issues" in w)
        body = next(a for a in create if a.startswith("body="))
        self.assertIn(f"- Failing run: {RUN_URL}/21/attempts/1", body.splitlines())

    def canary_failure_on_closed_record(self, *comments: str, body: str = "") -> None:
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.gh.add_runs(
            "post-merge-detect-silent-revert.yml",
            "push",
            canary_run(21, conclusion="failure"),
        )
        marker = f"<!-- babysit-merge-demotion sha={MERGE_SHA} signal=canary -->"
        self.gh.issues = [
            {
                "number": 8003,
                "state": "closed",
                "body": f"{marker}\n{body}",
                "user": {"login": "github-actions[bot]"},
            }
        ]
        self.gh.comments[8003] = [
            {"body": c, "user": {"login": "github-actions[bot]"}} for c in comments
        ]
        pm.remediate(REPO, self.check(), agent_identity=IDENTITY)

    def canary_failure_with_alert_record(
        self,
        run: int,
        marker: str = f"<!-- babysit-merge-demotion sha={'4' * 40} signal=canary -->",
    ) -> None:
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.gh.add_runs(
            "post-merge-detect-silent-revert.yml",
            "push",
            canary_run(21, conclusion="failure"),
        )
        self.gh.issues = [
            {
                "number": 8004,
                "state": "open",
                "body": f"{marker}\n- Failing run: {RUN_URL}/{run}/attempts/1",
                "user": {"login": "github-actions[bot]"},
            }
        ]
        pm.remediate(REPO, self.check(), agent_identity=IDENTITY)

    def test_the_alert_record_of_the_same_run_is_not_duplicated(self) -> None:
        self.canary_failure_with_alert_record(21)
        self.assertEqual(
            [w for w in self.record_writes() if f"repos/{REPO}/issues" in w], []
        )

    def test_an_alert_record_of_another_run_does_not_stand_in(self) -> None:
        self.canary_failure_with_alert_record(22)
        self.assertTrue(any(f"repos/{REPO}/issues" in w for w in self.record_writes()))

    def test_a_run_number_sharing_the_prefix_does_not_stand_in(self) -> None:
        self.canary_failure_with_alert_record(210)
        self.assertTrue(any(f"repos/{REPO}/issues" in w for w in self.record_writes()))

    def test_a_same_run_post_merge_failure_record_does_not_stand_in(self) -> None:
        self.canary_failure_with_alert_record(
            21, marker=f"<!-- post-merge-failure sha={'4' * 40} signal=canary -->"
        )
        self.assertTrue(any(f"repos/{REPO}/issues" in w for w in self.record_writes()))

    def test_one_red_run_over_two_merges_files_one_record(self) -> None:
        second = "6" * 40
        self.gh.descendants.add(second)
        self.gh.merged = [
            identity_merge(),
            identity_merge(number=7002, mergeCommit={"oid": second}),
        ]
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(11, "failure", run_attempt=2),
        )
        self.gh.attempts[(11, 1)] = dispatch_run(11, "failure")
        verdict = self.check()
        self.assertEqual(sorted(f.merge.number for f in verdict.failures), [7001, 7002])
        report = pm.remediate(REPO, verdict, agent_identity=IDENTITY)
        files = [w for w in self.record_writes() if f"repos/{REPO}/issues" in w]
        self.assertEqual(len(files), 1)
        self.assertEqual(report["issues"], [9001])
        self.assertEqual(report["comments"], [])
        body = next(a for a in files[0] if a.startswith("body="))
        self.assertIn(f"- Also charged by this run: #7002 (`{second}`)", body)
        self.assertNotIn("git revert", body)

    def record_writes(self) -> list[list[str]]:
        return [w for w in self.gh.writes() if "dequeuePullRequest" not in " ".join(w)]

    def test_a_pass_note_is_not_a_sighting_so_a_failing_attempt_reopens(
        self,
    ) -> None:
        self.canary_failure_on_closed_record(f"re-run passed: {RUN_URL}/21/attempts/1")
        writes = self.record_writes()
        self.assertEqual(writes[0][2:4], ["PATCH", f"repos/{REPO}/issues/8003"])
        self.assertEqual(writes[1][-1], f"body={AGAIN}{RUN_URL}/21/attempts/1")

    def test_a_recorded_attempt_10_does_not_suppress_attempt_1(self) -> None:
        self.canary_failure_on_closed_record(
            f"{AGAIN}{RUN_URL}/21/attempts/10",
            body=f"- Failing run: {RUN_URL}/21/attempts/10",
        )
        self.assertEqual(len(self.record_writes()), 2)

    def test_a_note_without_the_attempt_does_not_suppress(self) -> None:
        self.canary_failure_on_closed_record(f"{AGAIN}{RUN_URL}/21")
        self.assertEqual(len(self.record_writes()), 2)

    def test_the_failing_run_line_of_the_body_is_a_sighting(self) -> None:
        self.canary_failure_on_closed_record(
            body=f"- Failing run: {RUN_URL}/21/attempts/1"
        )
        self.assertEqual(self.record_writes(), [])

    def test_a_filer_failure_note_is_a_sighting(self) -> None:
        self.canary_failure_on_closed_record(f"{AGAIN}{RUN_URL}/21/attempts/1")
        self.assertEqual(self.record_writes(), [])

    def test_existing_marker_issue_is_commented_not_duplicated(self) -> None:
        verdict = self.failing_verdict()
        marker = f"<!-- babysit-merge-demotion sha={MERGE_SHA} signal=read-back -->"
        self.gh.issues = [
            {"number": 8001, "body": f"{marker}\nold", "user": {"login": IDENTITY}}
        ]
        report = pm.remediate(REPO, verdict, agent_identity=IDENTITY)
        writes = self.gh.writes()
        self.assertEqual([w for w in writes if f"repos/{REPO}/issues" in w], [])
        self.assertTrue(any(f"repos/{REPO}/issues/8001/comments" in w for w in writes))
        self.assertEqual(report["telemetry"], {"demotion_events": 0})

    def test_marker_issue_filed_by_github_actions_is_found(self) -> None:
        verdict = self.failing_verdict()
        marker = f"<!-- babysit-merge-demotion sha={MERGE_SHA} signal=read-back -->"
        self.gh.issues = [
            {"number": 8002, "body": marker, "user": {"login": "github-actions[bot]"}}
        ]
        pm.remediate(REPO, verdict, agent_identity=IDENTITY)
        self.assertTrue(
            any(f"repos/{REPO}/issues/8002/comments" in w for w in self.gh.writes())
        )

    def test_a_sighting_already_commented_is_not_repeated(self) -> None:
        verdict = self.failing_verdict()
        marker = f"<!-- babysit-merge-demotion sha={MERGE_SHA} signal=read-back -->"
        self.gh.issues = [{"number": 8001, "body": marker, "user": {"login": IDENTITY}}]
        detail = verdict.failures[0].detail
        self.gh.comments[8001] = [
            {"body": AGAIN + detail, "user": {"login": "github-actions[bot]"}}
        ]
        pm.remediate(REPO, verdict, agent_identity=IDENTITY)
        self.assertEqual(self.gh.writes(), [])

    def test_an_outside_comment_naming_the_sighting_does_not_suppress_it(
        self,
    ) -> None:
        verdict = self.failing_verdict()
        marker = f"<!-- babysit-merge-demotion sha={MERGE_SHA} signal=read-back -->"
        self.gh.issues = [{"number": 8001, "body": marker, "user": {"login": IDENTITY}}]
        detail = verdict.failures[0].detail
        self.gh.comments[8001] = [
            {"body": AGAIN + detail, "user": {"login": "drive-by"}}
        ]
        pm.remediate(REPO, verdict, agent_identity=IDENTITY)
        self.assertTrue(
            any(f"repos/{REPO}/issues/8001/comments" in w for w in self.gh.writes())
        )

    def test_closed_record_with_a_new_sighting_is_reopened_then_commented(
        self,
    ) -> None:
        verdict = self.failing_verdict()
        marker = f"<!-- babysit-merge-demotion sha={MERGE_SHA} signal=read-back -->"
        self.gh.issues = [
            {
                "number": 8001,
                "state": "closed",
                "body": marker,
                "user": {"login": IDENTITY},
            }
        ]
        report = pm.remediate(REPO, verdict, agent_identity=IDENTITY)
        writes = [
            w for w in self.gh.writes() if "dequeuePullRequest" not in " ".join(w)
        ]
        self.assertEqual(
            writes[0],
            ["api", "-X", "PATCH", f"repos/{REPO}/issues/8001", "-f", "state=open"],
        )
        self.assertIn(f"repos/{REPO}/issues/8001/comments", writes[1])
        self.assertEqual(len(writes), 2)
        self.assertEqual(report["reopened"], [8001])
        listings = [
            a for c in self.gh.calls for a in c if a.startswith(f"repos/{REPO}/issues?")
        ]
        self.assertTrue(listings, "remediate lists the filers' demotion records")
        self.assertTrue(
            all("state=all" in a for a in listings),
            f"a closed record can only be reopened if it is listed: {listings}",
        )

    def test_closed_record_with_an_already_seen_sighting_stays_closed(self) -> None:
        verdict = self.failing_verdict()
        marker = f"<!-- babysit-merge-demotion sha={MERGE_SHA} signal=read-back -->"
        detail = verdict.failures[0].detail
        self.gh.issues = [
            {
                "number": 8001,
                "state": "closed",
                "body": f"{marker}\n- Detail: {detail}",
                "user": {"login": IDENTITY},
            }
        ]
        pm.remediate(REPO, verdict, agent_identity=IDENTITY)
        self.assertEqual(self.gh.writes(), [])

    def test_open_record_is_not_reopened(self) -> None:
        verdict = self.failing_verdict()
        marker = f"<!-- babysit-merge-demotion sha={MERGE_SHA} signal=read-back -->"
        self.gh.issues = [
            {
                "number": 8001,
                "state": "open",
                "body": marker,
                "user": {"login": IDENTITY},
            }
        ]
        pm.remediate(REPO, verdict, agent_identity=IDENTITY)
        self.assertFalse(any("PATCH" in w for w in self.gh.writes()))

    def test_no_failure_means_no_write(self) -> None:
        self.all_green()
        pm.remediate(REPO, self.check(), agent_identity=IDENTITY)
        self.assertEqual(self.gh.writes(), [])

    def test_attribute_triggers_one_rerun_failed_jobs(self) -> None:
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))
        self.gh.add_runs(
            "pr-require-checks.yml",
            "schedule",
            schedule_run(31, created_at="2026-10-12T10:30:00Z"),
        )
        pm.attribute(REPO, self.check())
        self.assertEqual(
            self.gh.writes(),
            [["api", "-X", "POST", f"repos/{REPO}/actions/runs/31/rerun-failed-jobs"]],
        )

    def test_dispatch_full_run_posts_the_workflow_dispatch(self) -> None:
        pm.dispatch_full_run(REPO, ref="main")
        self.assertEqual(
            self.gh.writes(),
            [
                [
                    "api",
                    "-X",
                    "POST",
                    f"repos/{REPO}/actions/workflows/pr-require-checks.yml/dispatches",
                    "-f",
                    "ref=main",
                ]
            ],
        )


class Cli(CheckCase):
    def main(self, *argv: str) -> tuple[int, dict[str, Any]]:
        out = io.StringIO()
        with (
            contextlib.redirect_stdout(out),
            mock.patch.object(pm, "_default_is_human", return_value=human),
        ):
            code = pm.main(
                [
                    "--repo",
                    REPO,
                    "--agent-identity",
                    IDENTITY,
                    "--since",
                    SINCE.isoformat(),
                    *argv,
                ]
            )
        return code, json.loads(out.getvalue())

    def test_the_default_branch_is_read_from_the_repository(self) -> None:
        self.gh.default_branch = "trunk"
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))
        _, report = self.main("--remediate")
        joined = [" ".join(c) for c in self.gh.calls]
        self.assertTrue(any("PostMergeMerged" in c and "b=trunk" in c for c in joined))
        self.assertFalse(any("b=main" in c or "branch=main" in c for c in joined))
        runs = [c for c in joined if "/runs?" in c]
        self.assertTrue(runs)
        self.assertTrue(all("branch=trunk" in c for c in runs))
        self.assertEqual(
            [w[-1] for w in self.gh.writes() if w[3].endswith("/dispatches")],
            ["ref=trunk"],
        )
        self.assertEqual(report["branch"], "trunk")

    def test_a_readable_verdict_without_a_branch_writes_nothing(self) -> None:
        merge = pm.AutoMerge(7001, MERGE_SHA, HEAD_SHA, "2026-10-12T10:00:00Z")
        verdict = pm.PostMergeVerdict(
            True,
            merges=(pm.MergeState(merge, False, (), dispatch_covered=False),),
            reruns=(pm.Rerun(31, f"{RUN_URL}/31", "schedule"),),
            branch=None,
        )
        self.assertTrue(verdict.needs_dispatch)
        with mock.patch.object(pm, "check", return_value=verdict):
            code, report = self.main("--remediate")
        self.assertEqual(code, 3)
        self.assertEqual(self.gh.writes(), [])
        self.assertNotIn("remediation", report)

    def test_unreadable_default_branch_exits_3_without_writes(self) -> None:
        self.gh.default_branch = None
        code, report = self.main("--remediate")
        self.assertEqual(code, 3)
        self.assertFalse(report["readable"])
        self.assertEqual(self.gh.writes(), [])

    def test_the_default_branch_is_read_once_per_process(self) -> None:
        repo_reads = lambda: [c for c in self.gh.calls if c[-1] == f"repos/{REPO}"]  # noqa: E731
        self.assertEqual(pm._default_branch(*REPO.split("/")), "main")
        self.gh.default_branch = "trunk"
        self.assertEqual(pm._default_branch(*REPO.split("/")), "main")
        self.assertEqual(len(repo_reads()), 1)

    def test_a_failed_default_branch_read_is_not_kept(self) -> None:
        self.gh.default_branch = None
        with self.assertRaises(pm.PostMergeReadError):
            pm._default_branch(*REPO.split("/"))
        self.gh.default_branch = "trunk"
        self.assertEqual(pm._default_branch(*REPO.split("/")), "trunk")

    def test_an_explicit_branch_skips_the_lookup(self) -> None:
        self.gh.default_branch = None
        code, report = self.main("--branch", "release")
        self.assertNotEqual(code, 3)
        self.assertEqual(report["branch"], "release")

    def test_read_only_by_default_even_with_failures(self) -> None:
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.gh.add_runs(
            "post-merge-detect-silent-revert.yml",
            "push",
            canary_run(21, conclusion="failure"),
        )
        self.gh.add_runs(
            "pr-require-checks.yml",
            "schedule",
            schedule_run(31, created_at="2026-10-12T10:30:00Z"),
        )
        code, report = self.main()
        self.assertEqual(code, 1)
        self.assertEqual(self.gh.writes(), [])
        self.assertEqual([f["signal"] for f in report["failures"]], ["canary"])
        self.assertNotIn("remediation", report)

    def test_remediate_flag_writes(self) -> None:
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.gh.add_runs(
            "post-merge-detect-silent-revert.yml",
            "push",
            canary_run(21, conclusion="failure"),
        )
        code, report = self.main("--remediate")
        self.assertEqual(code, 1)
        self.assertTrue(self.gh.writes())
        self.assertEqual(report["remediation"]["telemetry"], {"demotion_events": 1})

    def dispatches(self) -> list[list[str]]:
        return [w for w in self.gh.writes() if w[3].endswith("/dispatches")]

    def test_remediate_dispatches_one_full_run_when_no_run_covers_a_merge(
        self,
    ) -> None:
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))
        code, report = self.main("--remediate")
        self.assertEqual(
            self.dispatches(),
            [
                [
                    "api",
                    "-X",
                    "POST",
                    f"repos/{REPO}/actions/workflows/pr-require-checks.yml/dispatches",
                    "-f",
                    "ref=main",
                ]
            ],
        )
        self.assertTrue(report["dispatched"])
        self.assertFalse(report["autoMerges"][0]["verified"])
        self.assertNotEqual(code, 4)
        self.assertEqual(report["remediation"]["errors"], [])

    def test_check_without_remediate_never_dispatches(self) -> None:
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))
        _code, report = self.main()
        self.assertEqual(self.gh.writes(), [])
        self.assertTrue(report["needsDispatch"])
        self.assertNotIn("dispatched", report)

    def test_remediate_does_not_dispatch_when_a_run_covers_the_merge(self) -> None:
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(11, status="in_progress", conclusion=None),
        )
        _, report = self.main("--remediate")
        self.assertEqual(self.dispatches(), [])
        self.assertFalse(report["dispatched"])

    def test_failed_dispatch_exits_4_and_leaves_the_merge_unverified(self) -> None:
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))
        self.gh.fail_reads.add("/dispatches")
        code, report = self.main("--remediate")
        self.assertEqual(code, 4)
        self.assertFalse(report["dispatched"])
        self.assertFalse(report["autoMerges"][0]["verified"])
        self.assertTrue(any("dispatch" in e for e in report["remediation"]["errors"]))

    def test_unreadable_exits_3(self) -> None:
        self.gh.fail_reads.add("PostMergeMerged")
        code, report = self.main("--remediate")
        self.assertEqual(code, 3)
        self.assertEqual(self.gh.writes(), [])
        self.assertFalse(report["readable"])

    def test_clean_exits_0(self) -> None:
        self.gh.merged = [merged_pr(timelineItems=enqueued_by(HUMAN, HUMAN))]
        code, report = self.main()
        self.assertEqual(code, 0)
        self.assertTrue(report["ok"])


class DefaultIsHuman(CheckCase):
    """The CLI's human test calls the real policy function and reads real
    permissions through gh, with no stand-in."""

    def setUp(self) -> None:
        super().setUp()
        self.gh.permissions.update(
            {"agent-lanes": "admin", "lane-bot": "write", "reader": "read"}
        )

    def test_only_a_writer_outside_the_identity_and_self_logins_is_human(self) -> None:
        is_human = pm._default_is_human(REPO, IDENTITY, ["lane-bot"])
        self.assertTrue(is_human(HUMAN))
        for actor in (
            None,
            APP_ACTOR,
            {"__typename": "User", "login": "agent-lanes"},
            {"__typename": "User", "login": "lane-bot"},
            {"__typename": "User", "login": "github-actions"},
            {"__typename": "User", "login": "reader"},
            {"__typename": "User", "login": "stranger"},
        ):
            with self.subTest(actor=actor):
                self.assertFalse(is_human(actor))

    def test_each_login_is_read_once(self) -> None:
        is_human = pm._default_is_human(REPO, IDENTITY, [])
        is_human(HUMAN)
        is_human(HUMAN)
        reads = [c for c in self.gh.calls if "/collaborators/maintainer/" in c[1]]
        self.assertEqual(len(reads), 1)

    def shared_cache(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        patcher = mock.patch.dict(
            os.environ, {pm.run_cache.ENV: str(pathlib.Path(tmp.name) / "cache.json")}
        )
        patcher.start()
        self.addCleanup(patcher.stop)

    def permission_reads(self) -> list[list[str]]:
        return [c for c in self.gh.calls if "/collaborators/" in c[1]]

    def test_a_permission_read_is_shared_with_the_run_and_answers_the_same(
        self,
    ) -> None:
        self.shared_cache()
        first = pm._default_is_human(REPO, IDENTITY, [])
        answers = [first(HUMAN), first({"__typename": "User", "login": "reader"})]
        self.assertEqual(answers, [True, False])
        self.assertEqual(len(self.permission_reads()), 2)
        self.gh.calls.clear()
        policy_read = pm.policy.permission_reader(REPO)
        self.assertEqual(policy_read("maintainer"), "write")
        second = pm._default_is_human(REPO, IDENTITY, [])
        self.assertEqual(
            [second(HUMAN), second({"__typename": "User", "login": "reader"})], answers
        )
        self.assertEqual(self.permission_reads(), [])

    def test_a_404_or_failed_permission_is_never_shared(self) -> None:
        self.shared_cache()
        self.gh.permissions["maintainer"] = 403
        first = pm._default_is_human(REPO, IDENTITY, [])
        with self.assertRaises(pm.PostMergeReadError):
            first(HUMAN)
        self.assertFalse(first({"__typename": "User", "login": "stranger"}))
        self.gh.calls.clear()
        second = pm._default_is_human(REPO, IDENTITY, [])
        with self.assertRaises(pm.PostMergeReadError):
            second(HUMAN)
        self.assertFalse(second({"__typename": "User", "login": "stranger"}))
        self.assertEqual(len(self.permission_reads()), 2)

    def test_a_failed_permission_read_makes_the_verdict_unreadable(self) -> None:
        self.gh.permissions["maintainer"] = 403
        self.gh.merged = [merged_pr(timelineItems=enqueued_by(HUMAN, HUMAN))]
        verdict = pm.check(
            REPO,
            agent_identity=IDENTITY,
            is_human=pm._default_is_human(REPO, IDENTITY, []),
            merged_since=SINCE,
            now=datetime(2026, 10, 12, 18, 0, tzinfo=UTC),
        )
        self.assertFalse(verdict.readable)
        self.assertFalse(verdict.failures)

    def test_the_cli_judges_a_human_enqueue_through_the_real_test(self) -> None:
        self.gh.merged = [merged_pr(timelineItems=enqueued_by(HUMAN, HUMAN))]
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = pm.main(
                [
                    "--repo",
                    REPO,
                    "--agent-identity",
                    IDENTITY,
                    "--since",
                    SINCE.isoformat(),
                ]
            )
        self.assertEqual(code, 0)
        self.assertEqual(json.loads(out.getvalue())["autoMerges"], [])


class IdentityRefusal(CheckCase):
    def main(self, identity: str, *argv: str) -> tuple[int, dict[str, Any]]:
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = pm.main(
                [
                    "--repo",
                    REPO,
                    "--agent-identity",
                    identity,
                    "--since",
                    SINCE.isoformat(),
                    *argv,
                ]
            )
        return code, json.loads(out.getvalue())

    def test_a_shared_bot_identity_is_refused_before_any_read(self) -> None:
        code, report = self.main("github-actions[bot]")
        self.assertEqual(code, 2)
        self.assertEqual(report["error"], "agent-identity-invalid")
        self.assertEqual(self.gh.calls, [])

    def test_remediate_under_another_login_is_refused_before_any_write(self) -> None:
        self.gh.viewer = "maintainer"
        code, report = self.main(IDENTITY, "--remediate")
        self.assertEqual(code, 2)
        self.assertEqual(report["error"], "acting-login-mismatch")
        self.assertEqual(self.gh.writes(), [])

    def test_read_only_check_needs_no_acting_login(self) -> None:
        self.gh.viewer = "maintainer"
        self.gh.merged = [merged_pr(timelineItems=enqueued_by(HUMAN, HUMAN))]
        code, _ = self.main(IDENTITY)
        self.assertEqual(code, 0)


class IdentityPreflight(CheckCase):
    """The lane-start preflight (plan Phase 14, Design T23): the merge gate's
    identity and credential rules, run alone; exit 2 refuses every lane write."""

    def preflight(self, *argv: str) -> tuple[int, dict[str, Any]]:
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = pm.main(
                ["--repo", REPO, "--agent-identity", IDENTITY, "--preflight", *argv]
            )
        return code, json.loads(out.getvalue())

    def test_a_session_holding_only_the_identity_passes_with_no_other_read(
        self,
    ) -> None:
        code, report = self.preflight()
        self.assertEqual((code, report), (0, {"ok": True, "identity": IDENTITY}))
        self.assertEqual(
            [c[:2] for c in self.gh.calls], [["api", "graphql"], ["auth", "status"]]
        )
        self.assertEqual(self.gh.writes(), [])

    def test_the_operator_token_is_refused(self) -> None:
        self.gh.viewer = "maintainer"
        code, report = self.preflight()
        self.assertEqual((code, report["error"]), (2, "acting-login-mismatch"))

    def test_a_second_account_beside_the_identity_is_refused(self) -> None:
        self.gh.accounts.append(
            {"login": "maintainer", "active": False, "host": "github.com"}
        )
        code, report = self.preflight()
        self.assertEqual(
            (code, report["error"]), (2, "credentials:other-account-listed")
        )

    def test_an_unreadable_acting_login_is_refused(self) -> None:
        self.gh.fail_reads.add("PolicyViewer")
        code, report = self.preflight()
        self.assertEqual((code, report["error"]), (2, "acting-login-unreadable"))

    def configured(self, identity: str | None = None, error: str | None = None):
        """push-branch.sh's call: --preflight with no --agent-identity reads the
        identity the repository configures on its default branch."""
        resolve = mock.patch.object(
            pm.policy,
            "resolve",
            side_effect=pm.policy.PolicyReadError(error) if error else None,
            return_value=pm.policy.UnattendedPolicy(
                pm.policy.NOT_ASSESSED, identity, enabled=False
            ),
        )
        out = io.StringIO()
        with resolve as read, contextlib.redirect_stdout(out):
            code = pm.main(["--repo", REPO, "--preflight"])
        return code, json.loads(out.getvalue()), read

    def test_preflight_without_an_identity_reads_the_configured_one(self) -> None:
        code, report, read = self.configured(IDENTITY)
        self.assertEqual((code, report), (0, {"ok": True, "identity": IDENTITY}))
        read.assert_called_once_with(REPO)

    def test_a_configured_identity_the_session_does_not_act_as_is_refused(
        self,
    ) -> None:
        self.gh.viewer = "other-lane[bot]"
        code, report, _ = self.configured(IDENTITY)
        self.assertEqual((code, report["error"]), (2, "acting-login-mismatch"))

    def test_a_repository_that_configures_no_identity_is_refused(self) -> None:
        code, report, _ = self.configured(None)
        self.assertEqual((code, report["error"]), (2, "agent-identity-unconfigured"))

    def test_an_unreadable_config_is_refused(self) -> None:
        code, report, _ = self.configured(error="pr-pipeline.yaml: status 502")
        self.assertEqual(code, 2)
        self.assertTrue(report["error"].startswith("config-unreadable"))

    def test_only_the_preflight_may_omit_the_identity(self) -> None:
        with (
            self.assertRaises(SystemExit) as raised,
            contextlib.redirect_stderr(io.StringIO()),
        ):
            pm.main(["--repo", REPO])
        self.assertEqual(raised.exception.code, 2)
        self.assertEqual(self.gh.calls, [])

    def test_preflight_never_combines_with_remediate(self) -> None:
        with (
            self.assertRaises(SystemExit) as raised,
            contextlib.redirect_stderr(io.StringIO()),
        ):
            pm.main(
                [
                    "--repo",
                    REPO,
                    "--agent-identity",
                    IDENTITY,
                    "--preflight",
                    "--remediate",
                ]
            )
        self.assertEqual(raised.exception.code, 2)
        self.assertEqual(self.gh.calls, [])


PINNED_AT = "2026-10-12T10:00:00Z"


def pin(sha: str, *, author: Any = APP_ACTOR, edited: str | None = None) -> Any:
    return {
        "author": author,
        "body": pm.pin_comment(sha),
        "createdAt": PINNED_AT,
        "lastEditedAt": edited,
    }


def said(author: Any, at: str = "2026-10-12T10:05:00Z") -> Any:
    return {
        "author": author,
        "body": "please wait",
        "createdAt": at,
        "lastEditedAt": None,
    }


class PinnedHead(CheckCase):
    """The read-back source (carried from #7327): the identity's pin comment,
    posted before the enqueue."""

    def test_the_identitys_newest_unedited_pin_is_the_pinned_head(self) -> None:
        self.gh.pin_comments = [pin(OTHER_SHA), pin(HEAD_SHA)]
        self.assertEqual(pm.read_pin(REPO, 7001, IDENTITY), HEAD_SHA)

    def test_a_pin_by_anyone_else_is_ignored(self) -> None:
        for author in (HUMAN, {"__typename": "User", "login": "agent-lanes"}):
            with self.subTest(author=author):
                self.gh.pin_comments = [pin(HEAD_SHA, author=author)]
                self.assertIsNone(pm.read_pin(REPO, 7001, IDENTITY))

    def test_an_edited_newest_pin_is_no_pin(self) -> None:
        self.gh.pin_comments = [
            pin(OTHER_SHA),
            pin(HEAD_SHA, edited="2026-10-12T10:30:00Z"),
        ]
        self.assertIsNone(pm.read_pin(REPO, 7001, IDENTITY))

    def test_a_newest_unpin_ends_the_pin_only_on_another_authors_pull_request(
        self,
    ) -> None:
        unpin = {
            "author": APP_ACTOR,
            "body": f"<!-- babysit-merge-unpin sha={HEAD_SHA} -->\nretired",
            "createdAt": PINNED_AT,
            "lastEditedAt": None,
        }
        cases = (
            ("unpin newest", [pin(OTHER_SHA), unpin], HUMAN, None),
            (
                "pin after unpin",
                [pin(OTHER_SHA), unpin, pin(HEAD_SHA)],
                HUMAN,
                HEAD_SHA,
            ),
            (
                "a person's unpin",
                [pin(OTHER_SHA), {**unpin, "author": HUMAN}],
                HUMAN,
                OTHER_SHA,
            ),
            (
                "the identity's own pull request",
                [pin(OTHER_SHA), unpin],
                APP_ACTOR,
                OTHER_SHA,
            ),
            ("an author that did not read", [pin(OTHER_SHA), unpin], None, OTHER_SHA),
        )
        for label, comments, author, want in cases:
            with self.subTest(label):
                self.assertEqual(
                    pm._pin_sha(7001, IDENTITY, comments, [], author), want
                )
                self.gh.pin_comments, self.gh.pin_author = comments, author
                self.assertEqual(pm.read_pin(REPO, 7001, IDENTITY), want)
                self.assertEqual(pm.read_pins(REPO, [7001], IDENTITY), {7001: want})

    def test_alone_keeps_a_pin_only_the_identity_followed(self) -> None:
        self.gh.pin_comments = [
            said(HUMAN, "2026-10-12T09:00:00Z"),
            pin(HEAD_SHA),
            said(APP_ACTOR),
        ]
        self.gh.pin_reviews = [{"author": HUMAN, "submittedAt": "2026-10-12T09:30:00Z"}]
        self.assertEqual(pm.read_pin(REPO, 7001, IDENTITY, alone=True), HEAD_SHA)

    def test_alone_drops_a_pin_another_author_commented_after(self) -> None:
        for author in (HUMAN, {"__typename": "Bot", "login": "github-actions"}):
            with self.subTest(author=author):
                self.gh.pin_comments = [pin(HEAD_SHA), said(author)]
                self.assertIsNone(pm.read_pin(REPO, 7001, IDENTITY, alone=True))
                self.assertEqual(pm.read_pin(REPO, 7001, IDENTITY), HEAD_SHA)

    def test_alone_drops_a_pin_another_author_reviewed_after(self) -> None:
        self.gh.pin_comments = [pin(HEAD_SHA)]
        self.gh.pin_reviews = [{"author": HUMAN, "submittedAt": "2026-10-12T10:05:00Z"}]
        self.assertIsNone(pm.read_pin(REPO, 7001, IDENTITY, alone=True))

    def test_alone_fails_closed_on_an_unreadable_review_or_time(self) -> None:
        self.gh.pin_comments = [pin(HEAD_SHA)]
        self.gh.pin_reviews = None
        with self.assertRaises(pm.PostMergeReadError):
            pm.read_pin(REPO, 7001, IDENTITY, alone=True)
        self.gh.pin_reviews = [{"author": HUMAN, "submittedAt": "soon"}]
        with self.assertRaises(pm.PostMergeReadError):
            pm.read_pin(REPO, 7001, IDENTITY, alone=True)

    def test_the_read_back_uses_the_pin_comment(self) -> None:
        self.all_green()
        self.gh.merged = [identity_merge()]
        for pins, expected in (
            ([pin(HEAD_SHA)], (True, ())),
            ([pin(OTHER_SHA)], (False, None)),
            ([], (False, ("read-back-unrecorded",))),
        ):
            with self.subTest(pins=len(pins)):
                self.gh.pin_comments = pins
                verdict = pm.check(
                    REPO,
                    agent_identity=IDENTITY,
                    is_human=human,
                    merged_since=SINCE,
                    now=datetime(2026, 10, 12, 11, 0, tzinfo=UTC),
                    pinned_sha=pm.pin_reader(REPO, IDENTITY),
                )
                state = verdict.merges[0]
                self.assertEqual(state.verified, expected[0])
                if expected[1] is not None:
                    self.assertEqual(state.pending, expected[1])
                else:
                    self.assertEqual(
                        [f.signal for f in verdict.failures], [pm.SIGNAL_READ_BACK]
                    )

    def pin_check(self) -> Any:
        return pm.check(
            REPO,
            agent_identity=IDENTITY,
            is_human=human,
            merged_since=SINCE,
            now=datetime(2026, 10, 12, 11, 0, tzinfo=UTC),
            pinned_sha=pm.pin_reader(REPO, IDENTITY),
        )

    def test_the_check_reads_its_pins_in_one_batch(self) -> None:
        self.all_green()
        self.gh.merged = [identity_merge()]
        self.gh.pin_comments = [pin(HEAD_SHA)]
        self.assertTrue(self.pin_check().merges[0].verified)
        reads = [
            c for c in self.gh.calls if any("PostMerge" in a and "Pin" in a for a in c)
        ]
        self.assertEqual(len(reads), 1)
        self.assertIn("PostMergeHeadPins", " ".join(reads[0]))

    def test_a_merge_missing_from_the_pin_batch_is_unreadable(self) -> None:
        self.all_green()
        self.gh.merged = [identity_merge()]
        self.gh.pin_comments = [pin(HEAD_SHA)]
        self.gh.pin_missing = {7001}
        verdict = self.pin_check()
        self.assertFalse(verdict.readable)
        self.assertIn("#7001 pin", verdict.reason)

    def test_a_pin_behind_100_later_comments_is_found(self) -> None:
        chatter = [{"author": HUMAN, "body": "lgtm", "lastEditedAt": None}] * 100
        self.gh.pin_pages = [
            {
                "pageInfo": {"hasNextPage": True, "endCursor": "c1"},
                "nodes": [pin(HEAD_SHA)],
            },
            {"pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": chatter},
        ]
        self.assertEqual(pm.read_pin(REPO, 7001, IDENTITY), HEAD_SHA)
        reads = [c for c in self.gh.calls if any("PostMergePin" in a for a in c)]
        self.assertEqual(len(reads), 2)
        self.assertIn("c=c1", reads[1])

    def test_an_unrecorded_pin_past_the_deadline_is_a_failure(self) -> None:
        self.all_green()
        self.gh.merged = [identity_merge()]
        for now, failed in (
            (datetime(2026, 10, 12, 11, 0, tzinfo=UTC), False),
            (datetime(2026, 10, 12, 16, 1, tzinfo=UTC), True),
        ):
            with self.subTest(now=now):
                verdict = self.check(now=now, pinned=None)
                signals = [f.signal for f in verdict.failures]
                self.assertEqual(signals, [pm.SIGNAL_READ_BACK] if failed else [])
                self.assertFalse(verdict.merges[0].verified)

    def test_a_merge_the_identity_did_not_land_reads_no_pin(self) -> None:
        self.all_green()
        pins: list[Any] = []
        verdict = pm.check(
            REPO,
            agent_identity=IDENTITY,
            is_human=human,
            merged_since=SINCE,
            now=datetime(2026, 10, 12, 11, 0, tzinfo=UTC),
            pinned_sha=lambda merge: pins.append(merge) or None,
        )
        self.assertEqual(pins, [])
        self.assertTrue(verdict.merges[0].verified)


class ExitCodes(CheckCase):
    """Exit 5 holds the merge while any auto-merge is unverified (carried from
    #7327: code, not docs, gates the merge)."""

    def run_cli(self) -> int:
        out = io.StringIO()
        with (
            contextlib.redirect_stdout(out),
            mock.patch.object(pm, "_default_is_human", return_value=human),
        ):
            return pm.main(
                [
                    "--repo",
                    REPO,
                    "--agent-identity",
                    IDENTITY,
                    "--since",
                    SINCE.isoformat(),
                ]
            )

    def test_an_unverified_auto_merge_exits_5(self) -> None:
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.assertEqual(self.run_cli(), 5)

    def test_every_auto_merge_verified_exits_0(self) -> None:
        self.all_green()
        self.assertEqual(self.run_cli(), 0)

    def test_no_auto_merge_exits_0(self) -> None:
        self.gh.merged = [merged_pr(timelineItems=enqueued_by(HUMAN, HUMAN))]
        self.assertEqual(self.run_cli(), 0)

    def test_a_failure_exits_1_ahead_of_unverified(self) -> None:
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.gh.add_runs(
            "post-merge-detect-silent-revert.yml", "push", canary_run(21, "failure")
        )
        self.assertEqual(self.run_cli(), 1)

    def test_without_since_the_gates_floor_is_used(self) -> None:
        floor = datetime(2026, 10, 12, 9, 0, tzinfo=UTC)
        out = io.StringIO()
        with (
            contextlib.redirect_stdout(out),
            mock.patch.object(pm, "_default_is_human", return_value=human),
            mock.patch.object(
                pm, "default_floor", return_value=(floor, {})
            ) as computed,
            mock.patch.object(pm, "check", wraps=pm.check) as checked,
        ):
            pm.main(["--repo", REPO, "--agent-identity", IDENTITY])
        computed.assert_called_once_with(REPO, IDENTITY, [])
        self.assertEqual(checked.call_args.kwargs["merged_since"], floor)
        self.assertEqual(json.loads(out.getvalue())["since"], floor.isoformat())

    def test_an_unreadable_floor_exits_3(self) -> None:
        out = io.StringIO()
        with (
            contextlib.redirect_stdout(out),
            mock.patch.object(
                pm, "default_floor", side_effect=pm.policy.PolicyReadError("x")
            ),
        ):
            self.assertEqual(pm.main(["--repo", REPO, "--agent-identity", IDENTITY]), 3)


MAIN_SHA = "6" * 40
CONFIG_SHA = "7" * 40
BINDING = {
    "mainSha": MAIN_SHA,
    "configSha": CONFIG_SHA,
    "demotion": {
        "active": False,
        "reason": None,
        "records": [9],
        "newestCreated": "2026-10-11T08:00:00+00:00",
        "clearedAt": "2026-10-11T09:00:00+00:00",
    },
}


class SharedAnswer(CheckCase):
    """The report the pr-merge run writes once and every candidate's gate
    reads back (`read_shared`, `--postmerge-result`): the same answer as the
    gate's own check, bound to the head and config it was read at."""

    def write_report(self, *extra: str) -> pathlib.Path:
        out = io.StringIO()
        with (
            contextlib.redirect_stdout(out),
            mock.patch.object(pm, "_default_is_human", return_value=human),
            mock.patch.object(pm, "default_floor", return_value=(SINCE, BINDING)),
        ):
            pm.main(["--repo", REPO, "--agent-identity", IDENTITY, *extra])
        directory = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        path = directory / "post-merge.json"
        path.write_text(out.getvalue(), encoding="utf-8")
        return path

    def canary_failure(self) -> None:
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.gh.add_runs(
            "post-merge-detect-silent-revert.yml", "push", canary_run(21, "failure")
        )

    def test_a_failure_refuses_as_the_gates_own_check_does(self) -> None:
        self.canary_failure()
        shared = pm.read_shared(str(self.write_report()))
        assert shared is not None
        self.assertEqual(shared.gate.refusal, "failure:canary#7001")
        self.assertEqual(shared.floor, SINCE)
        self.assertEqual(
            (shared.main_sha, shared.config_sha, shared.identity),
            (MAIN_SHA, CONFIG_SHA, IDENTITY),
        )
        self.assertEqual(
            shared.demotion,
            pm.policy.Demotion(
                False,
                None,
                (9,),
                datetime(2026, 10, 11, 8, 0, tzinfo=UTC),
                datetime(2026, 10, 11, 9, 0, tzinfo=UTC),
            ),
        )
        self.assertIs(shared.lane_merges_only, False)

    def test_the_report_reads_back_as_the_gates_own_answer(self) -> None:
        for scenario in (self.canary_failure, self.all_green):
            with self.subTest(scenario=scenario.__name__):
                self.setUp()
                scenario()
                shared = pm.read_shared(str(self.write_report()))
                assert shared is not None
                fresh = pm.gate_from_report(
                    pm.check(
                        REPO,
                        agent_identity=IDENTITY,
                        is_human=human,
                        merged_since=SINCE,
                        pinned_sha=pm.pin_reader(REPO, IDENTITY),
                    ).report()
                )
                self.assertEqual(shared.gate.refusal, fresh.refusal)
                self.assertEqual(shared.gate.report, fresh.report)
                merge = mock.Mock(number=7001)
                self.assertEqual(shared.gate.verified(merge), fresh.verified(merge))

    def test_a_verified_merge_is_verified_and_no_other(self) -> None:
        report = {
            "ok": True,
            "autoMerges": [
                {"number": 1, "verified": True},
                {"number": 2, "verified": False},
            ],
        }
        gate = pm.gate_from_report(report)
        self.assertIsNone(gate.refusal)
        self.assertEqual(
            [gate.verified(mock.Mock(number=n)) for n in (1, 2, 3)],
            [True, False, False],
        )
        self.assertFalse(
            pm.gate_from_report({**report, "ok": False}).verified(mock.Mock(number=1))
        )

    def test_an_unreadable_or_unbound_report_is_not_shared(self) -> None:
        self.assertIsNone(pm.read_shared("/nonexistent/post-merge.json"))
        path = self.write_report("--since", SINCE.isoformat())
        self.assertNotIn("shared", json.loads(path.read_text(encoding="utf-8")))
        self.assertIsNone(pm.read_shared(str(path)))
        path = self.write_report("--branch", "main")
        self.assertIsNone(pm.read_shared(str(path)))
        good = json.loads(self.write_report().read_text(encoding="utf-8"))
        for change in (
            {"readable": False},
            {"since": "2026-10-12T00:00:00"},
            {"shared": {**good["shared"], "mainSha": "main"}},
            {"shared": {**good["shared"], "computedAt": None}},
            {"shared": {**good["shared"], "laneMergesOnly": "yes"}},
            {"shared": {**good["shared"], "demotion": {"active": "no"}}},
        ):
            with self.subTest(change=change):
                path.write_text(json.dumps({**good, **change}), encoding="utf-8")
                self.assertIsNone(pm.read_shared(str(path)))
        path.write_text("not json", encoding="utf-8")
        self.assertIsNone(pm.read_shared(str(path)))
        whole = json.dumps(good)
        broken = {k: v for k, v in good["shared"].items() if k != "computedAt"}
        for text in (
            whole[: len(whole) // 2],
            json.dumps({**good, "shared": {**good["shared"], "computedAt": "soon"}}),
            json.dumps({**good, "shared": broken}),
        ):
            with self.subTest(text=text[:40]):
                path.write_text(text, encoding="utf-8")
                self.assertIsNone(pm.read_shared(str(path)))

    def test_a_written_answer_reads_back_as_the_scripts_own(self) -> None:
        self.all_green()
        path = self.write_report()
        original = json.loads(path.read_text(encoding="utf-8"))
        shared = pm.read_shared(str(path))
        assert shared is not None
        path.unlink()
        self.assertTrue(pm.write_shared(str(path), shared))
        written = json.loads(path.read_text(encoding="utf-8"))
        self.assertEqual(set(written), set(original))
        self.assertEqual(set(written["shared"]), set(original["shared"]))
        reread = pm.read_shared(str(path))
        assert reread is not None
        self.assertEqual(dataclasses.replace(reread, gate=shared.gate), shared)
        self.assertEqual(
            (reread.gate.refusal, reread.gate.report),
            (shared.gate.refusal, shared.gate.report),
        )
        self.assertEqual(list(path.parent.iterdir()), [path])

    def test_a_failed_write_is_reported_and_leaves_the_old_answer(self) -> None:
        self.all_green()
        path = self.write_report()
        before = path.read_text(encoding="utf-8")
        shared = pm.read_shared(str(path))
        assert shared is not None
        err = io.StringIO()
        with (
            contextlib.redirect_stderr(err),
            mock.patch.object(pm.os, "replace", side_effect=OSError("disk full")),
        ):
            self.assertFalse(pm.write_shared(str(path), shared))
        self.assertIn("disk full", err.getvalue())
        self.assertEqual(path.read_text(encoding="utf-8"), before)
        self.assertEqual(list(path.parent.iterdir()), [path])
        with contextlib.redirect_stderr(io.StringIO()):
            self.assertFalse(pm.write_shared(".", shared))

    def test_the_default_floor_names_what_it_was_read_from(self) -> None:
        demotion = pm.policy.Demotion(False, None, (9,), None, None)
        with (
            mock.patch.object(
                pm.policy, "_default_branch_head", return_value=("main", MAIN_SHA)
            ),
            mock.patch.object(
                pm.policy, "newest_config_commit", return_value=CONFIG_SHA
            ) as newest,
            mock.patch.object(pm.policy, "read_demotion", return_value=demotion),
            mock.patch.object(pm.policy, "merged_since_floor", return_value=SINCE),
        ):
            floor, read_from = pm.default_floor(REPO, IDENTITY, [])
        newest.assert_called_once_with(REPO, MAIN_SHA)
        self.assertEqual(floor, SINCE)
        self.assertEqual(
            read_from,
            {
                "mainSha": MAIN_SHA,
                "configSha": CONFIG_SHA,
                "demotion": {
                    "active": False,
                    "reason": None,
                    "records": [9],
                    "newestCreated": None,
                    "clearedAt": None,
                },
            },
        )

    def test_a_shared_answer_keeps_the_policy_floor_it_was_computed_from(
        self,
    ) -> None:
        later_floor = datetime(2026, 10, 12, 9, 30, tzinfo=UTC)
        gate = pm.gate_from_report({"readable": False, "reason": "unreadable: x"})
        shared = pm.policy.SharedPostMerge(
            main_sha=TIP_SHA,
            config_sha=HEAD_SHA,
            identity=IDENTITY,
            self_logins=frozenset(),
            lane_merges_only=True,
            computed_at=datetime.now(UTC),
            demotion=pm.policy.Demotion(False, None, (), None, None),
            floor=later_floor,
            gate=gate,
            policy_floor=SINCE,
        )
        with tempfile.TemporaryDirectory() as tmp:
            path = str(pathlib.Path(tmp) / "post-merge.json")
            self.assertTrue(pm.write_shared(path, shared))
            data = json.loads(pathlib.Path(path).read_text(encoding="utf-8"))
            data["readable"] = True
            pathlib.Path(path).write_text(json.dumps(data), encoding="utf-8")
            read = pm.read_shared(path)
            assert read is not None
            self.assertEqual((read.floor, read.policy_floor), (later_floor, SINCE))
            data["readable"] = False
            pathlib.Path(path).write_text(json.dumps(data), encoding="utf-8")
            for floor, found in ((SINCE, True), (later_floor, False)):
                known = pm._unreadable_at(path, TIP_SHA, floor, IDENTITY, True)
                self.assertEqual(known is not None, found, floor)

    def test_a_long_history_past_the_page_limit_is_unreadable(self) -> None:
        self.all_green()
        recent = identity_merge()
        older = merged_pr(
            number=6001,
            mergedAt="2026-10-11T09:00:00Z",
            updatedAt="2026-10-12T08:00:00Z",
        )
        endless = {
            "pageInfo": {"hasNextPage": True, "endCursor": "c"},
            "nodes": [older],
        }
        first = {
            "pageInfo": {"hasNextPage": True, "endCursor": "c"},
            "nodes": [recent, older],
        }
        old_floor = datetime(2026, 10, 1, tzinfo=UTC)
        later_floor = datetime(2026, 10, 12, 9, 30, tzinfo=UTC)
        check_now = datetime(2026, 10, 12, 10, 30, tzinfo=UTC)
        for since, pages, readable in (
            (old_floor, [first] + [endless] * pm.MERGED_PAGE_LIMIT, False),
            (later_floor, [first, first], True),
        ):
            with self.subTest(since=since):
                self.gh.merged_pages = list(pages)
                verdict = pm.check(
                    REPO,
                    agent_identity=IDENTITY,
                    is_human=human,
                    merged_since=since,
                    now=check_now,
                    pinned_sha=lambda _merge: HEAD_SHA,
                    lane_merges_only=True,
                )
                self.assertEqual(verdict.readable, readable, verdict.reason)
                if not readable:
                    self.assertIn("longer than the read limit", verdict.reason or "")

    def test_a_tag_named_like_the_branch_does_not_count_a_canary_as_on_branch(
        self,
    ) -> None:
        self.gh.merged = [merged_pr()]
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.gh.add_runs(
            "post-merge-detect-silent-revert.yml",
            "push",
            canary_run(21, head_sha=OTHER_SHA),
        )
        self.gh.descendants.add(OTHER_SHA)
        self.gh.bare_main = {OTHER_SHA}
        self.assertFalse(self.check(pinned=None).merges[0].verified)

    def test_an_unreadable_branch_tip_fails_closed_for_canary_on_branch(self) -> None:
        self.gh.merged = [merged_pr()]
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.gh.add_runs(
            "post-merge-detect-silent-revert.yml",
            "push",
            canary_run(21, head_sha=LATER_SHA),
        )
        self.gh.descendants.add(LATER_SHA)
        self.gh.fail_reads.add("git/ref/heads/main")
        verdict = self.check(pinned=None)
        self.assertFalse(verdict.readable)
        self.assertEqual(pm.verdict_exit(verdict), pm.EXIT_UNREADABLE)

    def test_an_unreadable_branch_compare_fails_closed_for_canary_on_branch(
        self,
    ) -> None:
        self.gh.merged = [merged_pr()]
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.gh.add_runs(
            "post-merge-detect-silent-revert.yml",
            "push",
            canary_run(21, head_sha=LATER_SHA),
        )
        self.gh.descendants.add(LATER_SHA)
        self.gh.fail_reads.add(f"compare/{LATER_SHA}...{TIP_SHA}")
        verdict = self.check(pinned=None)
        self.assertFalse(verdict.readable)
        self.assertEqual(pm.verdict_exit(verdict), pm.EXIT_UNREADABLE)


class SharedHumanTest(unittest.TestCase):
    def test_the_cli_judges_actors_with_the_shared_human_test(self) -> None:
        with mock.patch.object(pm.policy, "is_human", return_value=True) as shared:
            judged = pm._default_is_human(REPO, IDENTITY, ["lane[bot]"])(HUMAN)
        self.assertTrue(judged)
        self.assertEqual(shared.call_args.args, (HUMAN,))
        self.assertEqual(shared.call_args.kwargs["agent_identity"], IDENTITY)
        self.assertEqual(shared.call_args.kwargs["self_logins"], ["lane[bot]"])


class DequeueIdentityEntries(CheckCase):
    def test_only_the_named_identity_entries_are_dequeued(self) -> None:
        self.gh.queue = [
            {"enqueuer": APP_ACTOR, "pullRequest": {"id": "PR_a", "number": 1}},
            {"enqueuer": APP_ACTOR, "pullRequest": {"id": "PR_b", "number": 2}},
            {"enqueuer": HUMAN, "pullRequest": {"id": "PR_c", "number": 3}},
        ]
        done: list[int] = []
        unknown = pm.dequeue_identity_entries(
            REPO, "main", IDENTITY, numbers={2, 3}, dequeued=done
        )
        self.assertEqual((done, unknown), ([2], 0))
        mutations = [c for c in self.gh.calls if any("dequeue" in a for a in c)]
        self.assertEqual(len(mutations), 1)
        self.assertIn("id=PR_b", mutations[0])

    def test_a_failed_dequeue_does_not_stop_the_rest(self) -> None:
        self.gh.queue = [
            {"enqueuer": APP_ACTOR, "pullRequest": {"id": "PR_a", "number": 1}},
            {"enqueuer": APP_ACTOR, "pullRequest": {"id": "PR_b", "number": 2}},
        ]
        self.gh.fail_reads = {"id=PR_a"}
        done: list[int] = []
        with self.assertRaises(pm.PostMergeWriteError) as raised:
            pm.dequeue_identity_entries(REPO, "main", IDENTITY, dequeued=done)
        self.assertEqual(done, [2])
        self.assertIn("dequeue #1", str(raised.exception))


class RoleLabelRead(unittest.TestCase):
    """`_role_label`: an absent tracker config (404) is the default label; any
    other failed read raises when `strict`, so a merge gate never holds on a
    label the tracker may have remapped, and stays the default otherwise."""

    def _read(self, proc: subprocess.CompletedProcess[str], **kw: Any) -> str:
        with mock.patch.object(pm, "gh_capture", return_value=proc):
            return pm._role_label("o", "r", **kw)

    def _read_files(self, files: dict[str, str], **kw: Any) -> str:
        """`_role_label` against a default branch holding only `files`."""
        missing = completed(returncode=1, stderr="gh: Not Found (HTTP 404)")

        def answer(args: list[str]) -> subprocess.CompletedProcess[str]:
            path = args[-1].removeprefix("repos/o/r/contents/")
            if path in files:
                return subprocess.CompletedProcess(["gh"], 0, files[path], "")
            return missing

        with mock.patch.object(pm, "gh_capture", side_effect=answer):
            return pm._role_label("o", "r", **kw)

    def test_a_mapped_label(self) -> None:
        yaml = "tracker:\n  config:\n    role_labels:\n      human-gated: ' human-review '\n"
        files = {pm.tracker_binding.YAML_PATH: yaml}
        self.assertEqual(self._read_files(files, strict=True), "human-review")

    def test_a_label_the_yaml_binding_maps(self) -> None:
        yaml = "tracker:\n  config:\n    role_labels:\n      human-gated: by-yaml\n"
        files = {pm.tracker_binding.YAML_PATH: yaml}
        self.assertEqual(self._read_files(files, strict=True), "by-yaml")

    def test_a_yaml_file_the_seam_refuses_raises_when_strict(self) -> None:
        roles = "tracker:\n  config:\n    role_labels:\n      human-gated: "
        for text in (
            "tracker: {provider: github}\n",
            f"{roles}''\n",
            f"{roles}'a,b'\n",
        ):
            files = {pm.tracker_binding.YAML_PATH: text}
            with self.subTest(text):
                with self.assertRaises(pm.PostMergeReadError):
                    self._read_files(files, strict=True)
                self.assertEqual(self._read_files(files), pm.DEFAULT_ROLE_LABEL)

    def test_an_absent_config_is_the_default_even_strict(self) -> None:
        proc = completed(returncode=1, stderr="gh: Not Found (HTTP 404)")
        self.assertEqual(self._read(proc, strict=True), pm.DEFAULT_ROLE_LABEL)

    def test_a_failed_read_raises_when_strict(self) -> None:
        for stderr in (
            "gh: Server Error (HTTP 502)",
            "gh: API rate limit exceeded for installation. If you reach out to"
            " GitHub Support for help, please include the request ID"
            " 8000:1DF2D:1EE39F:657D15:6ADAF110 and timestamp 2026-10-23"
            " 05:30:57 UTC. For more on scraping GitHub and how it may affect"
            " your rights, please review our Terms of Service"
            " (https://docs.github.com/en/site-policy/github-terms/"
            "github-terms-of-service) (HTTP 403)",
            "timeout",
        ):
            with self.subTest(stderr=stderr):
                proc = completed(returncode=1, stderr=stderr)
                with self.assertRaises(pm.PostMergeReadError):
                    self._read(proc, strict=True)
                self.assertEqual(self._read(proc), pm.DEFAULT_ROLE_LABEL)


class DefaultBranchFilesFromTheBaseCheckout(unittest.TestCase):
    """`_default_branch_text` takes a file from the checkout
    `CONFIG_CHECKOUT_ENV` names when its HEAD is main's tip the workflow step
    resolved (`MAIN_TIP_SHA`); any other commit, and a file the checkout lacks,
    read through the contents API."""

    PIPELINE = "merge:\n  rung: C2\n"

    def setUp(self) -> None:
        tmp = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.checkout = tmp / ".base"
        self.git("init", "-q", str(self.checkout))
        self.enterContext(
            mock.patch.dict(
                os.environ,
                {
                    pm.policy.CONFIG_CHECKOUT_ENV: str(self.checkout),
                    "GITHUB_REPOSITORY": "o/r",
                },
            )
        )
        self.api_paths: list[str] = []

    def git(self, *args: str) -> str:
        git_bin = shutil.which("git")
        assert git_bin is not None
        return subprocess.run(  # noqa: S603 -- test fixture runs resolved git binary
            [git_bin, "-c", "user.name=t", "-c", "user.email=t@t",
             "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null", *args],
            check=True, capture_output=True, text=True,
            env={**os.environ, "GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_NOSYSTEM": "1"},
        ).stdout.strip()  # fmt: skip

    def commit(self, files: dict[str, str]) -> str:
        for path, text in files.items():
            (self.checkout / path).parent.mkdir(parents=True, exist_ok=True)
            (self.checkout / path).write_text(text)
        self.git("-C", str(self.checkout), "add", "-A")
        self.git("-C", str(self.checkout), "commit", "-q", "-m", "config")
        return self.git("-C", str(self.checkout), "rev-parse", "HEAD")

    def answer(self, args: list[str]) -> subprocess.CompletedProcess[str]:
        """The contents API: the tracker binding maps `from-api`, and every
        other path is absent."""
        path = args[-1].removeprefix("repos/o/r/contents/")
        self.api_paths.append(path)
        if path == pm.tracker_binding.YAML_PATH:
            return subprocess.CompletedProcess(["gh"], 0, binding("from-api"), "")
        return completed(returncode=1, stderr="gh: Not Found (HTTP 404)")

    def read(self, tip: str) -> tuple[str, str | None]:
        with (
            mock.patch.dict(os.environ, {"MAIN_TIP_SHA": tip}),
            mock.patch.object(pm, "gh_capture", side_effect=self.answer),
        ):
            return (
                pm._role_label("o", "r", strict=True),
                pm._default_branch_text("o", "r", pm.policy.CONFIG_PATH),
            )

    def test_a_checkout_at_mains_tip_answers_with_no_contents_read(self) -> None:
        sha = self.commit(
            {
                pm.tracker_binding.YAML_PATH: binding("from-checkout"),
                pm.policy.CONFIG_PATH: self.PIPELINE,
            }
        )
        self.assertEqual(self.read(sha), ("from-checkout", self.PIPELINE))
        self.assertEqual(
            self.api_paths, [], "no contents read while the checkout answers"
        )

    def test_a_checkout_at_another_commit_reads_the_contents_api(self) -> None:
        self.commit(
            {
                pm.tracker_binding.YAML_PATH: binding("from-checkout"),
                pm.policy.CONFIG_PATH: self.PIPELINE,
            }
        )
        self.assertEqual(self.read("a" * 40), ("from-api", None))
        self.assertEqual(
            self.api_paths,
            [pm.tracker_binding.YAML_PATH, pm.policy.CONFIG_PATH],
            "both files read through the API when main's tip is another commit",
        )

    def test_a_file_the_checkout_lacks_reads_the_contents_api(self) -> None:
        sha = self.commit({pm.policy.CONFIG_PATH: self.PIPELINE})
        self.assertEqual(self.read(sha), ("from-api", self.PIPELINE))
        self.assertEqual(
            self.api_paths,
            [pm.tracker_binding.YAML_PATH],
            "only the file absent from the checkout is read through the API",
        )


def binding(label: str) -> str:
    return f"tracker:\n  config:\n    role_labels:\n      human-gated: {label}\n"


class SeveralInFlight(CheckCase):
    """`merge.max-in-flight` above 1: several lane merges land unverified, and
    one red full run on a head containing them all charges every one."""

    def test_a_red_run_charges_every_unverified_lane_merge_and_demotes(
        self,
    ) -> None:
        commits = ("6" * 40, "7" * 40, "8" * 40)
        self.gh.merged = [
            identity_merge(
                number=7101 + i,
                mergeCommit={"oid": sha},
                mergedAt=f"2026-10-12T10:0{i}:00Z",
            )
            for i, sha in enumerate(commits)
        ]
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(
                41,
                conclusion="failure",
                run_attempt=2,
                created_at="2026-10-12T10:05:00Z",
            ),
        )
        self.gh.attempts[(41, 1)] = dispatch_run(
            41, conclusion="failure", created_at="2026-10-12T10:05:00Z"
        )
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))
        verdict = pm.check(
            REPO,
            agent_identity=IDENTITY,
            is_human=human,
            merged_since=SINCE,
            now=datetime(2026, 10, 12, 11, 0, tzinfo=UTC),
            pinned_sha=lambda _merge: HEAD_SHA,
            lane_merges_only=True,
        )
        charged = [(f.signal, f.merge.number) for f in verdict.failures]
        self.assertEqual(
            charged, [("dispatch", 7101), ("dispatch", 7102), ("dispatch", 7103)]
        )
        gate = pm.gate_from_report(verdict.report())
        self.assertEqual(
            gate.refusal, "failure:dispatch#7101,dispatch#7102,dispatch#7103"
        )
        self.assertFalse(any(gate.verified(m.merge) for m in verdict.merges))
        report = pm.remediate(REPO, verdict, agent_identity=IDENTITY)
        self.assertEqual(report["telemetry"], {"demotion_events": 1})
        self.assertEqual(report["errors"], [])


if __name__ == "__main__":
    unittest.main()
