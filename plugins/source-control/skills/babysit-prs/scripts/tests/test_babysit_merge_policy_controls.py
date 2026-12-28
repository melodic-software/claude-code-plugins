# test-scope: plugins/source-control/lib/parse-concern-value.sh .github/scripts/pr-merge/merge-holds.mjs .github/scripts/pr-merge/merge-holds/*.mjs plugins/source-control/lib/hold-path-classes.json

from __future__ import annotations

import json
import os
import pathlib
import shutil
import subprocess
import sys
import unittest
from datetime import UTC, datetime, timedelta
from typing import Any, ClassVar
from unittest import mock

if str(_SCRIPTS_DIR := pathlib.Path(__file__).resolve().parents[1]) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS_DIR))
if str(_TESTS_DIR := pathlib.Path(__file__).resolve().parent) not in sys.path:
    sys.path.insert(0, str(_TESTS_DIR))

import babysit_merge_policy as policy
import babysit_merge_policy_fixtures as fixtures
import babysit_merge_policy_gh as policy_gh
import babysit_merge_policy_shared as policy_shared
import babysit_merge_policy_standards as policy_standards
from babysit_merge_policy_fixtures import (
    HUMANS,
    IDENTITY,
    OPERATOR,
    REPO,
    GhFake,
    bot,
    permissions,
    user,
)

from tests.node_gate import needs_node


class ResolveBash(unittest.TestCase):
    def resolve(
        self, env: dict[str, str], files: set[str], platform: str = "win32"
    ) -> Any:
        return policy.resolve_bash(env, platform, files.__contains__)

    def test_system32_first_on_path_is_skipped_for_the_next_bash(self) -> None:
        env = {"PATH": r"C:\Windows\System32;D:\tools\git\bin"}
        files = {r"C:\Windows\System32\bash.exe", r"D:\tools\git\bin\bash.exe"}
        self.assertEqual(self.resolve(env, files), r"D:\tools\git\bin\bash.exe")

    def test_system32_alone_resolves_nothing(self) -> None:
        env = {"PATH": r"C:\Windows\System32"}
        self.assertIsNone(self.resolve(env, {r"C:\Windows\System32\bash.exe"}))

    def test_sysnative_and_windowsapps_are_refused(self) -> None:
        env = {
            "PATH": r"C:\Windows\Sysnative;C:\Users\<user>\AppData\Local\Microsoft\WindowsApps"
        }
        files = {
            r"C:\Windows\Sysnative\bash.exe",
            r"C:\Users\<user>\AppData\Local\Microsoft\WindowsApps\bash.exe",
        }
        self.assertIsNone(self.resolve(env, files))

    def test_git_bash_path_variable_wins_when_named_bash(self) -> None:
        env = {
            "CLAUDE_CODE_GIT_BASH_PATH": r"E:\git\bin\bash.exe",
            "ProgramFiles": r"C:\Program Files",
        }
        files = {r"E:\git\bin\bash.exe", r"C:\Program Files\Git\bin\bash.exe"}
        self.assertEqual(self.resolve(env, files), r"E:\git\bin\bash.exe")

    def test_git_bash_path_variable_with_another_name_is_ignored(self) -> None:
        env = {"CLAUDE_CODE_GIT_BASH_PATH": r"E:\tools\wsl.exe", "PATH": r"D:\b"}
        files = {r"E:\tools\wsl.exe", r"D:\b\bash.exe"}
        self.assertEqual(self.resolve(env, files), r"D:\b\bash.exe")

    def test_git_bash_path_variable_naming_system32_is_refused(self) -> None:
        env = {"CLAUDE_CODE_GIT_BASH_PATH": r"C:\Windows\System32\bash.exe"}
        self.assertIsNone(self.resolve(env, {r"C:\Windows\System32\bash.exe"}))

    def test_program_files_git_comes_before_path(self) -> None:
        env = {"ProgramFiles": r"C:\Program Files", "PATH": r"D:\b"}
        files = {r"C:\Program Files\Git\usr\bin\bash.exe", r"D:\b\bash.exe"}
        self.assertEqual(
            self.resolve(env, files), r"C:\Program Files\Git\usr\bin\bash.exe"
        )

    def test_relative_and_quoted_path_entries(self) -> None:
        env = {"PATH": r'tools;"D:\quoted dir"'}
        files = {r"tools\bash.exe", r"D:\quoted dir\bash.exe"}
        self.assertEqual(self.resolve(env, files), r"D:\quoted dir\bash.exe")

    def test_posix_takes_path_then_bin(self) -> None:
        self.assertEqual(
            self.resolve({"PATH": "rel:/opt/b"}, {"/opt/b/bash", "/bin/bash"}, "linux"),
            "/opt/b/bash",
        )
        self.assertEqual(
            self.resolve({"PATH": ""}, {"/bin/bash"}, "linux"), "/bin/bash"
        )


