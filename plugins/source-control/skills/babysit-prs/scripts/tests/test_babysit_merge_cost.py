"""`cost_decision`: only an owner `**Decision recorded.**` comment on the
pull request, or on its linked issue naming it as `#<number>`, linked from
the body, clears a cost hold, for the head it decided and a later head whose
every change since is a base merge (owner decisions Q17 c and Q18 d on
#9436)."""

from __future__ import annotations

import os
import pathlib
import subprocess
import sys
import unittest
from dataclasses import dataclass
from datetime import datetime, timedelta
from typing import Any, ClassVar
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_gh_transport as gh_transport
import babysit_merge_holds_cli as merge_holds_cli
import babysit_merge_policy as policy
import babysit_merge_policy_files as policy_files
import babysit_merge_policy_gh as policy_gh

REPO = "owner/repo"
LINK = "https://github.com/owner/repo/issues/40#issuecomment-7"
IDENTITY = "agent-lanes[bot]"
PR_CREATED = "2026-10-22T10:00:00Z"
HEAD = "0123456789abcdef0123456789abcdef01234567"
BASE = "main"
OLD = "fedcba9876543210fedcba9876543210fedcba98"
CHECKS = {
    "pr-review-hosted.yml": "PR Review / review-status",
    "pr-review-security-hosted.yml": "PR Review Security / review-status",
}
PULL = {
    "number": 99,
    "created_at": PR_CREATED,
    "head": {"sha": HEAD, "ref": "fix/cost", "repo": {"full_name": REPO}},
    "base": {"sha": "89abcdef0123456789abcdef0123456789abcdef", "ref": BASE},
}
TF = {"filename": "infra/main.tf", "status": "modified", "patch": "@@ -1 +1 @@\n-a\n+b"}


@dataclass(frozen=True)
class _RunSpec:
    criteria: str = "cost"
    lane: str = "pr-review-hosted.yml"
    job: str | None = None
    notice: str | None = None
    created: str = "2026-10-22T10:30:00Z"
    repo: str | None = REPO


def _run(
    sha: str,
    at: str = "2026-10-22T11:00:00Z",
    **kwargs: Any,
) -> dict[str, Any]:
    spec = _RunSpec(**kwargs)
    message = (
        f"claude-lane-hold lane=claude-review sha={spec.notice or sha} "
        f"criteria={spec.criteria} label=needs-human"
    )
    return {
        "lane": spec.lane,
        "sha": sha,
        "at": at,
        "job": spec.job or CHECKS[spec.lane],
        "created": spec.created,
        "repo": spec.repo,
        "notes": [{"annotation_level": "notice", "message": message}],
    }


def _net(*files: dict[str, Any]) -> dict[str, Any]:
    return {"files": list(files)}


MAIN = "5" * 40
TIP = "3" * 40


def _history(sha: str, answer: Any) -> Any:
    if not isinstance(answer, dict) or "commits" in answer or "files" not in answer:
        return answer
    commits = [{"sha": OLD if sha == HEAD else sha, "parents": [{"sha": MAIN}]}]
    if sha == HEAD:
        commits.append({"sha": HEAD, "parents": [{"sha": OLD}, {"sha": MAIN}]})
    return answer | {"commits": commits, "total_commits": len(commits)}


def _push(after: str, timestamp: str) -> dict[str, Any]:
    """A push of `after` to the head branch, as the repository activity API
    lists it."""
    return {
        "after": after,
        "timestamp": timestamp,
        "activity_type": "push",
        "ref": "refs/heads/fix/cost",
    }


def _newest_first(moves: list[dict[str, Any]]) -> list[dict[str, Any]]:
    return sorted(moves, key=lambda m: m["timestamp"], reverse=True)


def _pushes(runs: list[dict[str, Any]]) -> list[dict[str, Any]]:
    first: dict[str, str] = {}
    for r in runs:
        first[r["sha"]] = min(first.get(r["sha"], r["at"]), r["at"])
    return _newest_first(
        [
            _push(
                sha,
                (datetime.fromisoformat(at) - timedelta(minutes=5)).strftime(
                    "%Y-%m-%dT%H:%M:%SZ"
                ),
            )
            for sha, at in first.items()
        ]
    )


