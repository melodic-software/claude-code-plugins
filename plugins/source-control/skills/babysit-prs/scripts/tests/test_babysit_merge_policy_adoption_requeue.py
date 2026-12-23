# test-scope: plugins/source-control/lib/parse-concern-value.sh
"""Owner PR merge-queue requeues, adoption settings, and foreign/reviewed paths tests."""

from __future__ import annotations

import dataclasses
import json
import pathlib
import sys
import unittest
from typing import Any, ClassVar
from unittest import mock

_TESTS_DIR = str(pathlib.Path(__file__).resolve().parent)
_SCRIPTS_DIR = str(pathlib.Path(__file__).resolve().parent.parent)
for _path in (_SCRIPTS_DIR, _TESTS_DIR):
    if _path not in sys.path:
        sys.path.insert(0, _path)

import babysit_merge_policy_fixtures as fixtures  # noqa: E402

fixtures.clear_git_env()

import babysit_merge_policy as policy  # noqa: E402
import babysit_merge_policy_files as policy_files  # noqa: E402
import babysit_merge_policy_gh as policy_gh  # noqa: E402
from babysit_merge_policy_fixtures import (  # noqa: E402
    FRESH,
    HEAD,
    IDENTITY,
    NOW_ISH,
    OPTED_IN,
    OWNER_ID,
    OWNER_LOGIN,
    PIPELINE,
    REMOVED,
    REPO,
    SEEN,
    SHA,
    STANDARDS_HEAD,
    STANDARDS_REPO,
    STANDARDS_SHA,
    TEAM_YAML,
    GhFake,
    config_fake,
    file_payload,
    owner_pr,
    standards_cleared,
)

FLOOR_ROWS = policy.floor_paths_in(
    (
        pathlib.Path(__file__).resolve().parents[6]
        / "docs/conventions/pr-pipeline.yaml"
    ).read_text(encoding="utf-8")
)


REPO_FLOOR = policy.floor_for(FLOOR_ROWS)