class EffectiveRung(unittest.TestCase):
    def rung(self, **overrides: Any) -> Any:
        inputs = {
            "config_rung": "C3",
            "loop_merge": "c3-autonomous",
            "cap": None,
            "demoted": False,
        } | overrides
        return policy.effective_rung(**inputs)

    def test_the_minimum_of_four_inputs(self) -> None:
        self.assertEqual(self.rung().rung, "C3")
        self.assertEqual(self.rung(loop_merge="c2-mechanical").rung, "C2")
        self.assertEqual(self.rung(cap="C2").rung, "C2")
        self.assertEqual(self.rung(config_rung="C2").rung, "C2")
        self.assertEqual(self.rung(demoted=True).rung, "off")

    def test_full_autonomy_maps_no_higher_than_c3(self) -> None:
        self.assertEqual(self.rung(loop_merge="full-autonomy").rung, "C3")

    def test_unknown_inputs_are_off(self) -> None:
        for overrides in (
            {"config_rung": "C4"},
            {"loop_merge": None},
            {"loop_merge": "c3-this-run"},
            {"cap": "C5"},
            {"loop_merge": "human-only"},
        ):
            with self.subTest(overrides):
                self.assertEqual(self.rung(**overrides).rung, "off")

    def test_names_the_input_that_holds_it_off(self) -> None:
        self.assertEqual(self.rung(cap="off").limited_by, "rungCap")

    def test_a_rung_name_ranks_as_its_code(self) -> None:
        for name, code in (("merge", "C2"), ("merge-reviewed", "C3")):
            with self.subTest(name=name):
                self.assertEqual(self.rung(config_rung=name).rung, code)
                self.assertEqual(self.rung(cap=name).rung, code)


class KillSwitch(unittest.TestCase):
    VARS = f"repos/{REPO}/actions/variables"

    def fake(
        self, org: str | None = "true", repo: Any = "true", shadow: Any = 404
    ) -> GhFake:
        gh = GhFake().install(self)
        gh.rest[f"{self.VARS}?per_page=1"] = {"total_count": 0, "variables": []}
        org_vars = [{"name": "PR_REVIEW_DISABLED", "value": "false"}]
        if org is not None:
            org_vars.append({"name": "AUTOMATION_LANES_ENABLED", "value": org})
        gh.rest[f"repos/{REPO}/actions/organization-variables?per_page=100"] = {
            "total_count": len(org_vars),
            "variables": org_vars,
        }
        gh.rest[f"{self.VARS}/AUTOMATION_LANES_REPO_ENABLED"] = (
            repo
            if isinstance(repo, int)
            else {"name": "AUTOMATION_LANES_REPO_ENABLED", "value": repo}
        )
        gh.rest[f"{self.VARS}/AUTOMATION_LANES_ENABLED"] = (
            shadow
            if isinstance(shadow, int)
            else {"name": "AUTOMATION_LANES_ENABLED", "value": shadow}
        )
        return gh

    def test_both_exactly_true_and_no_shadow_proceeds(self) -> None:
        self.fake()
        self.assertTrue(policy.read_kill_switch(REPO).proceed)

    def test_every_other_state_refuses(self) -> None:
        cases = {
            "org false": {"org": "false"},
            "org absent": {"org": None},
            "org True": {"org": "True"},
            "repo false": {"repo": "false"},
            "repo absent": {"repo": 404},
            "repo unreadable": {"repo": 500},
            "shadow present": {"shadow": "true"},
            "shadow unreadable": {"shadow": 403},
        }
        for name, overrides in cases.items():
            with self.subTest(name):
                self.fake(**overrides)
                self.assertFalse(policy.read_kill_switch(REPO).proceed)

    def test_an_unreadable_variables_surface_refuses(self) -> None:
        gh = self.fake()
        gh.rest[f"{self.VARS}?per_page=1"] = 403
        self.assertFalse(policy.read_kill_switch(REPO).proceed)


class RungCap(unittest.TestCase):
    VARS = f"repos/{REPO}/actions/variables"

    def cap(self, listing: Any, value: Any) -> Any:
        gh = GhFake().install(self)
        gh.rest[f"{self.VARS}?per_page=1"] = listing
        gh.rest[f"{self.VARS}/CLAUDE_LANES_MERGE_RUNG_CAP"] = (
            value if isinstance(value, int) else {"name": "x", "value": value}
        )
        return policy.read_rung_cap(REPO).value

    def test_404_after_a_readable_listing_is_no_cap(self) -> None:
        self.assertIsNone(self.cap({"variables": []}, 404))

    def test_404_with_an_unreadable_listing_is_off(self) -> None:
        self.assertEqual(self.cap(403, 404), "off")

    def test_a_set_value_caps_and_an_unknown_value_is_off(self) -> None:
        self.assertEqual(self.cap({"variables": []}, "C2"), "C2")
        self.assertEqual(self.cap({"variables": []}, "C4"), "off")
        self.assertEqual(self.cap({"variables": []}, 500), "off")

    def test_a_rung_name_caps_as_its_code(self) -> None:
        self.assertEqual(self.cap({"variables": []}, "merge"), "C2")
        self.assertEqual(self.cap({"variables": []}, "merge-reviewed"), "C3")

    def test_the_lane_value_takes_a_rung_name_or_its_code(self) -> None:
        for value, expected in (
            ("merge", "C2"),
            ("C2", "C2"),
            ("merge-reviewed", "C3"),
            ("C3", "C3"),
            ("merge-verified", "off"),
        ):
            with self.subTest(value=value):
                cap = policy.rung_cap(REPO, authority=policy.PR_MERGE, lane_value=value)
                self.assertEqual(cap.value, expected)