class Lanes:
    """The head reads of `_noticed_head` over `runs`, the compares (a run's
    head answers _net(TF) unless `compares` names it) and the head branch's
    push history (`activity`, by default `_pushes(runs)`). A read whose label
    (or `compare <sha>`, or `activity`) is `unreadable` fails. `reads` logs
    every endpoint and `envs` the environment each lane read took."""

    def __init__(
        self,
        runs: list[dict[str, Any]],
        compares: dict[str, Any],
        unreadable: str = "",
        activity: Any = None,
    ) -> None:
        self.runs = runs
        self.compares = {r["sha"]: _net(TF) for r in runs} | compares
        self.unreadable = unreadable
        self.activity = _pushes(runs) if activity is None else activity
        self.reads: list[str] = []
        self.envs: list[Any] = []

    def get_pages(self, endpoint: str, env: Any = None) -> tuple[int | None, Any]:
        """The activity as `gh api --paginate --slurp` gives it: one entry
        per page of 100."""
        self.reads.append(endpoint)
        assert endpoint == (
            "repos/owner/repo/activity?ref=refs%2Fheads%2Ffix%2Fcost"
            "&direction=desc&per_page=100"
        ), endpoint
        self.envs.append(env)
        if self.unreadable == "activity":
            return 404, None
        if not isinstance(self.activity, list):
            return 200, [self.activity]
        moves = self.activity
        return 200, [moves[i : i + 100] for i in range(0, max(len(moves), 1), 100)]

    def get(self, endpoint: str, env: Any = None) -> tuple[int | None, Any]:
        _ = env
        self.reads.append(endpoint)
        if "/git/ref/heads/" in endpoint:
            return (
                (404, None)
                if self.unreadable == "ref"
                else (200, {"object": {"sha": TIP}})
            )
        if endpoint.endswith(f"...{TIP}"):
            parent = endpoint.split("/compare/", 1)[1].split("...")[0]
            return 200, {"status": "ahead" if parent == MAIN else "diverged"}
        sha, _, query = endpoint.rsplit("...", 1)[1].partition("?")
        page = int(query.rsplit("page=", 1)[1]) if query else 0
        read = f"compare {sha}" + (f" page {page}" if page else "")
        if sha not in self.compares or self.unreadable == read:
            return 404, None
        answer = _history(sha, self.compares[sha])
        commits = answer.get("commits") if isinstance(answer, dict) else None
        if not isinstance(commits, list):
            return 200, answer
        cut = commits[(page - 1) * 100 : page * 100] if page else commits[:250]
        return 200, answer | {"commits": cut}

    def paginated(
        self, endpoint: str, label: str, items_key: str | None = None, env: Any = None
    ) -> list[dict[str, Any]]:
        self.reads.append(endpoint)
        self.envs.append(env)
        if label == self.unreadable:
            raise policy.PolicyReadError(label)
        prefix = "repos/owner/repo/"
        if "/actions/workflows/" in endpoint:
            lane = endpoint.split("/actions/workflows/", 1)[1].split("/", 1)[0]
            assert endpoint == (
                f"{prefix}actions/workflows/{lane}/runs?event=pull_request"
                "&branch=fix%2Fcost&per_page=100"
            ), endpoint
            assert items_key == "workflow_runs"
            return [
                {
                    "id": i + 1,
                    "head_sha": r["sha"],
                    "created_at": r["created"],
                    "head_repository": r["repo"] and {"full_name": r["repo"]},
                }
                for i, r in enumerate(self.runs)
                if r["lane"] == lane
            ]
        if "/jobs?" in endpoint:
            assert items_key == "jobs"
            n = int(endpoint.split("/actions/runs/", 1)[1].split("/", 1)[0])
            run = self.runs[n - 1]
            return [{"id": n, "name": run["job"], "completed_at": run["at"]}]
        n = int(endpoint.split("/check-runs/", 1)[1].split("/", 1)[0])
        assert endpoint == f"{prefix}check-runs/{n}/annotations?per_page=100", endpoint
        return self.runs[n - 1]["notes"]


PROOF = '\n\nOwner, verbatim: "Approve it."'


def _comment(**changes: Any) -> dict[str, Any]:
    return {
        "issue_url": "https://api.github.com/repos/owner/repo/issues/40",
        "user": {"login": "owner-person", "type": "User"},
        "performed_via_github_app": None,
        "body": f"**Decision recorded.** Cost: approve the larger runner for #99.{PROOF}",
        "node_id": "IC_7",
        "created_at": "2026-10-22T12:00:00Z",
    } | changes


@dataclass(frozen=True)
class _DecideSpec:
    body: str = f"Closes #40\n\nCost decision: {LINK}\n"
    comment: dict[str, Any] | None = None
    status: int = 200
    permission: str = "admin"
    edited: Any = None
    issue: int | None = 40
    node: Any = ...
    created: Any = None
    runs: list[dict[str, Any]] | None = None
    compares: dict[str, Any] | None = None
    unreadable: str = ""
    pull: dict[str, Any] | None = None
    head: str = HEAD
    activity: Any = None