class AdoptRequeuedOwnerPullRequests(fixtures.AdoptOwnerMixin, unittest.TestCase):
    """Merge-queue ejection requeues and adoption trusted-actors settings."""

    def ejected(self, **changes: Any) -> dict[str, Any]:
        enqueue = {
            "__typename": "AddedToMergeQueueEvent",
            "createdAt": FRESH,
            "actor": {"__typename": "User", "databaseId": OWNER_ID},
            "enqueuer": {"databaseId": OWNER_ID},
        }
        enqueue.update(changes.pop("enqueue", {}))
        return {"enqueue": enqueue, "removedAt": REMOVED, "requeued": False, **changes}

    def requeued(self, ejected: Any, **kwargs: Any) -> bool:
        args: dict[str, Any] = {
            "human_ids": (OWNER_ID,),
            "head_last_seen": lambda: SEEN,
            "queued_at_head": lambda: False,
            "quiet_since": lambda _when: True,
        }
        args.update(kwargs)
        return policy.requeued_by_person(ejected, **args)

    def test_a_persons_ejected_enqueue_at_this_head_requeues(self) -> None:
        self.assertTrue(self.requeued(self.ejected()))
        retry = self.ejected(requeued=True)
        self.assertTrue(self.requeued(retry, queued_at_head=lambda: True))
        self.assertFalse(self.requeued(retry))

    def test_only_a_trusted_persons_enqueue_requeues(self) -> None:
        app = {"__typename": "Bot", "databaseId": 337595936}
        for label, enqueue, humans in (
            ("an App actor", {"actor": app}, (OWNER_ID,)),
            (
                "an App enqueuer typed User",
                {"enqueuer": {"login": "agent-lanes[bot]", "databaseId": 337595936}},
                (OWNER_ID,),
            ),
            ("a null enqueuer", {"enqueuer": None}, (OWNER_ID,)),
            ("a null actor", {"actor": None}, (OWNER_ID,)),
            (
                "a person not on the list",
                {
                    "actor": {"__typename": "User", "databaseId": 77},
                    "enqueuer": {"databaseId": 77},
                },
                (OWNER_ID,),
            ),
            ("a login and no id", {"enqueuer": {"login": OWNER_LOGIN}}, (OWNER_ID,)),
            ("no people on the list", {}, ()),
        ):
            with self.subTest(label):
                ejected = self.ejected(enqueue=enqueue)
                self.assertFalse(self.requeued(ejected, human_ids=humans))

    def test_a_head_pushed_after_the_enqueue_does_not_requeue(self) -> None:
        self.assertFalse(self.requeued(self.ejected(), head_last_seen=lambda: NOW_ISH))
        self.assertTrue(self.requeued(self.ejected(), head_last_seen=lambda: FRESH))

        def unreadable() -> str:
            raise policy.PolicyReadError("502")

        self.assertFalse(self.requeued(self.ejected(), head_last_seen=unreadable))
        self.assertFalse(self.requeued(self.ejected(enqueue={"createdAt": None})))

    def test_a_word_after_the_removal_stops_the_requeue(self) -> None:
        seen: list[Any] = []

        def quiet(when: Any) -> bool:
            seen.append(when)
            return False

        self.assertFalse(self.requeued(self.ejected(), quiet_since=quiet))
        self.assertEqual(seen, [policy._time(FRESH)])

        def unreadable(_when: Any) -> bool:
            raise policy.PolicyReadError("502")

        self.assertFalse(self.requeued(self.ejected(), quiet_since=unreadable))
        for removed in (None, "", "2026-10-11T13:30:00"):
            with self.subTest(removed=removed):
                self.assertFalse(self.requeued(self.ejected(removedAt=removed)))

    def discussion_fake(self, **surfaces: list[dict[str, Any]]) -> GhFake:
        gh = GhFake().install(self)
        for kind in ("issues/7/comments", "pulls/7/reviews", "pulls/7/comments"):
            key = kind.replace("/", "_")
            gh.rest[f"repos/{REPO}/{kind}?per_page=100"] = surfaces.get(key, [])
        return gh

    def test_only_a_persons_word_after_the_removal_breaks_the_quiet(self) -> None:
        removed = policy._time(REMOVED)
        person = {"login": OWNER_LOGIN, "type": "User"}
        lanes = {"login": IDENTITY, "type": "Bot"}
        review_bot = {"login": "claude[bot]", "type": "Bot"}
        before, after = "2026-10-11T13:00:00Z", "2026-10-11T14:00:00Z"
        for label, surfaces, quiet in (
            ("nothing said", {}, True),
            (
                "a person before the removal",
                {
                    "issues_7_comments": [
                        {"user": person, "created_at": before, "updated_at": before}
                    ]
                },
                True,
            ),
            (
                "a person asking to wait after it",
                {
                    "issues_7_comments": [
                        {"user": person, "created_at": after, "updated_at": after}
                    ]
                },
                False,
            ),
            (
                "an earlier comment edited after it",
                {
                    "issues_7_comments": [
                        {"user": person, "created_at": before, "updated_at": after}
                    ]
                },
                False,
            ),
            (
                "a person's review after it",
                {"pulls_7_reviews": [{"user": person, "submitted_at": after}]},
                False,
            ),
            (
                "a person's inline comment after it",
                {
                    "pulls_7_comments": [
                        {"user": person, "created_at": after, "updated_at": after}
                    ]
                },
                False,
            ),
            (
                "the lane identity after it",
                {
                    "issues_7_comments": [
                        {"user": lanes, "created_at": after, "updated_at": after}
                    ]
                },
                True,
            ),
            (
                "a review bot after it",
                {"pulls_7_reviews": [{"user": review_bot, "submitted_at": after}]},
                True,
            ),
            (
                "a person's item with no time",
                {"issues_7_comments": [{"user": person}]},
                False,
            ),
        ):
            with self.subTest(label):
                self.discussion_fake(**surfaces)
                self.assertIs(
                    policy._quiet_since("owner", "repo", 7, IDENTITY, removed), quiet
                )

    def test_an_unreadable_discussion_is_not_quiet(self) -> None:
        gh = self.discussion_fake()
        gh.rest[f"repos/{REPO}/pulls/7/comments?per_page=100"] = 502
        with self.assertRaises(policy.PolicyReadError):
            policy._quiet_since("owner", "repo", 7, IDENTITY, policy._time(REMOVED))

    def suites(self, *suites: dict[str, Any], total: int | None = None) -> GhFake:
        gh = GhFake().install(self)
        gh.rest[self.SUITES] = {
            "total_count": len(suites) if total is None else total,
            "check_suites": list(suites),
        }
        return gh

    def test_the_head_is_last_seen_at_its_newest_check_suite_here(self) -> None:
        pr = owner_pr(head={"sha": HEAD, "ref": "feat/x"})
        mine = {"head_branch": "feat/x", "created_at": "2026-10-11T12:40:00Z"}
        later = {"head_branch": "feat/x", "created_at": "2026-10-11T12:55:00Z"}
        elsewhere = {"head_branch": "other", "created_at": "2026-10-11T09:00:00Z"}
        self.suites(mine, later, elsewhere)
        self.assertEqual(
            policy._head_last_seen("owner", "repo", pr), "2026-10-11T12:55:00Z"
        )
        for label, gh_setup in (
            ("no suite on its branch", lambda: self.suites(elsewhere)),
            ("more suites than one page", lambda: self.suites(mine, total=101)),
            (
                "an unreadable listing",
                lambda: self.suites().rest.update({self.SUITES: 502}),
            ),
        ):
            with self.subTest(label):
                gh_setup()
                with self.assertRaises(policy.PolicyReadError):
                    policy._head_last_seen("owner", "repo", pr)

    def test_no_ejected_enqueue_does_not_requeue(self) -> None:
        for ejected in (None, {}, [], {"enqueue": None, "requeued": False}):
            with self.subTest(ejected=ejected):
                self.assertFalse(self.requeued(ejected))
        self.assertFalse(self.requeued(self.ejected(requeued=None)))

    def test_an_unreadable_queue_reads_no_ejected_enqueue(self) -> None:
        import babysit_merge

        for queue, expected in (
            ({"readError": "502", "ejectedEnqueue": self.ejected()}, None),
            ({"readError": None, "ejectedEnqueue": self.ejected()}, self.ejected()),
        ):
            with self.subTest(queue=queue["readError"]):
                with mock.patch.object(
                    babysit_merge, "read_merge_queue", return_value=queue
                ) as read:
                    self.assertEqual(policy.ejected_enqueue(REPO, 7), expected)
                read.assert_called_once_with(REPO, 7)

    def requeue_fake(self, comments: list[dict[str, Any]] | None = None) -> GhFake:
        gh = self.owner_fake(committed=FRESH)
        gh.rest[self.SUITES] = {
            "total_count": 1,
            "check_suites": [{"head_branch": "feat/x", "created_at": SEEN}],
        }
        gh.rest[f"repos/{REPO}/issues/7/comments?per_page=100"] = comments or []
        gh.rest[f"repos/{REPO}/pulls/7/reviews?per_page=100"] = []
        gh.rest[f"repos/{REPO}/pulls/7/comments?per_page=100"] = []
        return gh

    def test_a_fresh_owner_pr_a_person_enqueued_is_adopted(self) -> None:
        self.requeue_fake()
        pr = owner_pr(created_at=FRESH, head={"sha": HEAD, "ref": "feat/x"})
        result = self.eligibility(
            pr, adoption_human_ids=(OWNER_ID,), ejected_enqueue=self.ejected
        )
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(result.adoption, policy.REQUEUE_ADOPTION)
        self.assertTrue(result.body_is_intent)
        for label, kwargs, reason in (
            ("not ejected", {"ejected_enqueue": lambda: None}, "updated-fresh"),
            ("no people", {"adoption_human_ids": ()}, "updated-fresh"),
        ):
            with self.subTest(label):
                args = {
                    "adoption_human_ids": (OWNER_ID,),
                    "ejected_enqueue": self.ejected,
                    **kwargs,
                }
                result = self.eligibility(pr, **args)
                self.assertEqual(result.reason, f"not-adopted:{reason}")
                self.assertIsNone(result.adoption)

    def test_a_wait_comment_after_the_removal_keeps_the_idle_rule(self) -> None:
        wait = {
            "user": {"login": OWNER_LOGIN, "type": "User"},
            "body": "hold on, looking at the flake",
            "created_at": "2026-10-11T14:00:00Z",
            "updated_at": "2026-10-11T14:00:00Z",
        }
        self.requeue_fake(comments=[wait])
        pr = owner_pr(created_at=FRESH, head={"sha": HEAD, "ref": "feat/x"})
        result = self.eligibility(
            pr, adoption_human_ids=(OWNER_ID,), ejected_enqueue=self.ejected
        )
        self.assertEqual(result.reason, "not-adopted:updated-fresh")
        self.assertIsNone(result.adoption)

    def test_a_wait_comment_before_the_run_failed_keeps_the_idle_rule(self) -> None:
        wait = {
            "user": {"login": OWNER_LOGIN, "type": "User"},
            "body": "wait for me if this fails",
            "created_at": "2026-10-11T13:15:00Z",
            "updated_at": "2026-10-11T13:15:00Z",
        }
        self.requeue_fake(comments=[wait])
        pr = owner_pr(created_at=FRESH, head={"sha": HEAD, "ref": "feat/x"})
        result = self.eligibility(
            pr, adoption_human_ids=(OWNER_ID,), ejected_enqueue=self.ejected
        )
        self.assertEqual(result.reason, "not-adopted:updated-fresh")

    def test_a_check_suite_after_the_enqueue_keeps_the_idle_rule(self) -> None:
        gh = self.requeue_fake()
        gh.rest[self.SUITES] = {
            "total_count": 2,
            "check_suites": [
                {"head_branch": "feat/x", "created_at": SEEN},
                {"head_branch": "feat/x", "created_at": NOW_ISH},
            ],
        }
        pr = owner_pr(created_at=FRESH, head={"sha": HEAD, "ref": "feat/x"})
        result = self.eligibility(
            pr, adoption_human_ids=(OWNER_ID,), ejected_enqueue=self.ejected
        )
        self.assertEqual(result.reason, "not-adopted:updated-fresh")

    def test_a_hold_or_an_idle_pr_never_reads_the_queue(self) -> None:
        def unread() -> Any:
            raise AssertionError("merge queue read")

        self.owner_fake()
        result = self.eligibility(
            owner_pr(), adoption_human_ids=(OWNER_ID,), ejected_enqueue=unread
        )
        self.assertEqual(result.adoption, "idle-owner:24h")
        for pr, reason in (
            (owner_pr(labels=[{"name": "do-not-merge"}]), "hold-label:do-not-merge"),
            (owner_pr(draft=True), "draft"),
        ):
            with self.subTest(reason):
                pr["created_at"] = FRESH
                result = self.eligibility(
                    pr, adoption_human_ids=(OWNER_ID,), ejected_enqueue=unread
                )
                self.assertEqual(result.reason, f"not-adopted:{reason}")

    def test_another_author_stays_not_lane_authored(self) -> None:
        self.owner_fake()
        pr = owner_pr(user={"login": OWNER_LOGIN, "id": 1, "type": "User"})
        self.assertEqual(self.eligibility(pr).reason, "not-lane-authored")

    def test_a_lane_pr_is_not_adopted(self) -> None:
        self.fake_lane()
        result = self.eligibility(owner_pr())
        self.assertTrue(result.eligible, result.reason)
        self.assertIsNone(result.adoption)

    def test_without_adoption_settings_nothing_is_adopted(self) -> None:
        self.owner_fake()
        result = policy.lane_eligibility(
            REPO, 7, pr=owner_pr(), denied_paths=(), agent_identity=IDENTITY
        )
        self.assertEqual(result.reason, "not-lane-authored")

    def test_idle_hours_default_to_24_and_read_the_setting(self) -> None:
        for text, expected, noted in (
            (PIPELINE, None, False),
            (PIPELINE + "adoption:\n  idle-hours: 48\n", 48, False),
            (PIPELINE + "adoption:\n  idle-hours: 1\n", 1, False),
            (PIPELINE + "adoption:\n  idle-hours: 720\n", 720, False),
            (PIPELINE + "adoption:\n  idle-hours: 0\n", None, True),
            (PIPELINE + "adoption:\n  idle-hours: 721\n", None, True),
            (PIPELINE + "adoption:\n  idle-hours: 01\n", None, True),
            (PIPELINE + "adoption:\n  idle-hours: soon\n", None, True),
            (PIPELINE + "adoption:\n  idle-hours: -1\n", None, True),
            (PIPELINE.replace("merge:\n", "merge:\n  idle-hours: 1\n"), None, False),
        ):
            with self.subTest(text=text):
                config_fake(self, text)
                config = policy.read_config_at(REPO, SHA)
                self.assertEqual(config.adoption_idle_hours, expected)
                self.assertEqual(config.rung, "C2")
                self.assertEqual(any("idle-hours" in n for n in config.notes), noted)

    def test_the_adoptable_ids_are_every_trusted_actor_by_id(self) -> None:
        listing = {
            "version": 1,
            "actors": [
                {"id": 5, "login": "a-person", "kind": "human"},
                {"id": 77, "login": "an-app[bot]", "kind": "bot"},
            ],
        }
        endpoint = f"repos/{REPO}/contents/{policy.TRUSTED_ACTORS_PATH}?ref=trunk"
        none: tuple[tuple[int, ...], tuple[int, ...]] = ((), ())
        for payload, expected in (
            (file_payload(json.dumps(listing)), ((5, 77), (5,))),
            (file_payload(json.dumps({"version": 2, "actors": []})), none),
            (file_payload(json.dumps({"version": 1, "actors": [{"id": "5"}]})), none),
            (file_payload("{not json"), none),
            (502, none),
        ):
            with self.subTest(payload=payload):
                policy._TRUSTED_IDS.clear()
                gh = GhFake().install(self)
                gh.rest[endpoint] = payload
                gh.rest[f"repos/{REPO}/contents?ref=trunk"] = []
                self.assertEqual(policy.trusted_actors(REPO, "trunk"), expected)

    def test_an_opted_in_repository_adopts_from_the_standards_list(self) -> None:
        listing = {"version": 1, "actors": [{"id": 5, "login": "p", "kind": "human"}]}
        ours = f"repos/{REPO}/contents/{policy.TRUSTED_ACTORS_PATH}?ref=trunk"
        theirs = (
            f"repos/{STANDARDS_REPO}/contents/"
            f"{policy.STANDARDS_TRUSTED_ACTORS}?ref={STANDARDS_SHA}"
        )
        head = f"repos/{STANDARDS_REPO}/git/ref/heads/main"
        none: tuple[tuple[int, ...], tuple[int, ...]] = ((), ())
        for team, main, expected in (
            (OPTED_IN, STANDARDS_HEAD, ((5,), (5,))),
            (OPTED_IN, 502, none),
            ("trusted_actors_source: standards\n", STANDARDS_HEAD, none),
            ("trusted_actors_source: standards\nstandards_repository: nope\n", STANDARDS_HEAD, none),
            (f"trusted_actors_source: standards\nstandards_repository: [{STANDARDS_REPO}]\n", STANDARDS_HEAD, none),
            ("trusted_actors_source: other\n", STANDARDS_HEAD, none),
            ("trusted_actors_source: [standards]\n", STANDARDS_HEAD, none),
            ("trusted_actors_source: Standards\n", STANDARDS_HEAD, none),
            ("trusted_actors_source:\n", STANDARDS_HEAD, none),
            ("trusted_actors_source:\n  - standards\n", STANDARDS_HEAD, none),
            ('"trusted_actors_source":\n  - standards\n', STANDARDS_HEAD, none),
        ):  # fmt: skip
            with self.subTest(team=team, main=main):
                standards_cleared(self)
                policy._TRUSTED_IDS.clear()
                gh = GhFake().install(self)
                gh.rest[f"repos/{REPO}/contents/{TEAM_YAML}?ref=trunk"] = file_payload(
                    team
                )
                gh.rest[ours] = 500
                gh.rest[head] = main
                gh.rest[theirs] = file_payload(json.dumps(listing))
                self.assertEqual(policy.trusted_actors(REPO, "trunk"), expected)
                self.assertNotIn(["api", ours], gh.calls)

    def test_a_failed_read_of_the_team_yaml_reads_neither_list(self) -> None:
        standards_cleared(self)
        policy._TRUSTED_IDS.clear()
        gh = GhFake().install(self)
        gh.rest[f"repos/{REPO}/contents/{TEAM_YAML}?ref=trunk"] = 502
        listing = {"version": 1, "actors": [{"id": 5, "login": "p", "kind": "human"}]}
        ours = f"repos/{REPO}/contents/{policy.TRUSTED_ACTORS_PATH}?ref=trunk"
        gh.rest[ours] = file_payload(json.dumps(listing))
        gh.rest[f"repos/{STANDARDS_REPO}/git/ref/heads/main"] = STANDARDS_HEAD
        self.assertEqual(policy.trusted_actors(REPO, "trunk"), ((), ()))
        self.assertNotIn(["api", ours], gh.calls)
        self.assertFalse(any(STANDARDS_REPO in c[1] for c in gh.calls))

    def test_an_unknown_or_non_scalar_source_raises_and_reads_neither_list(
        self,
    ) -> None:
        listing = {"version": 1, "actors": [{"id": 5, "login": "p", "kind": "human"}]}
        ours = f"repos/{REPO}/contents/{policy.TRUSTED_ACTORS_PATH}?ref=trunk"
        theirs = (
            f"repos/{STANDARDS_REPO}/contents/"
            f"{policy.STANDARDS_TRUSTED_ACTORS}?ref={STANDARDS_SHA}"
        )
        for team in (
            "trusted_actors_source: elsewhere\n",
            f"trusted_actors_source: [standards]\n{policy.STANDARDS_REPO_KEY}: {STANDARDS_REPO}\n",
            f"trusted_actors_source:\n  - standards\n{policy.STANDARDS_REPO_KEY}: {STANDARDS_REPO}\n",
            f"trusted_actors_source:\n  name: standards\n{policy.STANDARDS_REPO_KEY}: {STANDARDS_REPO}\n",
        ):  # fmt: skip
            with self.subTest(team=team):
                standards_cleared(self)
                policy._TRUSTED_IDS.clear()
                gh = GhFake().install(self)
                gh.rest[f"repos/{REPO}/contents/{TEAM_YAML}?ref=trunk"] = file_payload(
                    team
                )
                gh.rest[ours] = file_payload(json.dumps(listing))
                gh.rest[f"repos/{STANDARDS_REPO}/git/ref/heads/main"] = STANDARDS_HEAD
                gh.rest[theirs] = file_payload(json.dumps(listing))
                with self.assertRaises(policy.PolicyReadError):
                    policy.opts_in_to_standards(team)
                with self.assertRaises(policy.PolicyReadError):
                    policy.trusted_listing(REPO, "trunk")
                self.assertNotIn(["api", ours], gh.calls)
                self.assertFalse(any(STANDARDS_REPO in c[1] for c in gh.calls))

    def test_one_standards_commit_and_read_serve_every_repository(self) -> None:
        standards_cleared(self)
        policy._TRUSTED_IDS.clear()
        gh = GhFake().install(self)
        listing = {"version": 1, "actors": [{"id": 5, "login": "p", "kind": "human"}]}
        head = f"repos/{STANDARDS_REPO}/git/ref/heads/main"
        theirs = (
            f"repos/{STANDARDS_REPO}/contents/"
            f"{policy.STANDARDS_TRUSTED_ACTORS}?ref={STANDARDS_SHA}"
        )
        gh.rest[head] = STANDARDS_HEAD
        gh.rest[theirs] = file_payload(json.dumps(listing))
        for repo in (REPO, "owner/other"):
            gh.rest[f"repos/{repo}/contents/{TEAM_YAML}?ref=trunk"] = file_payload(
                OPTED_IN
            )
            self.assertEqual(policy.trusted_actors(repo, "trunk"), ((5,), (5,)))
        self.assertEqual(gh.calls.count(["api", head]), 1)
        self.assertEqual(gh.calls.count(["api", theirs]), 1)

    def test_the_standards_commit_is_main_by_its_full_ref(self) -> None:
        listing = {"version": 1, "actors": [{"id": 5, "login": "p", "kind": "human"}]}
        branch = f"repos/{STANDARDS_REPO}/git/ref/heads/main"
        short = f"repos/{STANDARDS_REPO}/commits/main"
        theirs = f"repos/{STANDARDS_REPO}/contents/{policy.STANDARDS_TRUSTED_ACTORS}"
        tag = "6" * 40
        none: tuple[tuple[int, ...], tuple[int, ...]] = ((), ())
        for head, contents, expected in (
            (STANDARDS_HEAD, file_payload(json.dumps(listing)), ((5,), (5,))),
            (404, file_payload(json.dumps(listing)), none),
            (STANDARDS_HEAD, 502, none),
        ):
            with self.subTest(head=head, contents=contents):
                standards_cleared(self)
                policy._TRUSTED_IDS.clear()
                gh = GhFake().install(self)
                gh.rest[f"repos/{REPO}/contents/{TEAM_YAML}?ref=trunk"] = file_payload(
                    OPTED_IN
                )
                gh.rest[branch] = head
                gh.rest[short] = {"sha": tag}
                gh.rest[f"{theirs}?ref={STANDARDS_SHA}"] = contents
                gh.rest[f"{theirs}?ref={tag}"] = file_payload(json.dumps(listing))
                gh.rest[f"repos/{STANDARDS_REPO}/contents?ref={STANDARDS_SHA}"] = []
                self.assertEqual(policy.trusted_actors(REPO, "trunk"), expected)
                self.assertNotIn(["api", short], gh.calls)
                self.assertFalse(any(tag in c[1] for c in gh.calls))

    def test_an_unset_or_repository_source_reads_the_copy(self) -> None:
        for team in (
            None,
            "trusted_actors_source: repository\n",
            f"standards_repository: {STANDARDS_REPO}\n",
            f"trusted_actors_source: repository\nstandards_repository: {STANDARDS_REPO}\n",
        ):
            with self.subTest(team=team):
                standards_cleared(self)
                policy._TRUSTED_IDS.clear()
                gh = GhFake().install(self)
                if team is not None:
                    gh.rest[f"repos/{REPO}/contents/{TEAM_YAML}?ref=trunk"] = (
                        file_payload(team)
                    )
                listing = {
                    "version": 1,
                    "actors": [{"id": 7, "login": "q", "kind": "bot"}],
                }
                gh.rest[
                    f"repos/{REPO}/contents/{policy.TRUSTED_ACTORS_PATH}?ref=trunk"
                ] = file_payload(json.dumps(listing))
                gh.rest[f"repos/{REPO}/contents?ref=trunk"] = []
                self.assertEqual(policy.trusted_actors(REPO, "trunk"), ((7,), ()))
                self.assertFalse(any(STANDARDS_REPO in c[1] for c in gh.calls))

    def test_the_default_branch_head_decides_idle_hours(self) -> None:
        base = policy.PipelineConfig(SHA, "C2", None, IDENTITY, None, (), None)
        for ours, main in ((24, 48), (48, 24), (24, None), (None, 24)):
            with self.subTest(base=ours, main=main):
                combined = policy.stricter_config(
                    dataclasses.replace(base, adoption_idle_hours=ours),
                    dataclasses.replace(base, adoption_idle_hours=main),
                )
                self.assertEqual(combined.adoption_idle_hours, main)