class IsHuman(unittest.TestCase):
    def human(self, actor: Any, identity: str | None = IDENTITY, **kw: Any) -> bool:
        return policy.is_human(
            actor, repo=REPO, agent_identity=identity, permission=HUMANS, **kw
        )

    def test_a_user_with_write_or_admin_is_human(self) -> None:
        self.assertTrue(self.human(user(OPERATOR)))
        self.assertTrue(self.human(user("maintainer")))

    def test_a_user_below_write_is_not(self) -> None:
        self.assertFalse(self.human(user("reader")))
        self.assertFalse(self.human(user("stranger")))

    def test_a_null_actor_is_not(self) -> None:
        self.assertFalse(self.human(None))

    def test_the_configured_identity_as_a_user_is_not(self) -> None:
        identity_table = permissions({"agent-lanes": "admin", "machine-user": "write"})
        for identity, actor in (
            (IDENTITY, user("agent-lanes")),
            ("machine-user", user("machine-user")),
            ("Machine-User", user("machine-user")),
        ):
            with self.subTest(identity):
                self.assertFalse(
                    policy.is_human(
                        actor,
                        repo=REPO,
                        agent_identity=identity,
                        permission=identity_table,
                    )
                )

    def test_bots_and_automation_logins_are_not(self) -> None:
        self.assertFalse(self.human(bot("renovate")))
        self.assertFalse(self.human(user("github-actions")))
        self.assertFalse(self.human(user("some-app[bot]")))
        self.assertFalse(
            self.human(user(OPERATOR), self_logins=frozenset({"Operator"}))
        )

    def test_an_unreadable_permission_is_not(self) -> None:
        def broken(_login: str) -> str:
            raise policy.PolicyReadError("permission read failed")

        self.assertFalse(
            policy.is_human(
                user(OPERATOR), repo=REPO, agent_identity=IDENTITY, permission=broken
            )
        )

    def _trusted_permission(
        self, listed: frozenset[int] | None, role: str | None = None
    ) -> Any:
        class _Perm:
            def __call__(self, login: str) -> str | None:
                return HUMANS(login) if role is None else role

            def trusted_humans(self) -> frozenset[int] | None:
                return listed

        return _Perm()

    def test_unlisted_outside_collaborator_with_write_or_admin_is_not_human(
        self,
    ) -> None:
        perm = self._trusted_permission(frozenset({101}))
        self.assertFalse(
            policy.is_human(
                {"__typename": "User", "login": "maintainer", "databaseId": 202},
                repo=REPO,
                agent_identity=IDENTITY,
                permission=perm,
            )
        )
        self.assertFalse(
            policy.is_human(
                {"__typename": "User", "login": OPERATOR, "id": 303},
                repo=REPO,
                agent_identity=IDENTITY,
                permission=perm,
            )
        )

    def test_listed_collaborator_and_private_org_member_are_human(self) -> None:
        perm = self._trusted_permission(frozenset({101, 404}))
        self.assertTrue(
            policy.is_human(
                {"__typename": "User", "login": "maintainer", "databaseId": 404},
                repo=REPO,
                agent_identity=IDENTITY,
                permission=perm,
            )
        )
        self.assertTrue(
            policy.is_human(
                {
                    "__typename": "User",
                    "login": OPERATOR,
                    "databaseId": 101,
                    "author_association": "CONTRIBUTOR",
                },
                repo=REPO,
                agent_identity=IDENTITY,
                permission=perm,
            )
        )

    def test_unreadable_trusted_list_fails_closed_and_absent_list_allows_write(
        self,
    ) -> None:
        self.assertFalse(
            policy.is_human(
                {"__typename": "User", "login": OPERATOR, "databaseId": 101},
                repo=REPO,
                agent_identity=IDENTITY,
                permission=self._trusted_permission(frozenset()),
            )
        )
        self.assertTrue(
            policy.is_human(
                {"__typename": "User", "login": "maintainer"},
                repo=REPO,
                agent_identity=IDENTITY,
                permission=self._trusted_permission(None),
            )
        )

    def test_blocking_associations_keep_collaborator_wide(self) -> None:
        self.assertIn("COLLABORATOR", policy.BLOCKER_ASSOCIATIONS)

    def test_trusted_human_policy_end_to_end_via_permission_reader(self) -> None:
        fixtures.standards_cleared(self)
        policy_standards.clear_trusted_human_policy_cache()
        self.addCleanup(policy_standards.clear_trusted_human_policy_cache)
        gh = GhFake()
        gh.rest[f"repos/{REPO}"] = {"default_branch": "main"}
        gh.rest[f"repos/{REPO}/git/ref/heads/main"] = {
            "ref": "refs/heads/main",
            "object": {"sha": fixtures.MAIN_TIP},
        }
        gh.rest[
            f"repos/{REPO}/contents/{fixtures.TEAM_YAML}?ref={fixtures.MAIN_TIP}"
        ] = fixtures.file_payload(fixtures.OPTED_IN)
        gh.rest[f"repos/{fixtures.STANDARDS_REPO}/git/ref/heads/main"] = (
            fixtures.STANDARDS_HEAD
        )
        gh.rest[
            f"repos/{fixtures.STANDARDS_REPO}/contents/{policy.STANDARDS_TRUSTED_ACTORS}?ref={fixtures.STANDARDS_SHA}"
        ] = fixtures.file_payload(
            json.dumps(
                {
                    "version": 1,
                    "actors": [
                        {"id": 101, "login": OPERATOR, "kind": "human"},
                    ],
                }
            )
        )
        gh.rest[f"repos/{REPO}/collaborators/{OPERATOR}/permission"] = {
            "permission": "admin",
            "user": {"id": 101, "login": OPERATOR},
        }
        gh.rest[f"repos/{REPO}/collaborators/outside-collab/permission"] = {
            "permission": "write",
            "user": {"id": 999, "login": "outside-collab"},
        }
        gh.rest[f"repos/{REPO}/collaborators/org-member/permission"] = {
            "permission": "write",
            "user": {"id": 555, "login": "org-member"},
        }
        gh.rest["orgs/owner/members/outside-collab"] = 404
        gh.rest["orgs/owner/members/org-member"] = fixtures.RawText("")
        with (
            mock.patch.object(policy_gh, "gh_capture", side_effect=gh),
            mock.patch.dict("os.environ", {policy_gh.DEFAULT_BRANCH_ENV: "main"}),
        ):
            fixtures.run_cache_file(self)
            reader = policy_gh.human_reader(REPO, IDENTITY)
            self.assertTrue(reader(user(OPERATOR)))
            self.assertTrue(reader(user("org-member")))
            self.assertFalse(reader(user("outside-collab")))
        fixtures.standards_cleared(self)
        gh_unreadable = GhFake()
        gh_unreadable.rest[f"repos/{REPO}"] = {"default_branch": "main"}
        gh_unreadable.rest[f"repos/{REPO}/git/ref/heads/main"] = {
            "ref": "refs/heads/main",
            "object": {"sha": fixtures.MAIN_TIP},
        }
        gh_unreadable.rest[
            f"repos/{REPO}/contents/{policy.TRUSTED_ACTORS_PATH}?ref={fixtures.MAIN_TIP}"
        ] = 500
        gh_unreadable.rest[f"repos/{REPO}/collaborators/org-member/permission"] = {
            "permission": "write",
            "user": {"id": 555, "login": "org-member"},
        }
        gh_unreadable.rest[f"repos/{REPO}/collaborators/outside-collab/permission"] = {
            "permission": "write",
            "user": {"id": 999, "login": "outside-collab"},
        }
        gh_unreadable.rest["orgs/owner/members/org-member"] = fixtures.RawText("")
        gh_unreadable.rest["orgs/owner/members/outside-collab"] = 404
        with (
            mock.patch.object(policy_gh, "gh_capture", side_effect=gh_unreadable),
            mock.patch.dict("os.environ", {policy_gh.DEFAULT_BRANCH_ENV: "main"}),
        ):
            fixtures.run_cache_file(self)
            reader = policy_gh.human_reader(REPO, IDENTITY)
            self.assertTrue(reader(user("org-member")))
            self.assertFalse(reader(user("outside-collab")))

    def test_trusted_human_policy_direct_states(self) -> None:
        cases: list[tuple[str, dict[str, Any], frozenset[int] | None]] = [
            ("absent-copy", {}, None),
            (
                "repo-copy-humans-only",
                {
                    f"repos/{REPO}/contents/{policy.TRUSTED_ACTORS_PATH}?ref={fixtures.MAIN_TIP}": fixtures.file_payload(
                        json.dumps(
                            {
                                "version": 1,
                                "actors": [
                                    {"id": 101, "login": OPERATOR, "kind": "human"},
                                    {"id": 202, "login": IDENTITY, "kind": "app"},
                                ],
                            }
                        )
                    )
                },
                frozenset({101}),
            ),
            (
                "malformed-json",
                {
                    f"repos/{REPO}/contents/{policy.TRUSTED_ACTORS_PATH}?ref={fixtures.MAIN_TIP}": fixtures.file_payload(
                        "{not-json"
                    )
                },
                frozenset(),
            ),
            (
                "wrong-version",
                {
                    f"repos/{REPO}/contents/{policy.TRUSTED_ACTORS_PATH}?ref={fixtures.MAIN_TIP}": fixtures.file_payload(
                        json.dumps({"version": 2, "actors": []})
                    )
                },
                frozenset(),
            ),
            (
                "read-error",
                {
                    f"repos/{REPO}/contents/{policy.TRUSTED_ACTORS_PATH}?ref={fixtures.MAIN_TIP}": 500
                },
                frozenset(),
            ),
            (
                "standards-missing-file",
                {
                    f"repos/{REPO}/contents/{fixtures.TEAM_YAML}?ref={fixtures.MAIN_TIP}": fixtures.file_payload(
                        fixtures.OPTED_IN
                    ),
                    f"repos/{fixtures.STANDARDS_REPO}/git/ref/heads/main": fixtures.STANDARDS_HEAD,
                    f"repos/{fixtures.STANDARDS_REPO}/contents/{policy.STANDARDS_TRUSTED_ACTORS}?ref={fixtures.STANDARDS_SHA}": 404,
                },
                frozenset(),
            ),
        ]
        for label, extra, expected in cases:
            with self.subTest(label=label):
                fixtures.standards_cleared(self)
                gh = GhFake()
                gh.rest[f"repos/{REPO}/contents?ref={fixtures.MAIN_TIP}"] = []
                gh.rest[
                    f"repos/{fixtures.STANDARDS_REPO}/contents?ref={fixtures.STANDARDS_SHA}"
                ] = []
                gh.rest.update(extra)
                with mock.patch.object(policy_gh, "gh_capture", side_effect=gh):
                    self.assertEqual(
                        policy_standards.trusted_human_policy(REPO, fixtures.MAIN_TIP),
                        expected,
                    )

    def test_cost_decision_rejects_unlisted_admin_collaborator(self) -> None:
        link = f"https://github.com/{REPO}/pull/5#issuecomment-77"
        comment = {
            "id": 77,
            "node_id": "IC_77",
            "issue_url": f"https://api.github.com/repos/{REPO}/issues/5",
            "html_url": link,
            "created_at": "2026-10-02T00:00:00Z",
            "performed_via_github_app": None,
            "user": {"login": "outside-admin", "type": "User", "id": 999},
            "author_association": "COLLABORATOR",
            "body": (
                "**Decision recorded.** Cost: approve the larger runner for #5.\n\n"
                'Owner, verbatim: "Approve it."'
            ),
        }
        pr = {
            "number": 5,
            "created_at": "2026-10-01T00:00:00Z",
            "body": f"Decision: {link}",
            "head": {"sha": "a" * 40, "ref": "fix/cost", "repo": {"full_name": REPO}},
            "base": {"sha": "b" * 40, "ref": "main"},
        }
        gh = GhFake()
        gh.rest[f"repos/{REPO}/issues/comments/77"] = comment
        gh.graphql["PolicyCommentEdited"] = {"node": {"lastEditedAt": None}}
        with (
            mock.patch.object(policy_gh, "gh_capture", side_effect=gh),
            mock.patch("babysit_merge_policy_cost._carries", return_value=True),
        ):
            self.assertIsNone(
                policy.cost_decision(
                    REPO,
                    pr,
                    None,
                    permission=self._trusted_permission(frozenset({101}), "admin"),
                    agent_identity=IDENTITY,
                )
            )
            self.assertEqual(
                policy.cost_decision(
                    REPO,
                    pr,
                    None,
                    permission=self._trusted_permission(frozenset({999}), "admin"),
                    agent_identity=IDENTITY,
                ),
                link,
            )