class CostDecision(unittest.TestCase):
    def decide(self, **kwargs: Any) -> str | None:
        spec = _DecideSpec(**kwargs)
        created = PR_CREATED if spec.created is None else spec.created
        self.lanes = lanes = Lanes(
            [_run(HEAD)] if spec.runs is None else spec.runs,
            spec.compares or {},
            spec.unreadable,
            spec.activity,
        )
        self.reads = lanes.reads

        def get(endpoint: str, env: Any = None) -> tuple[int | None, Any]:
            if "/compare/" in endpoint or "/git/ref/" in endpoint:
                return lanes.get(endpoint, env)
            self.reads.append(endpoint)
            return spec.status, spec.comment if spec.comment is not None else _comment()

        answer = {"lastEditedAt": spec.edited} if spec.node is ... else spec.node

        def graphql(query: str, what: str, **variables: Any) -> dict[str, Any]:
            _ = (what, variables)
            self.assertEqual(query, policy.COMMENT_EDITED)
            return {"node": answer}

        with (
            mock.patch.object(policy_gh, "_get", side_effect=get),
            mock.patch.object(policy_gh, "_get_pages", side_effect=lanes.get_pages),
            mock.patch.object(policy_gh, "_paginated", side_effect=lanes.paginated),
            mock.patch.object(policy_gh, "_graphql", side_effect=graphql),
        ):
            return policy.cost_decision(
                REPO,
                (spec.pull or PULL)
                | {"body": spec.body, "created_at": created}
                | (
                    {}
                    if spec.head == HEAD
                    else {"head": {"sha": spec.head, "ref": "fix/cost"}}
                ),
                spec.issue,
                permission=lambda _login: spec.permission,
                agent_identity=IDENTITY,
                self_logins=frozenset({"lane-operator"}),
            )

    def test_an_owner_decision_on_the_closing_issue_clears(self) -> None:
        self.assertEqual(self.decide(), LINK)
        self.assertEqual(
            self.reads,
            [
                "repos/owner/repo/issues/comments/7",
                f"repos/owner/repo/git/ref/heads/{BASE}",
                "repos/owner/repo/actions/workflows/pr-review-hosted.yml/runs"
                "?event=pull_request&branch=fix%2Fcost&per_page=100",
                f"repos/owner/repo/compare/{TIP}...{HEAD}",
                "repos/owner/repo/actions/runs/1/jobs?filter=all&per_page=100",
                "repos/owner/repo/check-runs/1/annotations?per_page=100",
                "repos/owner/repo/actions/workflows/pr-review-security-hosted.yml/runs"
                "?event=pull_request&branch=fix%2Fcost&per_page=100",
                "repos/owner/repo/activity?ref=refs%2Fheads%2Ffix%2Fcost"
                "&direction=desc&per_page=100",
            ],
        )
        self.assertFalse(
            any("/compare/main" in r or r.endswith("...main") for r in self.reads)
        )

    def test_a_decision_on_the_pull_request_itself_clears(self) -> None:
        link = "https://github.com/owner/repo/pull/99#issuecomment-7"
        comment = _comment(
            issue_url="https://api.github.com/repos/owner/repo/issues/99",
            body=f"**Decision recorded.** Cost: approve it.{PROOF}",
        )
        self.assertEqual(self.decide(body=link, comment=comment), link)

    def test_an_issue_decision_counts_only_when_it_names_the_pull_request(
        self,
    ) -> None:
        for text in ("for #99.", "(#99)", "#99", "see #99, then"):
            with self.subTest(text):
                comment = _comment(
                    body=f"**Decision recorded.** Cost: ok {text}{PROOF}"
                )
                self.assertEqual(self.decide(comment=comment), LINK)
        for text in (
            "for another change.",
            "for #98.",
            "for #990.",
            "for owner/repo#99.",
            "for x#99.",
            "for pull 99.",
            "for &#99;",
            "for ##99.",
        ):
            with self.subTest(text):
                comment = _comment(
                    body=f"**Decision recorded.** Cost: ok {text}{PROOF}"
                )
                self.assertIsNone(self.decide(comment=comment))

    def test_a_refs_issue_decision_naming_the_pull_request_clears(self) -> None:
        self.assertEqual(self.decide(body=f"Refs: #40\n\n{LINK}\n"), LINK)

    def test_a_decision_on_the_pull_request_needs_no_time_check(self) -> None:
        link = "https://github.com/owner/repo/pull/99#issuecomment-7"
        comment = _comment(
            issue_url="https://api.github.com/repos/owner/repo/issues/99",
            created_at="2026-10-21T09:00:00Z",
        )
        runs = [_run(HEAD, "2026-10-21T08:00:00Z", created="2026-10-21T07:50:00Z")]
        self.assertEqual(self.decide(body=link, comment=comment, runs=runs), link)
        timeless = comment | {"created_at": None}
        self.assertIsNone(self.decide(body=link, comment=timeless))

    def test_a_decision_on_another_issue_does_not_cover_it(self) -> None:
        other = "https://github.com/owner/repo/issues/12#issuecomment-7"
        self.assertIsNone(self.decide(body=other))
        self.assertEqual(self.reads, [])

    def test_a_link_into_another_repository_is_ignored(self) -> None:
        self.assertIsNone(self.decide(body=LINK.replace("owner/repo", "evil/repo")))

    def test_a_comment_that_is_not_on_the_linked_issue_is_refused(self) -> None:
        moved = _comment(issue_url="https://api.github.com/repos/owner/repo/issues/41")
        self.assertIsNone(self.decide(comment=moved))

    def test_each_failing_condition_holds(self) -> None:
        cases = {
            "write, not admin": {"permission": "write"},
            "edited": {"edited": "2026-10-22T10:00:00Z"},
            "unreadable": {"status": 404},
            "no decision line": {"comment": _comment(body="Sounds fine to me.")},
            "quoted decision": {
                "comment": _comment(body="> **Decision recorded.** quoted")
            },
            "posted through an App": {
                "comment": _comment(performed_via_github_app={"slug": "cursor"})
            },
            "a non-admin naming the pull request": {
                "permission": "write",
                "comment": _comment(
                    user={"login": "someone", "type": "User"},
                    body="**Decision recorded.** Cost: approve #99.",
                ),
            },
            "a bot": {
                "comment": _comment(user={"login": "agent-lanes[bot]", "type": "Bot"})
            },
            "the agent identity": {
                "comment": _comment(user={"login": "agent-lanes", "type": "User"})
            },
            "no body link": {"body": "Closes #40"},
            "no cost marker": {
                "comment": _comment(body="**Decision recorded.** Option 2.")
            },
            "a cost marker on the next line": {
                "comment": _comment(body="**Decision recorded.**\nCost: approve it.")
            },
            "a cost marker on a later line": {
                "comment": _comment(
                    body="**Decision recorded.** Option 2.\n\nCost: n/a"
                )
            },
            "a self login": {
                "comment": _comment(user={"login": "lane-operator", "type": "User"})
            },
            "a link inside an HTML comment": {"body": f"Closes #40\n<!-- {LINK} -->\n"},
            "no owner quote": {
                "comment": _comment(body="**Decision recorded.** Cost: ok #99.")
            },
            "a link after an unclosed HTML comment": {
                "body": f"Closes #40\n<!--\n{LINK}\n"
            },
            "a null node": {"node": None},
            "a decision older than the pull request": {
                "comment": _comment(created_at="2026-10-21T09:00:00Z")
            },
            "a decision at the pull request's creation": {
                "comment": _comment(created_at=PR_CREATED)
            },
            "no comment time": {"comment": _comment(created_at=None)},
            "no pull request time": {"created": ""},
            "no lastEditedAt key": {"node": {}},
        }
        for name, change in cases.items():
            with self.subTest(name):
                self.assertIsNone(self.decide(**change))

    def later(self, compares: dict[str, Any], **change: Any) -> str | None:
        return self.decide(runs=[_run(OLD)], compares=compares, **change)

    def test_a_base_merge_after_the_decision_carries(self) -> None:
        self.assertEqual(self.later({OLD: _net(TF), HEAD: _net(TF)}), LINK)
        self.assertIsNone(self.later({OLD: _net(), HEAD: _net(TF)}))

    def test_a_pull_request_commit_after_the_decision_re_holds(self) -> None:
        script = {"filename": "scripts/run.sh", "status": "modified", "patch": "+y"}
        self.assertIsNone(self.later({OLD: _net(TF), HEAD: _net(TF, script)}))
        self.assertEqual(
            self.reads[-3:],
            [
                f"repos/owner/repo/compare/{TIP}...{OLD}",
                f"repos/owner/repo/compare/{TIP}...{HEAD}",
                f"repos/owner/repo/compare/{MAIN}...{TIP}",
            ],
        )

    def test_a_base_merge_with_the_same_net_change_carries_in_any_file_order(
        self,
    ) -> None:
        doc = {"filename": "docs/a.md", "status": "added", "patch": "+a"}
        self.assertEqual(self.later({OLD: _net(TF, doc), HEAD: _net(doc, TF)}), LINK)
        self.assertIsNone(self.later({OLD: _net(TF, doc), HEAD: _net(TF)}))

    def test_a_rebase_or_a_commit_of_its_own_with_the_same_net_change_re_holds(
        self,
    ) -> None:
        rewritten = "6" * 40
        for name, commits in {
            "a rebase": [
                {"sha": rewritten, "parents": [{"sha": MAIN}]},
                {"sha": HEAD, "parents": [{"sha": rewritten}]},
            ],
            "a commit of its own": [
                {"sha": OLD, "parents": [{"sha": MAIN}]},
                {"sha": HEAD, "parents": [{"sha": OLD}]},
            ],
        }.items():
            with self.subTest(name):
                head = _net(TF) | {"commits": commits, "total_commits": 2}
                self.assertIsNone(self.later({OLD: _net(TF), HEAD: head}))

    def test_a_conflict_resolution_that_changes_the_net_change_re_holds(
        self,
    ) -> None:
        for name, changed in {
            "an edited patch": TF | {"patch": "@@ -1 +1 @@\n-a\n+c"},
            "a rename": TF | {"status": "renamed", "previous_filename": "old.tf"},
            "a status": TF | {"status": "added"},
        }.items():
            with self.subTest(name):
                self.assertIsNone(self.later({OLD: _net(TF), HEAD: _net(changed)}))

    def test_a_compare_of_300_files_or_a_file_with_no_patch_does_not_carry(
        self,
    ) -> None:
        def many(n: int) -> dict[str, Any]:
            return _net(
                *(
                    {"filename": f"f{i}", "status": "added", "patch": "+x"}
                    for i in range(n)
                )
            )

        self.assertEqual(self.later({OLD: many(299), HEAD: many(299)}), LINK)
        self.assertIsNone(self.later({OLD: many(300), HEAD: many(300)}))
        binary = {"filename": "a.png", "status": "modified"}
        self.assertIsNone(self.later({OLD: _net(binary), HEAD: _net(binary)}))

    def test_a_base_merge_over_a_range_past_250_commits_carries_read_in_pages(
        self,
    ) -> None:
        branch = [
            {
                "sha": f"{n:040x}",
                "parents": [{"sha": f"{n - 1:040x}" if n > 1 else MAIN}],
            }
            for n in range(1, 259)
        ]
        branch.append({"sha": OLD, "parents": [{"sha": branch[-1]["sha"]}]})
        then = _net(TF) | {"commits": branch, "total_commits": 259}
        merge = {"sha": HEAD, "parents": [{"sha": OLD}, {"sha": MAIN}]}
        now = _net(TF) | {"commits": [*branch, merge], "total_commits": 260}
        self.assertEqual(self.later({OLD: then, HEAD: now}), LINK)
        self.assertEqual(
            [
                r
                for r in self.reads
                if r.startswith(f"repos/owner/repo/compare/{TIP}...{HEAD}")
            ],
            [f"repos/owner/repo/compare/{TIP}...{HEAD}"]
            + [
                f"repos/owner/repo/compare/{TIP}...{HEAD}?per_page=100&page={page}"
                for page in (1, 2, 3)
            ],
        )
        cut = now | {"total_commits": 261}
        self.assertIsNone(self.later({OLD: then, HEAD: cut}), "a page cut short")
        self.assertIsNone(
            self.later({OLD: then, HEAD: now}, unreadable=f"compare {HEAD} page 2"),
            "a page that does not read",
        )

    def test_a_failed_read_does_not_carry(self) -> None:
        same = {OLD: _net(TF), HEAD: _net(TF)}
        self.assertIsNone(self.later(same, unreadable=f"compare {HEAD}"))
        for label in (
            "pr-review-hosted.yml runs",
            "pr-review-security-hosted.yml runs",
            "run 1 jobs",
            "job 1 annotations",
            f"compare {OLD}",
        ):
            with self.subTest(label):
                self.assertIsNone(self.later(same, unreadable=label))
        self.assertIsNone(self.later({OLD: _net(TF), HEAD: {"status": "diverged"}}))

    def test_the_decided_head_is_the_newest_cost_notice_before_the_decision(
        self,
    ) -> None:
        added = {"filename": "b.tf", "status": "added", "patch": "+b"}
        changed = {OLD: _net(TF), HEAD: _net(TF, added)}
        older_head = [
            _run(HEAD, "2026-10-22T10:40:00Z"),
            _run(OLD, "2026-10-22T11:30:00Z"),
        ]
        self.assertIsNone(self.decide(runs=older_head, compares=changed))
        late = "2026-10-22T11:30:00Z"
        for name, extra in {
            "a later notice at the head": _run(HEAD, late),
            "from the security lane": _run(
                HEAD, late, lane="pr-review-security-hosted.yml"
            ),
            "with cost among its criteria": _run(
                HEAD, late, criteria="cost,trust-gate"
            ),
            "from a status job under its caller before the rename": _run(
                HEAD, late, job="pr-review / review-status"
            ),
            "from a status job named as pr-review.yml names it": _run(
                HEAD, late, job="pr-review / claude-review-status"
            ),
            "from a status job named as pr-review-security.yml names it": _run(
                HEAD,
                late,
                lane="pr-review-security-hosted.yml",
                job="pr-review-security / security-review",
            ),
        }.items():
            with self.subTest(name):
                self.assertEqual(
                    self.decide(runs=[_run(OLD), extra], compares=changed), LINK
                )
        for name, extra in {
            "a job done after it": _run(HEAD, "2026-10-22T12:30:00Z"),
            "a run started after it": _run(HEAD, late, created="2026-10-22T12:10:00Z"),
            "a job other than the status job": _run(
                HEAD, late, job="PR Review / review-key"
            ),
            "the other lane's status job name": _run(
                HEAD, late, job=CHECKS["pr-review-security-hosted.yml"]
            ),
            "the other lane's pr-review-security.yml status job name": _run(
                HEAD, late, job="pr-review-security / security-review"
            ),
            "the status job's name under another caller job": _run(
                HEAD, late, job="other / review-status"
            ),
            "a notice naming another head than its run's": _run(OLD, late, notice=HEAD),
            "a notice without cost": _run(HEAD, late, criteria="trust-gate"),
            "a run whose head is in another repository": _run(
                HEAD, late, repo="fork/repo"
            ),
            "a run with no head repository": _run(HEAD, late, repo=None),
            "two heads at the newest time": _run(
                HEAD, lane="pr-review-security-hosted.yml"
            ),
        }.items():
            with self.subTest(name):
                self.assertIsNone(
                    self.decide(runs=[_run(OLD), extra], compares=changed)
                )
        self.decide(
            runs=[
                _run(HEAD),
                _run(OLD, "2026-10-22T12:30:00Z", created="2026-10-22T12:10:00Z"),
            ]
        )
        self.assertNotIn(
            "repos/owner/repo/actions/runs/2/jobs?filter=all&per_page=100", self.reads
        )

    def test_a_lane_run_on_a_head_it_cannot_vet_decides_nothing(self) -> None:
        for name, answer in {
            "the code lane's workflow": _net(
                TF, {"filename": ".github/workflows/pr-review-hosted.yml"}
            ),
            "the security lane's workflow": _net(
                {"filename": ".github/workflows/pr-review-security-hosted.yml"}
            ),
            "300 files": _net(*({"filename": f"f{i}"} for i in range(300))),
            "no file list": {"status": "diverged"},
        }.items():
            with self.subTest(name):
                self.assertIsNone(self.decide(compares={HEAD: answer}))
                runs = [_run(OLD, "2026-10-22T10:40:00Z"), _run(HEAD)]
                self.assertIsNone(self.decide(runs=runs, compares={OLD: answer}))

    def test_a_head_pushed_since_the_decided_head_with_no_run_of_every_lane_keeps_the_hold(
        self,
    ) -> None:
        new = "1" * 40
        same = {OLD: _net(TF), HEAD: _net(TF)}

        def plain(sha: str, lane: str) -> dict[str, Any]:
            return _run(
                sha,
                "2026-10-22T11:20:00Z",
                criteria="trust-gate",
                lane=lane,
                created="2026-10-22T11:12:00Z",
            )

        def history(*moves: dict[str, Any]) -> list[dict[str, Any]]:
            return _newest_first([_push(OLD, "2026-10-22T10:25:00Z"), *moves])

        def carried(
            runs: list[dict[str, Any]], activity: Any, **change: Any
        ) -> str | None:
            return self.decide(
                runs=[_run(OLD), *runs], compares=same, activity=activity, **change
            )

        both = [
            plain(new, "pr-review-hosted.yml"),
            plain(new, "pr-review-security-hosted.yml"),
        ]
        pushed = history(_push(new, "2026-10-22T11:10:00Z"))
        self.assertEqual(carried(both, pushed), LINK)
        self.assertEqual(carried([], history(_push(new, "2026-10-22T12:10:00Z"))), LINK)
        for name, runs in {
            "both lanes' runs deleted": [],
            "the code lane's run deleted": [
                plain(new, "pr-review-security-hosted.yml")
            ],
            "the security lane's run deleted": [plain(new, "pr-review-hosted.yml")],
            "a run started only after the decision": [
                r | {"created": "2026-10-22T12:05:00Z"} for r in both
            ],
            "a run whose head is in another repository": [
                r | {"repo": "fork/repo"} for r in both
            ],
        }.items():
            with self.subTest(name):
                self.assertIsNone(carried(runs, pushed))
                self.assertTrue(any("/activity?" in r for r in self.reads))
        back = history(
            _push(new, "2026-10-22T11:10:00Z"), _push(OLD, "2026-10-22T12:30:00Z")
        )
        self.assertIsNone(carried([], back, head=OLD))
        self.assertIsNone(carried(both, [_push(new, "2026-10-22T11:10:00Z")]))
        self.assertIsNone(carried(both, [_push(OLD, "2026-10-22T12:30:00Z")]))
        self.assertIsNone(carried(both, pushed, unreadable="activity"))
        self.assertIsNone(carried(both, {"message": "Not Found"}))

    def test_the_push_history_is_read_past_its_first_page(self) -> None:
        new = "1" * 40
        same = {OLD: _net(TF), HEAD: _net(TF)}

        def carried(activity: Any, **change: Any) -> str | None:
            return self.decide(
                runs=[_run(OLD)], compares=same, activity=activity, **change
            )

        after = [
            _push(new, f"2026-10-22T12:{10 + i // 60:02d}:{i % 60:02d}Z")
            for i in range(149)
        ]
        long = _newest_first([*after, _push(OLD, "2026-10-22T10:25:00Z")])
        self.assertEqual(len(long), 150)
        self.assertEqual(carried(long), LINK)
        gap = _newest_first(
            [
                *after[:118],
                _push(new, "2026-10-22T11:10:00Z"),
                _push(OLD, "2026-10-22T10:25:00Z"),
            ]
        )
        self.assertEqual(gap[118]["timestamp"], "2026-10-22T11:10:00Z")
        self.assertIsNone(carried(gap))
        self.assertIsNone(carried(long, unreadable="activity"))

    def test_branch_activity_joins_the_pages_and_fails_closed(self) -> None:
        def full(start: int = 0) -> list[dict[str, Any]]:
            return [{"id": start + i} for i in range(100)]

        self.assertEqual(
            policy.branch_activity([full(), [{"id": 100}]]), [*full(), {"id": 100}]
        )
        for pages in ([full()], [full(), full(100)]):
            with self.assertRaisesRegex(
                policy.PolicyReadError, "full page with no next link"
            ):
                policy.branch_activity(pages)
        self.assertIsNone(policy.branch_activity([full(), {"message": "Not Found"}]))
        self.assertIsNone(policy.branch_activity([full(), None]))
        self.assertIsNone(policy.branch_activity([]))
        self.assertIsNone(policy.branch_activity(None))
        twenty = [full(i * 100) for i in range(19)] + [[{"id": 1900}]]
        self.assertEqual(len(policy.branch_activity(twenty)), 1901)
        with self.assertRaisesRegex(policy.PolicyReadError, "runs past 20 pages"):
            policy.branch_activity([full(i * 100) for i in range(20)] + [[]])

    ENDPOINT = "repos/o/r/activity?ref=refs%2Fheads%2Fb&direction=desc&per_page=100"

    def pages(self, bodies: list[Any], cursors: list[str | None]) -> tuple[Any, Any]:
        """`_get_pages` over gh answers stubbed at the one gh seam: page n
        answers `bodies[n]` (a status int fails it) with a Link rel="next"
        naming `after=cursors[n]` (None: no link); `?after=c` reads the page
        after the one whose cursor is c. Returns the result and the reads."""
        reads: list[str] = []

        def send(args: list[str], **_: Any) -> tuple[Any, dict[str, str]]:
            reads.append(args[1])
            assert len(reads) <= len(bodies), "read past the stubbed pages"
            after = args[1].partition("&after=")[2]
            n = cursors.index(after) + 1 if after else 0
            body, cursor = bodies[n], cursors[n]
            if isinstance(body, int):
                return subprocess.CompletedProcess(
                    args, 1, "", f"gh: Server Error (HTTP {body})"
                ), {}
            link = (
                {}
                if cursor is None
                else {
                    "link": "<https://api.github.com/repositories/1/activity?ref="
                    f'refs%2Fheads%2Fb&per_page=100&after={cursor}>; rel="next"'
                }
            )
            return subprocess.CompletedProcess(args, 0, body, ""), link

        with mock.patch.object(gh_transport, "_send", side_effect=send):
            try:
                result: Any = policy._get_pages(self.ENDPOINT)
            except policy.PolicyReadError as exc:
                result = exc
        return result, reads

    @staticmethod
    def page(start: int, size: int = 100) -> str:
        return str([{"id": start + i} for i in range(size)]).replace("'", '"')

    def test_get_pages_follows_each_cursor_to_a_short_page(self) -> None:
        bodies = [self.page(0), self.page(100), self.page(200, 3)]
        result, reads = self.pages(bodies, ["Y3Vy+MQ==", "c2", None])
        self.assertEqual(result[0], 200)
        self.assertEqual([len(page) for page in result[1]], [100, 100, 3])
        self.assertEqual(
            reads,
            [
                self.ENDPOINT,
                f"{self.ENDPOINT}&after=Y3Vy+MQ==",
                f"{self.ENDPOINT}&after=c2",
            ],
        )

    def test_get_pages_stops_at_twenty_reads_on_a_longer_history(self) -> None:
        bodies = [self.page(i * 100) for i in range(25)]
        result, reads = self.pages(bodies, [f"c{i}" for i in range(25)])
        self.assertIsInstance(result, policy.PolicyReadError)
        self.assertIn("runs past 20 pages", str(result))
        self.assertEqual(len(reads), 20)

    def test_get_pages_refuses_a_repeated_or_missing_cursor(self) -> None:
        for cursors, message in (
            (["c0", "c0", "c0"], "names no new page"),
            (["c0", None, None], "full page with no next link"),
        ):
            with self.subTest(cursors=cursors):
                bodies = [self.page(0), self.page(100), self.page(200)]
                result, reads = self.pages(bodies, cursors)
                self.assertIsInstance(result, policy.PolicyReadError)
                self.assertIn(message, str(result))
                self.assertEqual(len(reads), 2)

    def test_get_pages_fails_on_a_later_page_and_stops_on_one_that_is_no_list(
        self,
    ) -> None:
        bodies = [self.page(0), self.page(100), 502, self.page(300)]
        result, reads = self.pages(bodies, ["c0", "c1", "c2", None])
        self.assertEqual(result, (502, None))
        self.assertEqual(len(reads), 3)
        bodies = [self.page(0), '{"message": "Not Found"}', self.page(200)]
        result, reads = self.pages(bodies, ["c0", "c1", None])
        self.assertEqual(result[0], 200)
        self.assertIsNone(policy.branch_activity(result[1]))
        self.assertEqual(len(reads), 2)

    def test_unran_head_names_the_first_head_pushed_since_with_no_run_of_every_lane(
        self,
    ) -> None:
        new = "1" * 40
        at = "2026-10-22T12:00:00Z"
        gone = _push("0" * 40, "2026-10-22T11:05:00Z") | {
            "activity_type": "branch_deletion"
        }
        moves = [
            _push(new, "2026-10-22T11:10:00Z"),
            gone,
            _push(OLD, "2026-10-22T10:25:00Z"),
        ]
        self.assertIsNone(policy.unran_head(moves, [[OLD, new], [new]], OLD, at))
        self.assertIn(new, policy.unran_head(moves, [[OLD], [new]], OLD, at) or "")
        self.assertIn(
            "every review lane", policy.unran_head(moves, [[OLD, new]], OLD, at) or ""
        )
        self.assertIn(
            "every review lane", policy.unran_head(moves, None, OLD, at) or ""
        )
        self.assertIn(
            "no push of", policy.unran_head(moves, [[new], [new]], HEAD, at) or ""
        )
        self.assertIn(
            "no push of",
            policy.unran_head(moves, [[new], [new]], OLD, "not a time") or "",
        )
        odd = [{"after": new, "timestamp": "soon"}, *moves]
        self.assertIn(
            "unreadable", policy.unran_head(odd, [[new], [new]], OLD, at) or ""
        )
        self.assertIn("unreadable", policy.unran_head("nope", [[], []], OLD, at) or "")
        again = [_push(OLD, "2026-10-22T11:30:00Z"), *moves]
        self.assertIsNone(policy.unran_head(again, [[OLD], [OLD]], OLD, at))

    def test_the_lane_reads_take_the_actions_token_when_set(self) -> None:
        with mock.patch.dict(os.environ, {policy.ACTIONS_TOKEN_ENV: "job"}):
            self.assertEqual(self.decide(), LINK)
        self.assertEqual(self.lanes.envs, [{"GH_TOKEN": "job"}] * 5)
        with mock.patch.dict(os.environ, {policy.ACTIONS_TOKEN_ENV: ""}):
            self.assertEqual(self.decide(), LINK)
        self.assertEqual(self.lanes.envs, [None] * 5)

    def test_the_decided_head_is_never_read_from_a_comment(self) -> None:
        self.decide()
        self.assertFalse(any("/issues/99/comments" in r for r in self.reads))

    def test_with_no_notice_before_the_decision_nothing_carries(self) -> None:
        link = "https://github.com/owner/repo/pull/99#issuecomment-7"
        own = _comment(issue_url="https://api.github.com/repos/owner/repo/issues/99")
        for body, comment in ((link, own), (LINK, None)):
            with self.subTest(body):
                self.assertIsNone(self.decide(body=body, comment=comment, runs=[]))
                self.assertFalse(any("/compare/" in r for r in self.reads))

    def test_at_the_decided_head_it_carries_with_no_net_change_compare(self) -> None:
        self.assertEqual(self.decide(), LINK)
        self.assertEqual(
            [r for r in self.reads if "/compare/" in r],
            [f"repos/owner/repo/compare/{TIP}...{HEAD}"],
        )
        self.assertIsNone(self.decide(pull=PULL | {"base": {"ref": "-unusable"}}))

    def test_a_duplicate_filename_a_pure_rename_or_an_unusable_base_does_not_carry(
        self,
    ) -> None:
        self.assertIsNone(self.later({OLD: _net(TF, TF), HEAD: _net(TF, TF)}))
        moved = {"filename": "b.tf", "status": "renamed", "previous_filename": "a.tf"}
        self.assertIsNone(self.later({OLD: _net(moved), HEAD: _net(moved)}))
        same = {OLD: _net(TF), HEAD: _net(TF)}
        for base in ("-main", "a..b", "a b", "", "x" * 256, None):
            with self.subTest(base):
                pull = PULL | {"base": {"ref": base}}
                self.assertIsNone(self.later(same, pull=pull))
                self.assertFalse(any("/compare/" in r for r in self.reads))
        pull = PULL | {"base": {"ref": "release/2.x"}}
        self.assertEqual(self.later(same, pull=pull), LINK)
        self.assertIn("repos/owner/repo/git/ref/heads/release/2.x", self.reads)
        self.assertIn(f"repos/owner/repo/compare/{TIP}...{OLD}", self.reads)
        self.assertIn(f"repos/owner/repo/compare/{TIP}...{HEAD}", self.reads)
        self.assertIsNone(self.later(same, unreadable="ref"))

    def test_the_decision_is_the_newest_on_the_pull_request_else_the_issue(
        self,
    ) -> None:
        def on_pull(n: int) -> str:
            return f"https://github.com/owner/repo/pull/99#issuecomment-{n}"

        rows = {
            "7": _comment(created_at="2026-10-22T12:00:00Z"),
            "8": _comment(
                issue_url="https://api.github.com/repos/owner/repo/issues/99",
                created_at="2026-10-22T11:00:00Z",
            ),
            "9": _comment(
                issue_url="https://api.github.com/repos/owner/repo/issues/99",
                created_at="2026-10-22T11:30:00Z",
            ),
        }
        changed = {
            OLD: _net(TF),
            HEAD: _net(TF, {"filename": "b.tf", "status": "added", "patch": "+b"}),
        }

        def pick(body: str, runs: list[dict[str, Any]]) -> str | None:
            lanes = Lanes(runs, changed)

            def get(endpoint: str, env: Any = None) -> tuple[int | None, Any]:
                if any(k in endpoint for k in ("/compare/", "/git/ref/")):
                    return lanes.get(endpoint, env)
                return 200, rows[endpoint.rsplit("/", 1)[1]]

            with (
                mock.patch.object(policy_gh, "_get", side_effect=get),
                mock.patch.object(policy_gh, "_get_pages", side_effect=lanes.get_pages),
                mock.patch.object(policy_gh, "_paginated", side_effect=lanes.paginated),
                mock.patch.object(
                    policy_gh, "_graphql", return_value={"node": {"lastEditedAt": None}}
                ),
            ):
                return policy.cost_decision(
                    REPO,
                    PULL | {"body": body},
                    40,
                    permission=lambda _login: "admin",
                    agent_identity=IDENTITY,
                )

        every = f"Closes #40\n{LINK}\n{on_pull(8)}\n{on_pull(9)}"
        self.assertEqual(pick(every, [_run(HEAD, "2026-10-22T11:15:00Z")]), on_pull(9))
        older_head = [
            _run(HEAD, "2026-10-22T10:00:00Z", created="2026-10-22T09:50:00Z"),
            _run(OLD, "2026-10-22T11:15:00Z"),
        ]
        self.assertIsNone(pick(every, older_head))
        self.assertEqual(pick(f"Closes #40\n{LINK}", [_run(HEAD)]), LINK)
        rows["9"] = rows["9"] | {"body": "**Decision recorded.** Cost: approve it."}
        self.assertIsNone(
            pick(
                f"Closes #40\n{LINK}\n{on_pull(9)}",
                [_run(HEAD, "2026-10-22T11:15:00Z")],
            )
        )
        self.assertEqual(pick(f"Closes #40\n{LINK}", [_run(HEAD)]), LINK)

    def test_a_failed_permission_read_clears_nothing(self) -> None:
        def refuse(login: str) -> str:
            _ = login
            raise policy.PolicyReadError("permission unreadable")

        with (
            mock.patch.object(policy_gh, "_get", return_value=(200, _comment())),
            mock.patch.object(policy_gh, "_graphql") as graphql,
        ):
            decision = policy.cost_decision(
                REPO,
                PULL | {"body": LINK},
                40,
                permission=refuse,
                agent_identity=IDENTITY,
                self_logins=frozenset({"lane-operator"}),
            )
        self.assertIsNone(decision)
        graphql.assert_not_called()

    def test_merge_holds_eval_policy_read_error_fails_closed(self) -> None:
        real_eval = merge_holds_cli.merge_holds_eval
        for failing_op in (
            "decision-links",
            "decision-comment-shape",
            "pick-decision",
            "decision-gaps",
        ):
            seen: list[str] = []

            def fail_on(
                op: str,
                payload: Any,
                target: str = failing_op,
                ops: list[str] = seen,
            ) -> Any:
                ops.append(op)
                if op == target:
                    raise policy.PolicyReadError(f"{op} failed")
                return real_eval(op, payload)

            with (
                self.subTest(failing_op=failing_op),
                mock.patch.object(
                    merge_holds_cli, "merge_holds_eval", side_effect=fail_on
                ),
                mock.patch.object(policy_gh, "_get", return_value=(200, _comment())),
                mock.patch.object(
                    policy_gh, "_graphql", return_value={"node": {"lastEditedAt": None}}
                ),
            ):
                decision = policy.cost_decision(
                    REPO,
                    PULL | {"body": LINK},
                    40,
                    permission=lambda _login: "admin",
                    agent_identity=IDENTITY,
                )
                self.assertIsNone(decision)
                self.assertIn(failing_op, seen)


class PulumiDirs(unittest.TestCase):
    PR: ClassVar[dict[str, Any]] = {"base": {"sha": "a" * 40}}

    def test_each_directory_holding_a_pulumi_yaml(self) -> None:
        tree = {
            "Pulumi.yaml": "100644",
            "infra/x/pulumi.YAML": "100644",
            "stack/Pulumi.yml": "100644",
            "web/Pulumi.json": "100644",
            "a.md": "100644",
            "b/Pulumi.prod.yml": "100644",
        }
        with mock.patch.object(policy_files, "_tree_modes", return_value=tree):
            self.assertEqual(
                policy.pulumi_dirs_at(REPO, self.PR), ("", "infra/x", "stack", "web")
            )

    def test_an_unlisted_tree_is_unknown(self) -> None:
        with mock.patch.object(policy_files, "_tree_modes", return_value=None):
            self.assertIsNone(policy.pulumi_dirs_at(REPO, self.PR))
        self.assertIsNone(policy.pulumi_dirs_at(REPO, {"base": {}}))


if __name__ == "__main__":
    unittest.main()