class ForeignPaths(unittest.TestCase):
    """Owner decision 2026-10-22: an adopted pull request's floor scores only
    the paths someone other than its author touched."""

    LANES = 337595936
    WEB_FLOW = 19864447
    CHANGED = (".github/a.yml", ".github/o.yml", "scripts/x.sh", ".github/x.yml")

    def commit(
        self,
        sha: str,
        author: int | None,
        committer: int | None = None,
        *,
        parents: int = 1,
        verified: bool = True,
    ) -> dict[str, Any]:
        return {
            "sha": sha,
            "author": None if author is None else {"id": author},
            "committer": {"id": author if committer is None else committer},
            "commit": {"verification": {"verified": verified}},
            "parents": [{"sha": "p"}] * parents,
        }

    def paths(self, commits: list[Any], files: dict[str, Any], pr: Any = None) -> Any:
        def get(endpoint: str) -> tuple[int, Any]:
            sha = endpoint.rsplit("/", 1)[1]
            return (200, {"files": files[sha]}) if sha in files else (502, None)

        with (
            mock.patch.object(policy_gh, "_paginated", return_value=commits),
            mock.patch.object(policy_gh, "_get", side_effect=get),
        ):
            return policy.foreign_paths(REPO, pr or owner_pr(), self.CHANGED)

    def test_only_other_accounts_commits_count(self) -> None:
        commits = [
            self.commit("a1", OWNER_ID),
            self.commit("l1", self.LANES),
            self.commit("n1", None),
        ]
        files = {
            "l1": [{"filename": ".github/a.yml", "previous_filename": ".github/o.yml"}],
            "n1": [{"filename": "scripts/x.sh"}],
        }
        self.assertEqual(
            self.paths(commits, files),
            frozenset({".github/a.yml", ".github/o.yml", "scripts/x.sh"}),
        )
        self.assertEqual(self.paths(commits[:1], {}), frozenset())

    def test_a_commit_is_the_authors_own_only_when_committed_and_verified(
        self,
    ) -> None:
        x = {"x": [{"filename": ".github/x.yml"}]}
        forged = self.commit("x", OWNER_ID, self.LANES)
        self.assertEqual(self.paths([forged], x), frozenset({".github/x.yml"}))
        unverified = self.commit("x", OWNER_ID, verified=False)
        self.assertEqual(self.paths([unverified], x), frozenset({".github/x.yml"}))
        self.assertEqual(self.paths([self.commit("x", OWNER_ID)], x), frozenset())

    def test_a_trusted_apps_own_verified_commits_score_nothing(self) -> None:
        app = owner_pr(
            user={
                "login": "melodic-release[bot]",
                "id": 337859524,
                "type": "Bot",
            }
        )
        own = self.commit("r1", 337859524, self.WEB_FLOW)
        unsigned = self.commit("r2", 337859524, self.WEB_FLOW, verified=False)
        other = self.commit("r3", 337859524, self.LANES)
        r3 = {"r3": [{"filename": "scripts/x.sh"}]}
        self.assertEqual(self.paths([other], r3, app), frozenset({"scripts/x.sh"}))
        files = {"r2": [{"filename": "scripts/x.sh"}]}
        self.assertEqual(self.paths([own], {}, app), frozenset())
        self.assertEqual(
            self.paths([own, unsigned], files, app), frozenset({"scripts/x.sh"})
        )

    def test_s_and_c_forged_merged_and_parentless_commits_score(self) -> None:
        changed = (".github/workflows/x.yml", "plugins/x/hooks/evil.sh")
        workflow = {"w": [{"filename": ".github/workflows/x.yml"}]}
        evil = {"m": [{"filename": "plugins/x/hooks/evil.sh"}]}
        cases = (
            (self.commit("w", OWNER_ID, self.LANES), workflow, changed[:1]),
            (self.commit("m", self.LANES, parents=2), evil, changed[1:]),
            (self.commit("w", self.LANES, parents=0), workflow, changed[:1]),
        )
        for commit, files, expected in cases:
            with (
                self.subTest(commit=commit["sha"], parents=len(commit["parents"])),
                mock.patch.object(policy_gh, "_paginated", return_value=[commit]),
                mock.patch.object(
                    policy_gh,
                    "_get",
                    return_value=(200, {"files": files[commit["sha"]]}),
                ),
            ):
                self.assertEqual(
                    policy.foreign_paths(REPO, owner_pr(), changed), frozenset(expected)
                )

    def test_some_paths_are_never_the_authors_own(self) -> None:
        changed = frozenset(
            {
                ".github/workflows/on-pull-request-review.yml",
                ".github/workflows/release-publish-plugins.yml",
                ".github/actions/check-trusted-trigger/action.yml",
                ".github/standards/trusted-actors/trusted-actors.json",
                ".github/actions/request-lane-token/action.yml",
                "CODEOWNERS",
                "docs/CODEOWNERS",
                ".claude/settings.json",
                "config/settings.local.json",
                ".gitmodules",
                "package.json",
                "plugins/x/package-lock.json",
                ".github/requirements-ci.txt",
                "docs/x.md",
                "plugins/x/skills/y/SKILL.md",
                "AGENTS.md",
                "plugins/x/hooks/h.sh",
                "plugins/x/.claude-plugin/plugin.json",
                ".github/scripts/pr-merge/merge-holds.mjs",
            }
        )
        own = changed - {
            ".github/workflows/on-pull-request-review.yml",
            ".github/workflows/release-publish-plugins.yml",
            ".claude/settings.json",
            "AGENTS.md",
            ".github/actions/check-trusted-trigger/action.yml",
            ".github/actions/request-lane-token/action.yml",
            "CODEOWNERS",
            "docs/CODEOWNERS",
            ".gitmodules",
            ".github/scripts/pr-merge/merge-holds.mjs",
        }
        for user in (
            {"login": "melodic-standards-sync[bot]", "id": 300666570, "type": "Bot"},
            {"login": OWNER_LOGIN, "id": OWNER_ID, "type": "User"},
            {"login": "claude[bot]", "id": 209825114, "type": "Bot"},
            {"login": "cursoragent", "id": 199161495, "type": "User"},
        ):
            with (
                self.subTest(author=user["login"]),
                mock.patch.object(
                    policy_files, "foreign_paths", return_value=frozenset()
                ),
            ):
                self.assertEqual(
                    policy.own_paths(
                        REPO, owner_pr(user=user), changed, floor=REPO_FLOOR
                    ),
                    own,
                )
        with mock.patch.object(policy_files, "foreign_paths", return_value=None):
            self.assertEqual(
                policy.own_paths(REPO, owner_pr(), changed, floor=REPO_FLOOR),
                frozenset(),
            )

    def test_a_model_app_owns_only_its_script_lines(self) -> None:
        changed = frozenset(
            {
                "scripts/release-plugins.sh",
                "plugins/x/scripts/y.py",
                "Plugins/X/Scripts/Z.SH",
                "plugins/x/skills/s/scripts/y.py",
                "plugins/x/hooks/scripts/h.sh",
                "plugins/source-control/skills/babysit-prs/scripts/x.py",
                ".github/scripts/x.mjs",
                "plugins/x/.claude-plugin/plugin.json",
                "docs/x.md",
            }
        )
        user = {"login": "claude[bot]", "id": 209825114, "type": "Bot"}
        with mock.patch.object(policy_files, "foreign_paths", return_value=frozenset()):
            self.assertEqual(
                policy.own_paths(
                    REPO,
                    owner_pr(user=user),
                    changed,
                    only=policy.MODEL_APP_OWN,
                    floor=REPO_FLOOR,
                ),
                {"plugins/x/scripts/y.py", "Plugins/X/Scripts/Z.SH"},
            )

    def test_a_merge_commit_scores_its_files_the_pr_changed(self) -> None:
        resolved = self.commit("m1", self.LANES, parents=2)
        files = {"m1": [{"filename": ".github/x.yml"}, {"filename": "main-only.md"}]}
        self.assertEqual(self.paths([resolved], files), frozenset({".github/x.yml"}))
        clean = {"m1": [{"filename": "main-only.md"}]}
        self.assertEqual(self.paths([resolved], clean), frozenset())
        own = self.commit("m2", OWNER_ID, parents=2)
        self.assertEqual(self.paths([own], {}), frozenset())

    def test_a_listing_that_may_be_cut_off_or_fails_scores_every_path(self) -> None:
        lane = self.commit("l1", self.LANES)
        self.assertIsNone(self.paths([lane], {}))
        self.assertIsNone(self.paths([lane], {"l1": [{"filename": "x"}] * 300}))
        self.assertIsNone(self.paths([self.commit("a", OWNER_ID)] * 250, {}))
        with mock.patch.object(
            policy_gh, "_paginated", side_effect=policy.PolicyReadError("502")
        ):
            self.assertIsNone(policy.foreign_paths(REPO, owner_pr(), self.CHANGED))