class ResolveIdentity(unittest.TestCase):
    def test_equal_logins_resolve(self) -> None:
        result = policy.resolve_identity(IDENTITY, "Agent-Lanes[bot]")
        self.assertEqual((result.login, result.reason), (IDENTITY, None))

    def test_refusals(self) -> None:
        cases = {
            "unset": (None, IDENTITY, frozenset(), "agent-identity-unconfigured"),
            "blank": ("  ", IDENTITY, frozenset(), "agent-identity-unconfigured"),
            "a user login": (
                "machine-user",
                "machine-user",
                frozenset(),
                "agent-identity-invalid",
            ),
            "a shared bot": (
                "github-actions[bot]",
                "github-actions[bot]",
                frozenset(),
                "agent-identity-invalid",
            ),
            "unequal": (IDENTITY, OPERATOR, frozenset(), "acting-login-mismatch"),
            "unreadable": (IDENTITY, None, frozenset(), "acting-login-unreadable"),
            "bare slug": (
                IDENTITY,
                "agent-lanes",
                frozenset(),
                "acting-login-mismatch",
            ),
            "self login": (
                IDENTITY,
                IDENTITY,
                frozenset({IDENTITY}),
                "agent-identity-self-login",
            ),
        }
        for name, (configured, acting, selves, reason) in cases.items():
            with self.subTest(name):
                result = policy.resolve_identity(configured, acting, selves)
                self.assertEqual(result.reason, reason)


class LaneWritable(unittest.TestCase):
    def test_a_writable_ancestor_directory_is_lane_writable(self) -> None:
        import tempfile

        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp).resolve()
            target = root / "a" / "b" / "evidence.json"
            target.parent.mkdir(parents=True)
            target.write_text("[]", encoding="utf-8")
            with (
                mock.patch.object(
                    os, "access", side_effect=lambda p, _m: p == root / "a"
                ),
                mock.patch.object(os, "getuid", return_value=-1, create=True),
            ):
                self.assertTrue(policy._lane_writable(target))
            with (
                mock.patch.object(os, "access", return_value=False),
                mock.patch.object(os, "getuid", return_value=-1, create=True),
            ):
                self.assertFalse(policy._lane_writable(target))


EVALUATION = (
    "Effective promotion state (evaluation mode):\n"
    "- C2-auto-merge: bound promoted -> effective promoted\n"
    "- C3-auto-merge: bound unpromoted -> effective unpromoted\n"
)


def _file_mentions_promotion(path: pathlib.Path) -> bool:
    try:
        return "promotion_evidence_" in path.read_text(encoding="utf-8")
    except OSError:
        return False


def _host_configures_promotion() -> bool:
    managed = pathlib.Path("/etc/claude-code")
    files = [managed / "managed-settings.json", *managed.glob("managed-settings.d/*")]
    return any(_file_mentions_promotion(path) for path in files)