class AuthorReviewedPaths(unittest.TestCase):
    """Owner direction 2026-10-27: a trusted person's own pull request's
    `gate` paths only their own commits touched, on a head pr-verify passed,
    clear on a clean security review (`diff_risk.RiskInput.author_reviewed`);
    the lanes App's, a bot's, a `trust` path and a lane's fix never do."""

    GATE = ".github/scripts/pr-merge/rotation.mjs"
    TRUST = ".github/actions/request-lane-token/action.yml"
    CHANGED = frozenset({GATE, TRUST, "docs/x.md"})
    LANES: ClassVar[dict[str, Any]] = {
        "login": "melodic-automation-lanes[bot]",
        "id": 337595936,
        "type": "Bot",
    }

    def reviewed(
        self, user=None, others=frozenset(), humans=(OWNER_ID,), verified=True
    ):
        pr = owner_pr() if user is None else owner_pr(user=user)
        with mock.patch.object(policy_files, "foreign_paths", return_value=others):
            return policy.author_reviewed_paths(
                REPO, pr, self.CHANGED, humans, verified, REPO_FLOOR
            )

    def test_a_trusted_persons_own_gate_paths_on_a_passed_head(self) -> None:
        self.assertEqual(self.reviewed(), frozenset({self.GATE}))

    def test_a_lanes_app_or_bot_pull_request_gets_none(self) -> None:
        for user in (
            self.LANES,
            {"login": "claude[bot]", "id": 209825114, "type": "Bot"},
            {"login": "x[bot]", "id": OWNER_ID, "type": "Bot"},
        ):
            with self.subTest(user=user["login"]):
                self.assertEqual(self.reviewed(user), frozenset())

    def test_a_person_off_the_list_or_an_unread_list_gets_none(self) -> None:
        stranger = {"login": "someone", "id": 99, "type": "User"}
        self.assertEqual(self.reviewed(stranger), frozenset())
        self.assertEqual(self.reviewed(humans=()), frozenset())
        self.assertEqual(self.reviewed({"login": "x", "type": "User"}), frozenset())

    def test_no_verifier_pass_gets_none(self) -> None:
        self.assertEqual(self.reviewed(verified=False), frozenset())

    def test_token_scope_paths_are_never_lifted(self) -> None:
        token_scope = {
            ".github/actions/request-lane-token/action.yml",
            ".github/actions/request-lane-token/request-lane-token.mjs",
            ".github/actions/request-lane-token/mint.mjs",
            ".github/actions/request-lane-token/policy.json",
        }
        with mock.patch.object(policy_files, "foreign_paths", return_value=frozenset()):
            reviewed = policy.author_reviewed_paths(
                REPO,
                owner_pr(),
                {self.GATE, *token_scope},
                (OWNER_ID,),
                True,
                REPO_FLOOR,
            )
        self.assertEqual(reviewed, frozenset({self.GATE}))

    def test_a_gate_path_another_commit_touched_or_unread_commits_get_none(
        self,
    ) -> None:
        self.assertEqual(self.reviewed(others=frozenset({self.GATE})), frozenset())
        self.assertEqual(self.reviewed(others=None), frozenset())


def setUpModule() -> None:
    fixtures.start_policy_module()


def tearDownModule() -> None:
    fixtures.stop_policy_module()