@unittest.skipIf(_host_configures_promotion(), "host managed settings set the options")
@needs_node
class RealResolver(unittest.TestCase):
    def setUp(self) -> None:
        import tempfile

        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        base = pathlib.Path(tmp.name).resolve()
        config = base / "config"
        scripts = config.joinpath(
            "plugins", "cache", "mkt", "source-control", "9.9.9"
        ).joinpath("skills", "babysit-loop", "scripts")
        scripts.mkdir(parents=True)
        for name in ("resolve-promotion-evidence.mjs", "operator-options.mjs"):
            shutil.copy(policy.PROMOTION_RESOLVER.parent / name, scripts / name)
        self.resolver = scripts / "resolve-promotion-evidence.mjs"
        seam = scripts / "seam.mjs"
        seam.write_text(
            'import { main } from "./resolve-promotion-evidence.mjs";\n'
            'main({ platform: "linux", uid: 1000, access: () => false, '
            "stat: () => ({ uid: 0 }) });\n",
            encoding="utf-8",
        )
        patcher = mock.patch.object(policy_shared, "PROMOTION_RESOLVER", seam)
        patcher.start()
        self.addCleanup(patcher.stop)
        self.ops = base / "ops"
        (self.ops / "probe").mkdir(parents=True)
        self.prior = {
            "cell": "C2-auto-merge",
            "event": "reverted-merge",
            "at": "2026-10-01T00:00:00Z",
        }
        self.source = self.ops / "evidence.json"
        self.source.write_text(json.dumps([self.prior]), encoding="utf-8")
        (self.ops / "binding.json").write_text("{}", encoding="utf-8")
        self.record = self.ops / "record.json"
        checker = self.ops / "checker.mjs"
        checker.write_text(
            'import { readFileSync, writeFileSync } from "node:fs";\n'
            "const evidence = process.argv[process.argv.indexOf('--evidence') + 1];\n"
            f"writeFileSync({json.dumps(str(self.record))}, JSON.stringify("
            "{ evidence, argv: process.argv.slice(2), "
            'events: JSON.parse(readFileSync(evidence, "utf8")) }));\n'
            f"process.stdout.write({json.dumps(EVALUATION)});\n",
            encoding="utf-8",
        )
        self.settings = config / "settings.json"
        options = {
            "promotion_evidence_binding": str(self.ops / "binding.json"),
            "promotion_evidence_root": str(self.ops / "probe"),
            "promotion_evidence_source": str(self.source),
            "promotion_evidence_checker": str(checker),
        }
        self.settings.write_text(
            json.dumps({"pluginConfigs": {"source-control@mkt": {"options": options}}}),
            encoding="utf-8",
        )
        self.checkout = base / "checkout"
        self.checkout.mkdir()

    def read(self, **kwargs: Any) -> Any:
        arguments: dict[str, Any] = {
            "checkout": self.checkout,
            "window_start": None,
            "worktrees": lambda _c: [str(self.checkout)],
            "writable": lambda _p: False,
        }
        return policy.read_promotion(**(arguments | kwargs))

    def seen(self) -> dict[str, Any]:
        return json.loads(self.record.read_text(encoding="utf-8"))

    def test_the_resolver_promotes_from_the_operator_settings(self) -> None:
        result = self.read()
        self.assertIsNone(result.reason)
        self.assertTrue(result.promoted("C2"))
        self.assertFalse(result.promoted("C3"))
        self.assertEqual(self.seen()["evidence"], str(self.source))

    def test_operator_credential_roots_reach_the_checker(self) -> None:
        self.read()
        self.assertNotIn("--credential-roots", self.seen()["argv"])
        settings = json.loads(self.settings.read_text(encoding="utf-8"))
        options = settings["pluginConfigs"]["source-control@mkt"]["options"]
        options["promotion_evidence_credential_roots"] = "/srv/probe-creds"
        self.settings.write_text(json.dumps(settings), encoding="utf-8")
        result = self.read()
        self.assertIsNone(result.reason)
        self.assertEqual(
            self.seen()["argv"][-2:], ["--credential-roots", "/srv/probe-creds"]
        )

    def bound_and_sidecar(self, age: timedelta) -> str:
        import hashlib

        settings = json.loads(self.settings.read_text(encoding="utf-8"))
        options = settings["pluginConfigs"]["source-control@mkt"]["options"]
        options["promotion_evidence_max_age_hours"] = "24"
        self.settings.write_text(json.dumps(settings), encoding="utf-8")
        generated = (
            (datetime.now(UTC) - age)
            .isoformat(timespec="milliseconds")
            .replace("+00:00", "Z")
        )
        digest = hashlib.sha256(self.source.read_bytes()).hexdigest()
        (self.ops / "evidence.meta.json").write_text(
            json.dumps({"generated_at": generated, "sha256": digest}),
            encoding="utf-8",
        )
        return generated

    def test_a_demotion_restarts_the_window_at_its_creation(self) -> None:
        start = datetime(2026, 10, 11, 7, 0, 0, 500000, tzinfo=UTC)
        self.bound_and_sidecar(timedelta(hours=1))
        result = self.read(window_start=start)
        self.assertIsNone(result.reason)
        seen = self.seen()
        self.assertNotEqual(seen["evidence"], str(self.source))
        self.assertEqual(
            seen["events"],
            [
                self.prior,
                *(
                    {"cell": c, "event": "gate-failure", "at": "2026-10-11T07:00:01Z"}
                    for c in policy.PROMOTABLE_CELLS
                ),
            ],
        )

    def test_a_re_earn_from_stale_evidence_promotes_nothing(self) -> None:
        start = datetime(2026, 10, 11, 7, 0, 0, tzinfo=UTC)
        generated = self.bound_and_sidecar(timedelta(hours=25))
        result = self.read(window_start=start)
        self.assertEqual(
            result.reason,
            f"promotion_evidence_source {self.source} is stale: generated_at "
            f"{generated} is older than promotion_evidence_max_age_hours 24",
        )
        self.assertFalse(result.promoted("C2"))

    def test_a_surface_in_a_sibling_worktree_refuses(self) -> None:
        result = self.read(worktrees=lambda _c: [str(self.checkout), str(self.ops)])
        self.assertRegex(result.reason or "", "is inside")
        self.assertFalse(result.promoted("C2"))

    def test_a_lane_writable_value_or_settings_file_refuses(self) -> None:
        self.assertEqual(
            self.read(writable=policy._lane_writable).reason,
            "evidence-lane-writable:promotion_evidence_binding",
        )
        only_settings = self.read(writable=lambda p: p == self.settings)
        self.assertEqual(
            only_settings.reason, "settings-lane-writable:promotion_evidence_binding"
        )
        checker = self.ops / "checker.mjs"
        self.assertEqual(
            self.read(writable=lambda p: p == checker).reason,
            "evidence-lane-writable:promotion_evidence_checker",
        )

    def test_the_resolver_itself_refuses_a_lane_writable_surface(self) -> None:
        with mock.patch.object(policy_shared, "PROMOTION_RESOLVER", self.resolver):
            result = self.read()
        self.assertEqual(
            result.reason,
            "writability-unverifiable-on-win32"
            if sys.platform == "win32"
            else "lane-writable:promotion_evidence_checker",
        )
        self.assertFalse(result.promoted("C2"))


class ReadPromotion(unittest.TestCase):
    CELLS: ClassVar[dict[str, Any]] = {
        c: {"effective": "promoted"} for c in policy.PROMOTABLE_CELLS
    }

    def answer(
        self, cells: dict[str, Any] | None = None, **extra_options: Any
    ) -> dict[str, Any]:
        options = {
            o: {"value": f"/opt/p/{o}", "scope": "managed", "file": "/etc/m.json"}
            for o in policy.PROMOTION_OPTIONS
        }
        return {
            "failClosedReason": None,
            "options": options | extra_options,
            "cells": cells or self.CELLS,
        }

    def run_resolver(
        self, payload: dict[str, Any] | None = None, **kwargs: Any
    ) -> tuple[Any, list[list[str]]]:
        seen: list[list[str]] = []

        def fake_run(argv: list[str], _options: Any) -> Any:
            seen.append(argv)
            answer = payload or self.answer()
            return subprocess.CompletedProcess(argv, 0, json.dumps(answer), "")

        arguments: dict[str, Any] = {
            "checkout": pathlib.Path("/w/main"),
            "window_start": None,
            "worktrees": lambda _c: [],
            "writable": lambda _p: False,
        }
        with mock.patch.object(policy_gh, "run_command", fake_run):
            result = policy.read_promotion(**(arguments | kwargs))
        return result, seen

    def test_every_worktree_is_a_root_the_resolver_refuses(self) -> None:
        roots = ["/w/main", "/w/sibling"]
        _, seen = self.run_resolver(worktrees=lambda _c: roots)
        argv = seen[0]
        passed = [argv[i + 1] for i, a in enumerate(argv) if a == "--worktree-root"]
        self.assertEqual(passed, roots)

    def test_unlisted_worktrees_promote_nothing(self) -> None:
        result, seen = self.run_resolver(worktrees=lambda _c: None)
        self.assertEqual(result.reason, "worktrees-unreadable")
        self.assertEqual(seen, [])

    def test_worktree_roots_come_from_git(self) -> None:
        proc = subprocess.CompletedProcess(
            [],
            0,
            "worktree /w/main\nHEAD abc\nbranch refs/heads/main\n\n"
            "worktree /w/side\nHEAD def\ndetached\n",
            "",
        )
        with mock.patch.object(policy_gh, "run_command", return_value=proc):
            self.assertEqual(
                policy.worktree_roots(pathlib.Path("/w/main")), ["/w/main", "/w/side"]
            )
        failed = subprocess.CompletedProcess([], 128, "", "not a git repository")
        with mock.patch.object(policy_gh, "run_command", return_value=failed):
            self.assertIsNone(policy.worktree_roots(pathlib.Path("/w/main")))

    def test_credential_roots_check_only_their_settings_file(self) -> None:
        absent = "/nonexistent-probe-host/creds"
        creds_file = "/etc/claude-code/managed-settings.d/20-creds.json"
        payload = self.answer(
            promotion_evidence_credential_roots={
                "value": absent,
                "scope": "managed",
                "file": creds_file,
            }
        )

        def writable(path: pathlib.Path) -> bool:
            if path == pathlib.Path(absent):
                return policy._lane_writable(path)
            return path == pathlib.Path(creds_file)

        result, _ = self.run_resolver(payload, writable=writable)
        self.assertEqual(
            result.reason, "settings-lane-writable:promotion_evidence_credential_roots"
        )
        result, _ = self.run_resolver(
            payload,
            writable=lambda p: (
                policy._lane_writable(p) if p == pathlib.Path(absent) else False
            ),
        )
        self.assertIsNone(result.reason)
        self.assertTrue(result.promoted("C3"))

    def test_the_age_bound_checks_only_its_settings_file(self) -> None:
        bound_file = "/etc/claude-code/managed-settings.d/30-age.json"
        payload = self.answer(
            promotion_evidence_max_age_hours={
                "value": "24",
                "scope": "managed",
                "file": bound_file,
            }
        )
        result, _ = self.run_resolver(
            payload, writable=lambda p: p == pathlib.Path(bound_file)
        )
        self.assertEqual(
            result.reason, "settings-lane-writable:promotion_evidence_max_age_hours"
        )
        result, _ = self.run_resolver(payload, writable=lambda _p: False)
        self.assertIsNone(result.reason)
        self.assertTrue(result.promoted("C3"))

    def test_unset_credential_roots_are_not_a_refusal(self) -> None:
        result, _ = self.run_resolver()
        self.assertIsNone(result.reason)
        unfiled = self.answer(
            promotion_evidence_credential_roots={"value": "/srv/probe-creds"}
        )
        result, _ = self.run_resolver(unfiled)
        self.assertEqual(
            result.reason, "option-unreported:promotion_evidence_credential_roots"
        )

    def test_an_unreported_option_refuses(self) -> None:
        payload = {"failClosedReason": None, "options": {}, "cells": self.CELLS}
        result, _ = self.run_resolver(payload)
        self.assertEqual(result.reason, "option-unreported:promotion_evidence_binding")
        self.assertFalse(result.promoted("C2"))

    def test_only_an_on_rung_is_promoted(self) -> None:
        result, _ = self.run_resolver()
        self.assertTrue(result.promoted("C2"))
        self.assertTrue(result.promoted("C3"))
        self.assertTrue(result.promoted("merge"))
        self.assertTrue(result.promoted("merge-reviewed"))
        for other in ("off", None, "C1", "C4", "C5"):
            self.assertFalse(result.promoted(other))

    def test_each_rung_needs_its_own_cells(self) -> None:
        cells = self.CELLS | {"C3-ai-review-blocking": {"effective": "unpromoted"}}
        result, _ = self.run_resolver(self.answer(cells))
        self.assertTrue(result.promoted("C2"))
        self.assertFalse(result.promoted("C3"))
        self.assertTrue(result.promoted("merge"))
        self.assertFalse(result.promoted("merge-reviewed"))
        cells = self.CELLS | {"C2-auto-merge": {"effective": "unpromoted"}}
        result, _ = self.run_resolver(self.answer(cells))
        self.assertFalse(result.promoted("C2"))
        self.assertFalse(result.promoted("C3"))

    def test_a_fail_closed_resolver_promotes_nothing(self) -> None:
        payload = {"failClosedReason": "checker exited 1", "cells": {}}
        result, _ = self.run_resolver(payload)
        self.assertEqual(result.reason, "checker exited 1")
        self.assertFalse(result.promoted("C2"))


def setUpModule() -> None:
    fixtures.start_policy_module()


def tearDownModule() -> None:
    fixtures.stop_policy_module()
