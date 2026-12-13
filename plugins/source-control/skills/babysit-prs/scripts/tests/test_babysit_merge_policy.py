# test-scope: plugins/source-control/lib/parse-concern-value.sh
"""The unattended merge policy readers.

Every reader fails closed: an unreadable answer is off, refuse or not clear,
never permissive. Each expected value below comes from the plan's Design
(threads T3, T4, T5, T8, T9, T10, T12, T13, T15, the "Human" definition, and
rows D6, D20, D23) or, for bash resolution, from `lib/exec-bash.mjs`'s
documented Windows rules. GitHub is stubbed at the one gh seam
(`babysit_gh.gh_capture`, imported into the policy module); the YAML reader is
the real shared copy run through bash.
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
from datetime import UTC, datetime, timedelta
from typing import Any
from unittest import mock
from urllib.parse import unquote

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
os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_gh  # noqa: E402
import babysit_merge_policy as policy  # noqa: E402  (follows the git-env clear above)
import babysit_merge_policy_config as policy_config  # noqa: E402
import babysit_merge_policy_config_read as config_read  # noqa: E402
import babysit_merge_policy_models as policy_models  # noqa: E402
import babysit_merge_policy_types as policy_types  # noqa: E402
import babysit_postmerge  # noqa: E402
from tests.node_gate import needs_node  # noqa: E402

FLOOR_ROWS = policy.floor_paths_in(
    (
        pathlib.Path(__file__).resolve().parents[6]
        / "docs/conventions/pr-pipeline.yaml"
    ).read_text(encoding="utf-8")
)
REPO_FLOOR = policy.floor_for(FLOOR_ROWS)


REPO = "owner/repo"
SHA = "a" * 40
IDENTITY = "agent-lanes[bot]"
RETIRED_POLICY_COPY = ".github/standards/dependabot-policy/policy.json"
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
SOURCE_CONTROL = "babysit_loop_merge: c2-mechanical\n"
TEAM_YAML = "docs/conventions/source-control.yaml"
RETIRED_SOURCE_CONTROL = ".claude/source-control.md"
TRACKER_YAML = policy.tracker_binding.YAML_PATH
UNSET_YAML = (TEAM_YAML, policy.tracker_binding.YAML_PATH)
STANDARDS_SHA = "5" * 40
STANDARDS_REPO = "example-org/standards"
OPTED_IN = (
    f"trusted_actors_source: standards\n{policy.STANDARDS_REPO_KEY}: {STANDARDS_REPO}\n"
)
STANDARDS_HEAD = {"ref": "refs/heads/main", "object": {"sha": STANDARDS_SHA}}
dependabot = policy.dependabot
NAMES_STANDARDS = f"{policy.STANDARDS_REPO_KEY}: {STANDARDS_REPO}\n"
NEXT_STANDARDS_REPO = "example-org/standards-next"


def standards_cleared(case: unittest.TestCase) -> None:
    for cache in ("_READS_STANDARDS", "_STANDARDS_SHA", "_STANDARDS_TEXT"):
        case.enterContext(
            mock.patch.object(policy, cache, type(getattr(policy, cache))())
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
    """A REST answer gh prints as it is: a raw-media-type file read."""


class Answers(list):
    """REST answers given one per call, in order; the last repeats."""


TIMEOUT = object()


class GhFake:
    """A gh seam answering REST endpoints and named GraphQL operations.

    `rest` maps an endpoint to a payload, a `RawText` printed as it is, or to
    an int HTTP status for a failure. `graphql` maps an operation name to a payload or to a callable of
    the query's string variables, which may return a whole gh result. Any other call fails the test,
    except a read of a `UNSET_YAML` file no test set: that file is absent from a readable tree.
    """

    def __init__(self) -> None:
        self.rest: dict[str, Any] = {}
        self.graphql: dict[str, Any] = {}
        self.calls: list[list[str]] = []

    def __call__(self, args: list[str], **_: Any) -> subprocess.CompletedProcess[str]:
        self.calls.append(args)
        if args[:2] == ["api", "graphql"]:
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
                    if isinstance(got, subprocess.CompletedProcess):
                        return got
                    return ok({"data": got})
            raise AssertionError(f"unexpected graphql call: {query[:80]}")
        endpoint = args[1]
        if endpoint not in self.rest:
            for unset in UNSET_YAML:
                prefix, _, ref = endpoint.partition(f"/contents/{unset}?ref=")
                if ref:
                    self.rest.setdefault(f"{prefix}/contents?ref={ref}", [])
                    return http_error(404)
            raise AssertionError(f"unexpected gh call: {args}")
        answer = self.rest[endpoint]
        if isinstance(answer, Answers):
            answer = answer.pop(0) if len(answer) > 1 else answer[0]
        if answer is TIMEOUT:
            raise RuntimeError(f"gh api {endpoint} timed out after 60s")
        if isinstance(answer, int):
            return http_error(answer)
        if isinstance(answer, RawText):
            return subprocess.CompletedProcess([], 0, str(answer), "")
        return ok([answer] if "--paginate" in args else answer)

    def install(self, case: unittest.TestCase) -> GhFake:
        patcher = mock.patch.object(policy, "gh_capture", self)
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


class ResolveBash(unittest.TestCase):
    """`lib/exec-bash.mjs`'s candidate order and refusals, ported to Python."""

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


class ReadConfigAt(unittest.TestCase):
    def test_reads_the_merge_block_at_the_base_sha(self) -> None:
        gh = config_fake(self, PIPELINE)
        config = policy.read_config_at(REPO, SHA)
        self.assertEqual(config.rung, "C2")
        self.assertEqual(config.authority, "local-babysit")
        self.assertEqual(config.agent_identity, IDENTITY)
        self.assertEqual(config.max_changed_lines, 200)
        self.assertEqual(
            config.denied_paths, (".github/**", "docs/conventions/pr-pipeline.yaml")
        )
        self.assertEqual(config.loop_merge, "c2-mechanical")
        self.assertIsNone(config.error)
        self.assertIn(
            ["api", f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={SHA}"], gh.calls
        )

    def test_a_cap_over_the_ceiling_fails_closed_at_one(self) -> None:
        over = policy.MAX_IN_FLIGHT_CEILING + 1
        config_fake(
            self, PIPELINE.replace("merge:\n", f"merge:\n  max-in-flight: {over}\n")
        )
        head = policy.read_config_at(REPO, SHA)
        self.assertEqual(
            policy._run_max_in_flight(REPO, "main", SHA, head, shared=False),
            (1, "default-branch"),
        )
        self.assertTrue(any(str(over) in note for note in head.notes))
        base = dataclasses.replace(head, max_in_flight=10, notes=())
        self.assertEqual(policy.stricter_config(base, head).max_in_flight, 1)

    def test_max_in_flight_defaults_to_one_and_reads_a_count(self) -> None:
        for text, expected, noted in (
            (PIPELINE, 1, False),
            (PIPELINE.replace("merge:\n", "merge:\n  max-in-flight: 5\n"), 5, False),
            (PIPELINE.replace("merge:\n", "merge:\n  max-in-flight: 0\n"), 1, True),
            (
                PIPELINE.replace(
                    "merge:\n",
                    f"merge:\n  max-in-flight: {policy.MAX_IN_FLIGHT_CEILING}\n",
                ),
                policy.MAX_IN_FLIGHT_CEILING,
                False,
            ),
            (
                PIPELINE.replace(
                    "merge:\n",
                    f"merge:\n  max-in-flight: {policy.MAX_IN_FLIGHT_CEILING + 1}\n",
                ),
                1,
                True,
            ),
            (PIPELINE.replace("merge:\n", "merge:\n  max-in-flight: two\n"), 1, True),
        ):
            with self.subTest(expected=expected, noted=noted):
                config_fake(self, text)
                config = policy.read_config_at(REPO, SHA)
                self.assertEqual(config.max_in_flight, expected)
                self.assertEqual(config.rung, "C2")
                self.assertEqual(any("max-in-flight" in n for n in config.notes), noted)

    def test_max_queue_ejections_defaults_to_two_and_reads_a_count(self) -> None:
        def with_cap(value: str) -> str:
            return PIPELINE.replace(
                "merge:\n", f"merge:\n  max-queue-ejections: {value}\n"
            )

        for text, expected, noted in (
            (PIPELINE, 2, False),
            (with_cap("3"), 3, False),
            (with_cap(str(policy.MAX_QUEUE_EJECTIONS_LIMIT)), 20, False),
            (with_cap("0"), 2, True),
            (with_cap(str(policy.MAX_QUEUE_EJECTIONS_LIMIT + 1)), 2, True),
            (with_cap("two"), 2, True),
        ):
            with self.subTest(text=text):
                config_fake(self, text)
                config = policy.read_config_at(REPO, SHA)
                self.assertEqual(config.max_queue_ejections, expected)
                self.assertEqual(config.rung, "C2")
                self.assertEqual(
                    any("max-queue-ejections" in n for n in config.notes), noted
                )

    def test_queue_ejection_infra_causes_default_to_every_cause(self) -> None:
        def with_causes(value: str) -> str:
            return PIPELINE.replace(
                "merge:\n", f"merge:\n  queue-ejection-infra-causes: {value}\n"
            )

        every = policy.QUEUE_EJECTION_INFRA_CAUSES
        for text, expected, noted in (
            (PIPELINE, every, False),
            (
                with_causes("[kill-switch, rate-limit]"),
                ("kill-switch", "rate-limit"),
                False,
            ),
            (with_causes("[]"), (), False),
            (with_causes("[rate-limit, flaky]"), ("rate-limit",), True),
        ):
            with self.subTest(text=text):
                config_fake(self, text)
                config = policy.read_config_at(REPO, SHA)
                self.assertEqual(config.queue_ejection_infra_causes, expected)
                self.assertEqual(config.rung, "C2")
                self.assertEqual(
                    any("queue-ejection-infra-causes" in n for n in config.notes),
                    noted,
                )

    def test_max_verify_fails_defaults_to_three_and_a_bad_value_is_one(
        self,
    ) -> None:
        def with_cap(value: str) -> str:
            return PIPELINE.replace(
                "merge:\n", f"merge:\n  max-verify-fails: {value}\n"
            )

        for text, expected, noted in (
            (PIPELINE, 3, False),
            (with_cap("1"), 1, False),
            (with_cap("5"), 5, False),
            (with_cap("0"), 1, True),
            (with_cap("-3"), 1, True),
            (with_cap("three"), 1, True),
            (with_cap("''"), 1, True),
            (with_cap("[]"), 1, True),
            (with_cap("[3]"), 1, True),
            (with_cap(""), 1, True),
            (with_cap("\n    a: 1"), 1, True),
            (with_cap("\n    - 3"), 1, True),
            (
                PIPELINE.replace(
                    "diff-check:\n", "diff-check:\n    max-verify-fails:\n"
                ),
                3,
                False,
            ),
        ):
            with self.subTest(text=text):
                config_fake(self, text)
                config = policy.read_config_at(REPO, SHA)
                self.assertEqual(config.max_verify_fails, expected)
                self.assertEqual(config.rung, "C2")
                self.assertEqual(
                    any("max-verify-fails" in n for n in config.notes), noted
                )

    def test_earlier_fail_supersede_defaults_to_latest_pass_and_a_bad_value_carries(
        self,
    ) -> None:
        def with_mode(value: str) -> str:
            return PIPELINE.replace(
                "merge:\n", f"merge:\n  earlier-fail-supersede: {value}\n"
            )

        for text, expected, noted in (
            (PIPELINE, "latest-pass", False),
            (with_mode("latest-pass"), "latest-pass", False),
            (with_mode("same-change-carries"), "same-change-carries", False),
            (with_mode("carry"), "same-change-carries", True),
            (with_mode("[latest-pass]"), "same-change-carries", True),
        ):
            with self.subTest(text=text):
                config_fake(self, text)
                config = policy.read_config_at(REPO, SHA)
                self.assertEqual(config.earlier_fail_supersede, expected)
                self.assertEqual(
                    any("earlier-fail-supersede" in n for n in config.notes), noted
                )

    def test_verify_cap_attempts_defaults_to_one_and_a_bad_value_is_zero(
        self,
    ) -> None:
        def with_attempts(value: str) -> str:
            return PIPELINE.replace(
                "merge:\n", f"merge:\n  verify-cap-attempts: {value}\n"
            )

        for text, expected, noted in (
            (PIPELINE, 1, False),
            (with_attempts("0"), 0, False),
            (with_attempts("2"), 2, False),
            (with_attempts("-1"), 0, True),
            (with_attempts("one"), 0, True),
            (with_attempts("''"), 0, True),
            (with_attempts("[1]"), 0, True),
        ):
            with self.subTest(text=text):
                config_fake(self, text)
                config = policy.read_config_at(REPO, SHA)
                self.assertEqual(config.verify_cap_attempts, expected)
                self.assertEqual(
                    any("verify-cap-attempts" in n for n in config.notes), noted
                )

    def test_a_flow_mapping_max_verify_fails_turns_the_lane_off(self) -> None:
        for value in ("{}", "{a: 1}"):
            with self.subTest(value=value):
                config_fake(
                    self,
                    PIPELINE.replace(
                        "merge:\n", f"merge:\n  max-verify-fails: {value}\n"
                    ),
                )
                config = policy.read_config_at(REPO, SHA)
                self.assertEqual(
                    (config.rung, config.error), ("off", "config-parse-error")
                )

    def test_risk_escalation_minutes_defaults_to_sixty_and_reads_minutes(
        self,
    ) -> None:
        def with_minutes(value: str) -> str:
            return PIPELINE.replace(
                "merge:\n", f"merge:\n  risk-escalation-minutes: {value}\n"
            )

        for text, expected, noted in (
            (PIPELINE, 60, False),
            (with_minutes("0"), 0, False),
            (with_minutes("90"), 90, False),
            (with_minutes("-5"), 60, True),
            (with_minutes("an hour"), 60, True),
        ):
            with self.subTest(text=text):
                config_fake(self, text)
                config = policy.read_config_at(REPO, SHA)
                self.assertEqual(config.risk_escalation_minutes, expected)
                self.assertEqual(config.rung, "C2")
                self.assertEqual(
                    any("risk-escalation-minutes" in n for n in config.notes), noted
                )

    def test_check_inputs_reads_a_path_list_and_is_empty_when_absent(self) -> None:
        listed = PIPELINE.replace(
            "merge:\n",
            "merge:\n  check-inputs:\n    - scripts/shared-copies.txt\n"
            "    - scripts/docs-only-paths.txt\n",
        )
        for text, expected in (
            (PIPELINE, ()),
            (listed, ("scripts/shared-copies.txt", "scripts/docs-only-paths.txt")),
        ):
            with self.subTest(expected=expected):
                config_fake(self, text)
                self.assertEqual(
                    policy.read_config_at(REPO, SHA).check_inputs, expected
                )

    def test_a_parse_error_is_off(self) -> None:
        config_fake(self, "merge:\n  rung: [C2\n")
        config = policy.read_config_at(REPO, SHA)
        self.assertEqual(config.rung, "off")
        self.assertEqual(config.error, "config-parse-error")
        self.assertIsNone(config.agent_identity)

    def test_an_absent_file_is_rung_off_and_no_authority(self) -> None:
        config_fake(self, None)
        config = policy.read_config_at(REPO, SHA)
        self.assertEqual(
            (config.rung, config.authority, config.error), ("off", None, None)
        )

    def test_an_unknown_rung_is_off(self) -> None:
        config_fake(self, "merge:\n  rung: C4\n")
        self.assertEqual(policy.read_config_at(REPO, SHA).rung, "off")

    def test_a_rung_name_and_its_code_read_as_the_same_rung(self) -> None:
        for value, expected in (
            ("off", "off"),
            ("merge", "C2"),
            ("C2", "C2"),
            ("merge-reviewed", "C3"),
            ("C3", "C3"),
        ):
            with self.subTest(value=value):
                config_fake(self, f"merge:\n  rung: {value}\n")
                config = policy.read_config_at(REPO, SHA)
                self.assertEqual((config.rung, config.notes), (expected, ()))

    def test_a_value_with_a_line_separator_is_a_parse_error(self) -> None:
        for char in ("\u0085", "\u2028", "\x0b", "\x1c"):
            with self.subTest(char=repr(char)):
                config_fake(
                    self, f'merge:\n  rung: C2\n  authority: "pr-merge{char}x"\n'
                )
                config = policy.read_config_at(REPO, SHA)
                self.assertEqual(
                    (config.rung, config.error), ("off", "config-parse-error")
                )

    def test_a_max_changed_lines_that_is_not_a_count_is_off(self) -> None:
        for value in ("lots", "²", "-5"):
            with self.subTest(value=value):
                text = f"merge:\n  rung: C2\n  diff-check:\n    max-changed-lines: {value}\n"
                config_fake(self, text)
                config = policy.read_config_at(REPO, SHA)
                self.assertEqual((config.rung, config.max_changed_lines), ("off", None))
                self.assertTrue(config.notes)

    def test_a_hidden_file_raises(self) -> None:
        gh = config_fake(self, None)
        gh.rest[f"repos/{REPO}/contents?ref={SHA}"] = 404
        with self.assertRaises(policy.PolicyReadError):
            policy.read_config_at(REPO, SHA)

    def test_a_failed_read_raises(self) -> None:
        config_fake(self, 502)
        with self.assertRaises(policy.PolicyReadError):
            policy.read_config_at(REPO, SHA)

    def test_a_sha_that_is_not_forty_hex_raises_before_any_call(self) -> None:
        gh = config_fake(self, PIPELINE)
        with self.assertRaises(policy.PolicyReadError):
            policy.read_config_at(REPO, "main")
        self.assertEqual(gh.calls, [])

    def serve_retired_file(self, gh: GhFake, text: str | int) -> list[str]:
        """Serve `text` at the retired `.claude/source-control.md`; the call
        a read of it would make."""
        endpoint = f"repos/{REPO}/contents/{RETIRED_SOURCE_CONTROL}?ref={SHA}"
        gh.rest[endpoint] = text if isinstance(text, int) else file_payload(text)
        return ["api", endpoint]

    def test_the_team_yaml_sets_the_rung_by_itself(self) -> None:
        for team, expected in (
            ("babysit_loop_merge: human-only\n", "human-only"),
            ("babysit_loop_merge: c2-mechanical\n", "c2-mechanical"),
            ("babysit_loop_merge: c3-autonomous\n", "c3-autonomous"),
            ("babysit_loop_stop_mode: standing\n", None),
            (None, None),
        ):
            with self.subTest(team=team):
                config_fake(self, PIPELINE, team)
                config = policy.read_config_at(REPO, SHA)
                self.assertEqual(config.loop_merge, expected)
                self.assertEqual(config.notes, ())

    def test_the_retired_legacy_file_changes_nothing(self) -> None:
        for team, expected in (
            ("babysit_loop_merge: c3-autonomous\n", "c3-autonomous"),
            ("babysit_loop_merge: human-only\n", "human-only"),
            ("babysit_loop_stop_mode: standing\n", None),
            (None, None),
        ):
            for legacy in (
                "## babysit_loop_merge\n\nhuman-only\n",
                "## babysit_loop_merge\n\nfull-autonomy\n",
                "## babysit_loop_merge\n\nc2-mechanical\n\n"
                "## babysit_loop_merge\n\nfull-autonomy\n",
                "## babysit_loop_merge\n\n## next\n",
                502,
            ):
                with self.subTest(team=team, legacy=legacy):
                    gh = config_fake(self, PIPELINE, team)
                    retired_call = self.serve_retired_file(gh, legacy)
                    config = policy.read_config_at(REPO, SHA)
                    self.assertEqual(config.loop_merge, expected)
                    self.assertEqual(config.notes, ())
                    self.assertNotIn(retired_call, gh.calls)

    def test_the_effective_rung_follows_the_team_yaml_alone(self) -> None:
        for team, expected in (
            ("babysit_loop_merge: c2-mechanical\n", "C2"),
            ("babysit_loop_merge: human-only\n", "off"),
            ("babysit_loop_merge: c3-autonomous\n", "C3"),
            (None, "off"),
        ):
            with self.subTest(team=team):
                gh = config_fake(self, "merge:\n  rung: C3\n", team)
                self.serve_retired_file(gh, "## babysit_loop_merge\n\nhuman-only\n")
                config = policy.read_config_at(REPO, SHA)
                effective = policy.effective_rung(
                    config_rung=config.rung,
                    loop_merge=config.loop_merge,
                    cap=None,
                    demoted=False,
                )
                self.assertEqual(effective.rung, expected)

    def test_an_untrustworthy_team_yaml_holds_the_gate(self) -> None:
        for team, noted in (
            ("babysit_loop_merge: {a: b}\n", "rejects it"),
            ("babysit_loop_merge:\n  - human-only\n", "not a scalar value"),
            ("babysit_loop_merge: c3-this-run\n", "not a known value"),
            (502, "unreadable"),
        ):
            with self.subTest(team=team):
                gh = config_fake(self, PIPELINE, team)
                self.serve_retired_file(gh, "## babysit_loop_merge\n\nc2-mechanical\n")
                config = policy.read_config_at(REPO, SHA)
                self.assertIsNone(config.loop_merge)
                self.assertTrue(any(noted in n for n in config.notes), config.notes)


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
        org_vars = [{"name": "FACTORY_REVIEW_DISABLED", "value": "false"}]
        if org is not None:
            org_vars.append({"name": "FACTORY_LANES_ENABLED", "value": org})
        gh.rest[f"repos/{REPO}/actions/organization-variables?per_page=100"] = {
            "total_count": len(org_vars),
            "variables": org_vars,
        }
        gh.rest[f"{self.VARS}/FACTORY_LANES_REPO_ENABLED"] = (
            repo
            if isinstance(repo, int)
            else {"name": "FACTORY_LANES_REPO_ENABLED", "value": repo}
        )
        gh.rest[f"{self.VARS}/FACTORY_LANES_ENABLED"] = (
            shadow
            if isinstance(shadow, int)
            else {"name": "FACTORY_LANES_ENABLED", "value": shadow}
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
        def broken(login: str) -> str:
            raise policy.PolicyReadError("permission read failed")

        self.assertFalse(
            policy.is_human(
                user(OPERATOR), repo=REPO, agent_identity=IDENTITY, permission=broken
            )
        )


FAILED_HEAD = "b" * 40
GREEN_HEAD = "c" * 40
MAIN_TIP = "d" * 40
GREEN_RUNS_PATH = f"repos/{REPO}/actions/workflows/pr-require-checks.yml/runs"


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


def lift_answer(
    references: list[dict[str, Any]] = (),
    pull: dict[str, Any] | None = None,
    comments: list[dict[str, Any]] = (),
    reference: dict[str, Any] | None = None,
) -> dict[str, Any]:
    issue = {
        "timelineItems": {
            "pageInfo": {"hasNextPage": False},
            "nodes": [
                {"actor": bot("agent-lanes"), "referencedAt": "2026-10-13T08:00:00Z"}
                | (reference or {})
                | {"source": p}
                for p in references
            ],
        },
        "comments": {"pageInfo": {"hasNextPage": False}, "nodes": list(comments)},
    }
    return {"repository": {"issue": issue} | ({"pullRequest": pull} if pull else {})}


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
        nodes = []
        if variables["a"] == IDENTITY:
            nodes = [
                {
                    "number": 9,
                    "body": record["body"],
                    "lastEditedAt": issue.get("lastEditedAt"),
                }
            ]
        page = {"pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": nodes}
        return {"repository": {"issues": page}}

    gh.graphql["PolicyIssuesByAuthor"] = by_author
    gh.graphql["PolicyDemotionRecords"] = {"repository": {"i9": record}}
    gh.graphql["PolicyDemotionRecord"] = {"repository": {"issue": record}}
    gh.graphql["PolicyRecordLift"] = lift_answer()
    for listing in later_spans():
        gh.rest[listing] = {"workflow_runs": []}
    gh.rest[SCHEDULE_RUNS] = gh.rest[DISPATCH_RUNS] = {"workflow_runs": []}
    return gh


NOW = policy.datetime.fromisoformat("2026-11-02T12:00:00Z")


def later_spans() -> list[str]:
    start = policy.datetime.fromisoformat("2026-10-12T10:00:00Z")
    stamp = lambda t: t.strftime("%Y-%m-%dT%H:%M:%SZ")  # noqa: E731
    out = []
    for span in range(1, policy.GREEN_SPANS):
        since = start + span * policy.GREEN_SPAN
        if since > NOW:
            break
        for event in ("schedule", "workflow_dispatch"):
            out.append(
                green_runs(
                    event, since=stamp(since), until=stamp(since + policy.GREEN_SPAN)
                )
            )
    return out


def read_demotion() -> Any:
    return policy.read_demotion(
        REPO, agent_identity=IDENTITY, permission=HUMANS, now=NOW
    )


class ReadDemotion(unittest.TestCase):
    def test_closed_directly_by_a_human_with_no_non_human_edit_is_clear(self) -> None:
        demotion_fake(self)
        result = read_demotion()
        self.assertFalse(result.active, result.reason)
        self.assertEqual(result.records, (9,))
        self.assertEqual(
            (result.newest_created, result.cleared_at),
            (
                policy.datetime.fromisoformat("2026-10-12T10:00:00Z"),
                policy.datetime.fromisoformat("2026-10-12T12:00:00Z"),
            ),
        )

    def test_a_cleared_record_without_a_close_time_is_off(self) -> None:
        demotion_fake(
            self,
            timelineItems={"nodes": [{"actor": user(OPERATOR), "closer": None}]},
        )
        result = read_demotion()
        self.assertTrue(result.active)
        self.assertTrue(result.reason.startswith("demotion-unreadable"), result.reason)

    def test_no_record_has_no_window_restart(self) -> None:
        gh = demotion_fake(self)
        empty = {"pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": []}
        gh.graphql["PolicyIssuesByAuthor"] = {"repository": {"issues": empty}}
        result = read_demotion()
        self.assertEqual(
            (result.active, result.newest_created, result.cleared_at),
            (False, None, None),
        )

    def test_open_is_off(self) -> None:
        demotion_fake(self, state="OPEN", timelineItems={"nodes": []})
        self.assertTrue(read_demotion().active)

    def test_closed_by_the_identity_is_off(self) -> None:
        demotion_fake(
            self,
            timelineItems={"nodes": [{"actor": bot("agent-lanes"), "closer": None}]},
        )
        self.assertTrue(read_demotion().active)

    def test_closed_by_a_pull_request_reference_is_off(self) -> None:
        demotion_fake(
            self,
            timelineItems={
                "nodes": [
                    {"actor": user(OPERATOR), "closer": {"__typename": "PullRequest"}}
                ]
            },
        )
        self.assertTrue(read_demotion().active)

    def test_issues_past_the_page_limit_are_off(self) -> None:
        gh = demotion_fake(self)
        page = {"pageInfo": {"hasNextPage": True, "endCursor": "next"}, "nodes": []}
        gh.graphql["PolicyIssuesByAuthor"] = {"repository": {"issues": page}}
        result = read_demotion()
        self.assertTrue(result.active)
        self.assertIn(f"more than {policy.ISSUES_PAGE_LIMIT} pages", result.reason)

    def test_marker_beyond_a_truncated_edit_history_is_off(self) -> None:
        edit = {"editedAt": "2026-10-12T11:00:00Z", "deletedAt": None}
        edit |= {"editor": bot("agent-lanes"), "diff": "scrubbed"}
        demotion_fake(
            self,
            state="OPEN",
            body="scrubbed",
            lastEditedAt="2026-10-12T11:00:00Z",
            userContentEdits={"totalCount": 150, "nodes": [edit] * 100},
            timelineItems={"nodes": []},
        )
        result = read_demotion()
        self.assertTrue(result.active)
        self.assertEqual(result.reason, "#9 edit-history-incomplete")

    def test_marker_edited_away_by_the_identity_is_still_found_and_off(self) -> None:
        edits = {
            "totalCount": 2,
            "nodes": [
                {
                    "editedAt": "2026-10-12T11:00:00Z",
                    "deletedAt": None,
                    "editor": bot("agent-lanes"),
                    "diff": "PR #5",
                },
                {
                    "editedAt": "2026-10-12T10:00:00Z",
                    "deletedAt": None,
                    "editor": bot("agent-lanes"),
                    "diff": DEMOTION_BODY,
                },
            ],
        }
        demotion_fake(
            self,
            body="PR #5",
            lastEditedAt="2026-10-12T11:00:00Z",
            userContentEdits=edits,
        )
        result = read_demotion()
        self.assertEqual(result.records, (9,))
        self.assertTrue(result.active)

    def test_role_label_removed_is_still_off(self) -> None:
        gh = demotion_fake(
            self,
            timelineItems={"nodes": [{"actor": bot("agent-lanes"), "closer": None}]},
        )
        result = read_demotion()
        self.assertEqual((result.active, result.records), (True, (9,)))
        queries = [a for call in gh.calls for a in call if a.startswith("query=")]
        self.assertEqual(len(queries), 3)
        for query in queries:
            self.assertNotIn("labels", query)

    def test_only_the_earliest_revision_at_creation_is_the_original(self) -> None:
        edits = {
            "totalCount": 3,
            "nodes": [
                {
                    "editedAt": "2026-10-12T11:00:00Z",
                    "deletedAt": None,
                    "editor": user(OPERATOR),
                    "diff": DEMOTION_BODY + " note",
                },
                {
                    "editedAt": "2026-10-12T10:00:00Z",
                    "deletedAt": None,
                    "editor": bot("agent-lanes"),
                    "diff": DEMOTION_BODY + " rewritten",
                },
                {
                    "editedAt": "2026-10-12T10:00:00Z",
                    "deletedAt": None,
                    "editor": bot("agent-lanes"),
                    "diff": DEMOTION_BODY,
                },
            ],
        }
        demotion_fake(self, lastEditedAt="2026-10-12T11:00:00Z", userContentEdits=edits)
        result = read_demotion()
        self.assertEqual(result.reason, "#9 edited-by-non-human")

    def test_a_null_author_or_editor_is_never_the_original(self) -> None:
        original = {
            "editedAt": "2026-10-12T10:00:00Z",
            "deletedAt": None,
            "editor": None,
            "diff": DEMOTION_BODY,
        }
        for name, author, editor in (
            ("both null", None, None),
            ("null editor", bot("agent-lanes"), None),
            ("null author", None, bot("agent-lanes")),
        ):
            with self.subTest(name):
                edits = {"totalCount": 1, "nodes": [original | {"editor": editor}]}
                demotion_fake(self, author=author, userContentEdits=edits)
                self.assertEqual(read_demotion().reason, "#9 edited-by-non-human")

    def test_any_non_human_edit_is_off(self) -> None:
        for editor in (bot("renovate"), user("reader"), None):
            with self.subTest(editor):
                edits = {
                    "totalCount": 2,
                    "nodes": [
                        {
                            "editedAt": "2026-10-12T11:00:00Z",
                            "deletedAt": None,
                            "editor": editor,
                            "diff": DEMOTION_BODY + " x",
                        },
                        {
                            "editedAt": "2026-10-12T10:00:00Z",
                            "deletedAt": None,
                            "editor": bot("agent-lanes"),
                            "diff": DEMOTION_BODY,
                        },
                    ],
                }
                demotion_fake(
                    self, lastEditedAt="2026-10-12T11:00:00Z", userContentEdits=edits
                )
                self.assertTrue(read_demotion().active)

    def test_a_human_edit_keeps_it_clear(self) -> None:
        edits = {
            "totalCount": 2,
            "nodes": [
                {
                    "editedAt": "2026-10-12T11:00:00Z",
                    "deletedAt": None,
                    "editor": user(OPERATOR),
                    "diff": DEMOTION_BODY + " note",
                },
                {
                    "editedAt": "2026-10-12T10:00:00Z",
                    "deletedAt": None,
                    "editor": bot("agent-lanes"),
                    "diff": DEMOTION_BODY,
                },
            ],
        }
        demotion_fake(self, lastEditedAt="2026-10-12T11:00:00Z", userContentEdits=edits)
        self.assertFalse(read_demotion().active)

    def test_an_unedited_issue_without_the_marker_is_not_a_record(self) -> None:
        demotion_fake(self, body="an unrelated lane issue", state="OPEN")
        result = read_demotion()
        self.assertEqual((result.active, result.records), (False, ()))

    def test_an_unreadable_listing_is_off(self) -> None:
        gh = demotion_fake(self)
        gh.graphql["PolicyIssuesByAuthor"] = 502
        self.assertTrue(read_demotion().active)

    def test_a_listing_page_without_a_boolean_has_next_page_is_off(self) -> None:
        gh = demotion_fake(self)
        page = {"pageInfo": {"endCursor": "p0"}, "nodes": []}
        gh.graphql["PolicyIssuesByAuthor"] = {"repository": {"issues": page}}
        result = read_demotion()
        self.assertTrue(result.active)
        self.assertTrue(result.reason.startswith("demotion-unreadable"), result.reason)

    def test_a_timestamp_without_an_offset_is_off(self) -> None:
        edits = {
            "totalCount": 2,
            "nodes": [
                {
                    "editedAt": "2026-10-12T11:00:00Z",
                    "deletedAt": None,
                    "editor": user(OPERATOR),
                    "diff": DEMOTION_BODY + " note",
                },
                {
                    "editedAt": "2026-10-12T10:00:00",
                    "deletedAt": None,
                    "editor": bot("agent-lanes"),
                    "diff": DEMOTION_BODY,
                },
            ],
        }
        demotion_fake(
            self,
            createdAt="2026-10-12T10:00:00",
            lastEditedAt="2026-10-12T11:00:00Z",
            userContentEdits=edits,
        )
        result = read_demotion()
        self.assertTrue(result.active)
        self.assertTrue(result.reason.startswith("demotion-unreadable"), result.reason)


SETTLED_RUNS = (
    f"repos/{REPO}/actions/workflows/pr-require-checks.yml/runs"
    "?branch=main&created=2026-10-12T10:00:00Z..2026-10-12T11:00:00Z&per_page=100"
)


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


class AutoClearOnGreen(unittest.TestCase):
    """An open `schedule` or `dispatch` record clears once a newer attempt-1
    green full run on main sits at a later commit; a green full run clears
    no other record."""

    def fake(self, body: str = DEMOTION_BODY, runs: Any = None, **issue: Any) -> GhFake:
        issue = {"state": "OPEN", "timelineItems": {"nodes": []}} | issue
        gh = demotion_fake(self, body=body, **issue)
        gh.rest[DISPATCH_RUNS] = (
            {"workflow_runs": [green_run()]} if runs is None else runs
        )
        gh.rest[f"repos/{REPO}/compare/{FAILED_HEAD}...{GREEN_HEAD}"] = {
            "status": "ahead"
        }
        gh.rest[f"repos/{REPO}/git/ref/heads/main"] = {"object": {"sha": MAIN_TIP}}
        gh.rest[f"repos/{REPO}/compare/{GREEN_HEAD}...{MAIN_TIP}"] = {"status": "ahead"}
        return gh

    def test_a_newer_descendant_green_clears_and_sets_the_floor(self) -> None:
        for signal in ("dispatch", "schedule"):
            with self.subTest(signal):
                self.fake(body=DEMOTION_BODY.replace("dispatch", signal))
                result = read_demotion()
                self.assertFalse(result.active, result.reason)
                self.assertEqual(result.records, (9,))
                self.assertEqual(
                    (result.newest_created, result.cleared_at),
                    (
                        policy.datetime.fromisoformat("2026-10-12T10:00:00Z"),
                        policy.datetime.fromisoformat("2026-10-12T11:00:00Z"),
                    ),
                )

    def test_the_earliest_qualifying_listed_run_is_the_floor(self) -> None:
        later = green_run(id=501, created_at="2026-10-12T13:00:00Z")
        self.fake(runs={"workflow_runs": [later, green_run()]})
        self.assertEqual(
            read_demotion().cleared_at,
            policy.datetime.fromisoformat("2026-10-12T11:00:00Z"),
        )

    def test_a_schedule_run_counts(self) -> None:
        self.fake(
            runs={
                "workflow_runs": [
                    green_run(
                        event="schedule",
                        actor={"login": OPERATOR},
                        triggering_actor={"login": OPERATOR},
                    )
                ]
            }
        )
        self.assertFalse(read_demotion().active)

    def test_without_a_qualifying_green_it_stays(self) -> None:
        for name, run in (
            ("none", None),
            ("before the record", green_run(created_at="2026-10-12T09:00:00Z")),
            ("attempt 2", green_run(run_attempt=2)),
            ("failed", green_run(conclusion="failure")),
            ("off main", green_run(head_branch="feature")),
            ("a fork", green_run(head_repository={"full_name": "fork/repo"})),
            (
                "a person's dispatch",
                green_run(
                    actor={"login": OPERATOR}, triggering_actor={"login": OPERATOR}
                ),
            ),
            ("a person's re-run", green_run(triggering_actor={"login": OPERATOR})),
            ("a push", green_run(event="push")),
            ("no head", green_run(head_sha="nope")),
        ):
            with self.subTest(name):
                self.fake(runs={"workflow_runs": [run] if run else []})
                result = read_demotion()
                self.assertEqual((result.active, result.reason), (True, "#9 open"))

    def test_a_green_at_the_failed_head_or_off_its_history_stays(self) -> None:
        for status in ("identical", "behind", "diverged"):
            with self.subTest(status):
                gh = self.fake()
                gh.rest[f"repos/{REPO}/compare/{FAILED_HEAD}...{GREEN_HEAD}"] = {
                    "status": status
                }
                self.assertTrue(read_demotion().active)

    def test_a_green_not_on_main_stays(self) -> None:
        for status in ("behind", "diverged"):
            with self.subTest(status):
                gh = self.fake()
                gh.rest[f"repos/{REPO}/compare/{GREEN_HEAD}...{MAIN_TIP}"] = {
                    "status": status
                }
                self.assertTrue(read_demotion().active)

    def test_a_green_at_main_tip_needs_no_on_main_compare(self) -> None:
        gh = self.fake()
        gh.rest[f"repos/{REPO}/git/ref/heads/main"] = {"object": {"sha": GREEN_HEAD}}
        del gh.rest[f"repos/{REPO}/compare/{GREEN_HEAD}...{MAIN_TIP}"]
        self.assertFalse(read_demotion().active)

    def test_any_failed_read_stays(self) -> None:
        for endpoint in (
            SCHEDULE_RUNS,
            DISPATCH_RUNS,
            f"repos/{REPO}/compare/{FAILED_HEAD}...{GREEN_HEAD}",
            f"repos/{REPO}/git/ref/heads/main",
            f"repos/{REPO}/compare/{GREEN_HEAD}...{MAIN_TIP}",
        ):
            with self.subTest(endpoint):
                gh = self.fake()
                gh.rest[endpoint] = 502
                result = read_demotion()
                self.assertEqual((result.active, result.reason), (True, "#9 open"))

    def listings(self, gh: GhFake) -> int:
        return sum(1 for call in gh.calls if call[1] == DISPATCH_RUNS)

    def test_a_server_error_then_an_answer_recovers(self) -> None:
        gh = self.fake()
        gh.rest[DISPATCH_RUNS] = Answers([502, {"workflow_runs": [green_run()]}])
        result = read_demotion()
        self.assertFalse(result.active, result.reason)
        self.assertEqual(self.listings(gh), 2, "one retry after the 502")

    def test_two_timeouts_hold_and_warn(self) -> None:
        gh = self.fake()
        gh.rest[DISPATCH_RUNS] = Answers([TIMEOUT, TIMEOUT])
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            result = read_demotion()
        self.assertEqual((result.active, result.reason), (True, "#9 open"))
        self.assertEqual(self.listings(gh), 2, "one retry after the timeout")
        self.assertIn(
            f"::warning::demotion #9: recovery read failed: {DISPATCH_RUNS}: None\n",
            err.getvalue(),
        )

    def test_a_403_is_not_retried_and_holds(self) -> None:
        gh = self.fake()
        gh.rest[DISPATCH_RUNS] = Answers([403, {"workflow_runs": [green_run()]}])
        with contextlib.redirect_stderr(io.StringIO()):
            result = read_demotion()
        self.assertEqual((result.active, result.reason), (True, "#9 open"))
        self.assertEqual(self.listings(gh), 1, "the rate guard owns 403")

    def test_other_records_never_clear_on_green_and_read_no_runs(self) -> None:
        for name, body in (
            ("canary", DEMOTION_BODY.replace("dispatch", "canary")),
            ("read-back", DEMOTION_BODY.replace("dispatch", "read-back")),
            ("revert", REVERT_BODY),
            ("marker not first", "note\n" + DEMOTION_BODY),
            ("short sha", DEMOTION_BODY.replace("b" * 40, "b" * 12)),
        ):
            with self.subTest(name):
                gh = self.fake(body=body)
                self.assertTrue(read_demotion().active)
                self.assertFalse([c for c in gh.calls if c[:2] != ["api", "graphql"]])

    def test_a_record_a_non_human_edited_stays(self) -> None:
        edits = {
            "totalCount": 2,
            "nodes": [
                {
                    "editedAt": "2026-10-12T10:30:00Z",
                    "deletedAt": None,
                    "editor": bot("renovate"),
                    "diff": DEMOTION_BODY,
                },
                {
                    "editedAt": "2026-10-12T10:00:00Z",
                    "deletedAt": None,
                    "editor": bot("agent-lanes"),
                    "diff": DEMOTION_BODY.replace("b" * 40, "e" * 40),
                },
            ],
        }
        self.fake(lastEditedAt="2026-10-12T10:30:00Z", userContentEdits=edits)
        result = read_demotion()
        self.assertEqual((result.active, result.reason), (True, "#9 open"))

    def test_a_bot_closed_record_clears_on_the_same_evidence(self) -> None:
        self.fake(
            state="CLOSED",
            timelineItems={
                "nodes": [
                    {
                        "createdAt": "2026-10-12T10:30:00Z",
                        "actor": bot("github-actions"),
                        "closer": None,
                    }
                ]
            },
        )
        result = read_demotion()
        self.assertFalse(result.active, result.reason)
        self.assertEqual(
            result.cleared_at, policy.datetime.fromisoformat("2026-10-12T11:00:00Z")
        )

    def test_close_cleared_closing_a_recovered_record_leaves_the_floor(self) -> None:
        green = policy.datetime.fromisoformat("2026-10-12T11:00:00Z")
        closed_at = "2026-10-12T13:00:00Z"
        for name, actor, floor in (
            ("open, recovered by the 11:00 green", None, green),
            (
                "close-cleared's github-actions[bot] close keeps the recovery",
                bot("github-actions"),
                green,
            ),
            (
                "a User login github-actions with write is still not human",
                user("github-actions"),
                green,
            ),
            (
                "a person's close moves the floor to the close",
                user(OPERATOR),
                policy.datetime.fromisoformat(closed_at),
            ),
        ):
            with self.subTest(name):
                issue = (
                    {}
                    if actor is None
                    else {
                        "state": "CLOSED",
                        "timelineItems": {
                            "nodes": [
                                {"createdAt": closed_at, "actor": actor, "closer": None}
                            ]
                        },
                    }
                )
                self.fake(**issue)
                result = policy.read_demotion(
                    REPO,
                    agent_identity=IDENTITY,
                    permission=permissions(
                        {OPERATOR: "admin", "github-actions": "write"}
                    ),
                    now=NOW,
                )
                self.assertFalse(result.active, result.reason)
                self.assertEqual(result.cleared_at, floor)

    def test_a_record_cleared_early_reads_no_later_span(self) -> None:
        gh = self.fake()
        for listing in later_spans():
            gh.rest[listing] = 502
        result = read_demotion()
        self.assertFalse(result.active, result.reason)
        self.assertEqual(
            result.cleared_at, policy.datetime.fromisoformat("2026-10-12T11:00:00Z")
        )

    def test_a_green_in_a_later_span_clears(self) -> None:
        later = green_run(created_at="2026-10-20T11:00:00Z")
        gh = self.fake(runs={"workflow_runs": []})
        gh.rest[later_spans()[1]] = {"workflow_runs": [later]}
        result = read_demotion()
        self.assertFalse(result.active, result.reason)
        self.assertEqual(
            result.cleared_at, policy.datetime.fromisoformat("2026-10-20T11:00:00Z")
        )

    def closed(self, at: str = "2026-10-12T10:30:00Z") -> dict[str, Any]:
        return {
            "state": "CLOSED",
            "timelineItems": {
                "nodes": [
                    {"createdAt": at, "actor": bot("github-actions"), "closer": None}
                ]
            },
        }

    def recoveries(self, write: bool = True) -> tuple[pathlib.Path, Any]:
        path = pathlib.Path(tempfile.mkdtemp()) / "recoveries.json"
        self.addCleanup(shutil.rmtree, path.parent)
        env = {policy.RECOVERIES_ENV: str(path)}
        if write:
            env[policy.RECOVERIES_WRITE_ENV] = "true"
        return path, mock.patch.dict(os.environ, env)

    @staticmethod
    def run_listings(gh: GhFake) -> list[Any]:
        return [c for c in gh.calls if any("/runs?" in str(a) for a in c)]

    def proving(self, *statuses: str) -> GhFake:
        """A closed record's first read, the runs created up to its recovery
        listed with `statuses`."""
        gh = self.fake(**self.closed())
        runs = [
            {"id": n, "status": s, "updated_at": "2026-10-12T11:30:00Z"}
            for n, s in enumerate(statuses or ("completed",))
        ]
        gh.rest[SETTLED_RUNS] = {"total_count": len(runs), "workflow_runs": runs}
        return gh

    def test_a_carried_recovery_answers_with_no_run_listing(self) -> None:
        path, env = self.recoveries()
        with env:
            first = self.proving()
            proven = read_demotion()
            self.assertTrue(self.run_listings(first))
            second = self.fake(runs=502, **self.closed())
            carried = read_demotion()
        self.assertEqual(self.run_listings(second), [])
        self.assertEqual(
            (carried.active, carried.cleared_at), (proven.active, proven.cleared_at)
        )
        self.assertEqual(
            list(json.loads(path.read_text())["recoveries"].values()),
            ["2026-10-12T11:00:00Z"],
        )

    def test_a_reopened_or_reclosed_record_walks_the_green_runs(self) -> None:
        for name, issue in (
            ("reopened", {"state": "OPEN", "timelineItems": {"nodes": []}}),
            ("re-closed", self.closed("2026-10-13T08:00:00Z")),
        ):
            with self.subTest(name):
                _, env = self.recoveries()
                with env:
                    self.proving()
                    read_demotion()
                    gh = self.fake(runs={"workflow_runs": []}, **issue)
                    result = read_demotion()
                self.assertTrue(self.run_listings(gh))
                self.assertTrue(result.active, result.reason)

    def test_a_recovery_with_an_earlier_run_still_going_is_not_kept(self) -> None:
        path, env = self.recoveries()
        with env:
            self.proving("completed", "in_progress")
            self.assertFalse(read_demotion().active)
        self.assertEqual(json.loads(path.read_text())["recoveries"], {})

    def test_a_run_finished_after_the_green_listing_keeps_nothing(self) -> None:
        path, env = self.recoveries()
        with env:
            gh = self.proving()
            gh.rest[SETTLED_RUNS]["workflow_runs"][0]["updated_at"] = (
                "2099-01-01T00:00:00Z"
            )
            self.assertFalse(read_demotion().active)
        self.assertEqual(json.loads(path.read_text())["recoveries"], {})

    def test_an_unfinished_read_keeps_the_recoveries_it_never_reached(self) -> None:
        path, env = self.recoveries()
        with env:
            self.proving()
            read_demotion()
            kept = json.loads(path.read_text())["recoveries"]
            gh = self.fake(**self.closed())
            gh.graphql["PolicyIssuesByAuthor"] = 502
            self.assertTrue(read_demotion().active)
        self.assertTrue(kept)
        self.assertEqual(json.loads(path.read_text())["recoveries"], kept)

    def test_the_write_switch_reads_true_without_case(self) -> None:
        path, _ = self.recoveries()
        with mock.patch.dict(
            os.environ,
            {policy.RECOVERIES_ENV: str(path), policy.RECOVERIES_WRITE_ENV: " TRUE "},
        ):
            self.proving()
            read_demotion()
        self.assertTrue(json.loads(path.read_text())["recoveries"])

    def test_only_a_writer_keeps_recoveries_and_a_bad_file_is_none(self) -> None:
        path, env = self.recoveries(write=False)
        with env:
            self.fake(**self.closed())
            read_demotion()
        self.assertFalse(path.exists())
        for text in (
            "not json",
            json.dumps({"version": 1, "repo": "other/repo", "recoveries": {}}),
        ):
            with self.subTest(text):
                path.write_text(text)
                with env:
                    gh = self.fake(**self.closed())
                    self.assertFalse(read_demotion().active)
                self.assertTrue(self.run_listings(gh))

    def test_a_lane_closed_record_holds_while_main_is_still_red(self) -> None:
        self.fake(
            runs={"workflow_runs": []},
            state="CLOSED",
            timelineItems={
                "nodes": [
                    {
                        "createdAt": "2026-10-12T10:30:00Z",
                        "actor": bot("agent-lanes"),
                        "closer": None,
                    }
                ]
            },
        )
        result = read_demotion()
        self.assertEqual(
            (result.active, result.reason), (True, "#9 closed-by-non-human")
        )

    def test_a_clear_costs_two_listings_one_tip_read_and_two_compares(self) -> None:
        gh = self.fake()
        read_demotion()
        rest = [c[1] for c in gh.calls if c[:2] != ["api", "graphql"]]
        self.assertEqual(
            rest,
            [
                SCHEDULE_RUNS,
                DISPATCH_RUNS,
                f"repos/{REPO}/compare/{FAILED_HEAD}...{GREEN_HEAD}",
                f"repos/{REPO}/git/ref/heads/main",
                f"repos/{REPO}/compare/{GREEN_HEAD}...{MAIN_TIP}",
            ],
        )

    def test_newer_runs_do_not_move_the_clear(self) -> None:
        gh = self.fake()
        first = read_demotion().cleared_at
        newer = [
            green_run(
                id=600 + i, created_at=f"2026-10-13T{i // 60:02d}:{i % 60:02d}:00Z"
            )
            for i in range(100)
        ]
        gh.rest[DISPATCH_RUNS] = {"workflow_runs": newer}
        gh.rest[green_runs("workflow_dispatch", 2)] = {"workflow_runs": [green_run()]}
        result = read_demotion()
        self.assertFalse(result.active, result.reason)
        self.assertEqual(result.cleared_at, first)
        self.assertEqual(first, policy.datetime.fromisoformat("2026-10-12T11:00:00Z"))

    def test_the_earliest_run_outside_the_newest_ten_is_the_floor(self) -> None:
        newer = [
            green_run(id=700 + i, created_at=f"2026-10-12T{12 + i:02d}:00:00Z")
            for i in range(10)
        ]
        self.fake(runs={"workflow_runs": [*newer, green_run()]})
        self.assertEqual(
            read_demotion().cleared_at,
            policy.datetime.fromisoformat("2026-10-12T11:00:00Z"),
        )

    def test_other_events_never_take_the_listing(self) -> None:
        gh = self.fake()
        self.assertFalse(read_demotion().active)
        listings = [c[1] for c in gh.calls if c[1].startswith(GREEN_RUNS_PATH)]
        self.assertEqual(listings, [SCHEDULE_RUNS, DISPATCH_RUNS])

    def test_more_than_the_page_bound_stays(self) -> None:
        gh = self.fake()
        full = {"workflow_runs": [green_run()] * 100}
        for page in range(1, policy.GREEN_PAGES + 1):
            gh.rest[green_runs("schedule", page)] = full
        gh.rest[green_runs("schedule", policy.GREEN_PAGES + 1)] = {"workflow_runs": []}
        result = read_demotion()
        self.assertEqual((result.active, result.reason), (True, "#9 open"))


class RevertRecord(unittest.TestCase):
    """A `revert` record, which post-merge-file-demotion-issues.yml files when a
    push to main reverts a pull request the lanes App enqueued, holds the
    rung off until a person closes it directly or it lifts (`RecordLift`)."""

    def test_open_holds_the_rung_off(self) -> None:
        demotion_fake(self, body=REVERT_BODY, state="OPEN", timelineItems={"nodes": []})
        result = read_demotion()
        self.assertEqual((result.active, result.reason), (True, "#9 open"))

    def test_a_person_closing_it_re_enables_the_lane(self) -> None:
        demotion_fake(self, body=REVERT_BODY)
        result = read_demotion()
        self.assertFalse(result.active, result.reason)
        self.assertEqual(
            result.cleared_at, policy.datetime.fromisoformat("2026-10-12T12:00:00Z")
        )

    def test_a_close_by_no_person_keeps_it_holding(self) -> None:
        for name, close in (
            ("the identity", {"actor": bot("agent-lanes"), "closer": None}),
            (
                "a pull request's closing keyword",
                {"actor": user(OPERATOR), "closer": {"__typename": "PullRequest"}},
            ),
        ):
            with self.subTest(name):
                demotion_fake(
                    self,
                    body=REVERT_BODY,
                    timelineItems={"nodes": [close | {"createdAt": PR_CREATED}]},
                )
                self.assertTrue(read_demotion().active)


READ_BACK_BODY = (
    "<!-- babysit-merge-demotion sha=" + "b" * 40 + " signal=read-back -->\n\n"
    "The post-merge check found a `read-back` failure after an unattended merge.\n\n"
    "- Pull request: https://github.com/owner/repo/pull/5\n"
    "- Merge commit: `" + "b" * 40 + "`"
)
CANARY_BODY = DEMOTION_BODY.replace("dispatch", "canary")
CANARY_BLOCK_BODY = (
    CANARY_BODY
    + "\n\n"
    + policy.lift_block([("f.py", b"gone one"), ("f.py", b"gone two")])
)
FIX_MERGE = "e" * 40
PULL_HEAD = "f" * 40


def pin(sha: str = PULL_HEAD, **fields: Any) -> dict[str, Any]:
    """The agent identity's unedited pin comment, posted before the merge."""
    return {
        "author": bot("agent-lanes"),
        "body": f"<!-- babysit-merge-pin sha={sha} -->\nThe unattended merge path enqueued it.",
        "createdAt": "2026-10-13T08:00:00Z",
        "lastEditedAt": None,
    } | fields


def merged_pull(
    number: int = 7, comments: list[dict[str, Any]] = (), **fields: Any
) -> dict[str, Any]:
    return {
        "__typename": "PullRequest",
        "number": number,
        "merged": True,
        "mergedAt": "2026-10-13T09:00:00Z",
        "baseRefName": "main",
        "headRefOid": PULL_HEAD,
        "mergeCommit": {"oid": FIX_MERGE},
        "repository": {"nameWithOwner": REPO},
        "comments": {"pageInfo": {"hasNextPage": False}, "nodes": list(comments)},
    } | fields


class RecordLift(unittest.TestCase):
    """A revert or read-back record lifts on its own evidence (#11022's
    decision of 2026-11-02): (1) a read-back record's pull request reads back
    after all (the identity's unedited pin, posted no later than the merge,
    names the head that merged); (2) a pull request that references the
    record merges into main after it, and for a read-back record that pull
    request's own read-back holds. A canary or revert record also lifts once
    the content its lift block names is back on main, and a canary record on
    a referencing merge holding that content (or, when nothing was deleted, a
    green canary run there). Until then it holds."""

    def setUp(self) -> None:
        patcher = mock.patch.object(policy, "pin_holds", return_value=True)
        patcher.start()
        self.addCleanup(patcher.stop)

    def fake(self, body: str, lift: dict[str, Any], tip: str = FIX_MERGE) -> GhFake:
        gh = demotion_fake(self, body=body, state="OPEN", timelineItems={"nodes": []})
        gh.graphql["PolicyRecordLift"] = lift
        gh.rest[f"repos/{REPO}/git/ref/heads/main"] = {"object": {"sha": tip}}
        gh.rest[f"repos/{REPO}/contents/f.py?ref={'b' * 40}"] = 404
        return gh

    def lifted(self, result: Any, at: str) -> None:
        self.assertFalse(result.active, result.reason)
        self.assertEqual(result.cleared_at, policy.datetime.fromisoformat(at))

    def test_a_merged_referencing_pull_request_lifts_a_revert_record(self) -> None:
        self.fake(REVERT_BODY, lift_answer([merged_pull()]))
        self.lifted(read_demotion(), "2026-10-13T09:00:00Z")

    def test_a_revert_record_holds_without_a_qualifying_merge(self) -> None:
        for name, pull in (
            ("not merged", merged_pull(merged=False, mergedAt=None, mergeCommit=None)),
            ("merged before the record", merged_pull(mergedAt="2026-10-12T09:00:00Z")),
            ("into another branch", merged_pull(baseRefName="release")),
            (
                "in another repository",
                merged_pull(repository={"nameWithOwner": "fork/repo"}),
            ),
            ("an issue, not a pull request", {"__typename": "Issue", "number": 7}),
        ):
            with self.subTest(name):
                self.fake(REVERT_BODY, lift_answer([pull]))
                self.assertEqual(read_demotion().reason, "#9 open")
        with self.subTest("no reference"):
            self.fake(REVERT_BODY, lift_answer())
            self.assertEqual(read_demotion().reason, "#9 open")

    def test_a_merge_commit_off_mains_history_holds(self) -> None:
        for status in ("behind", "diverged"):
            with self.subTest(status):
                gh = self.fake(REVERT_BODY, lift_answer([merged_pull()]), tip=MAIN_TIP)
                gh.rest[f"repos/{REPO}/compare/{FIX_MERGE}...{MAIN_TIP}"] = {
                    "status": status
                }
                self.assertEqual(read_demotion().reason, "#9 open")
        gh = self.fake(REVERT_BODY, lift_answer([merged_pull()]), tip=MAIN_TIP)
        gh.rest[f"repos/{REPO}/compare/{FIX_MERGE}...{MAIN_TIP}"] = {"status": "ahead"}
        self.lifted(read_demotion(), "2026-10-13T09:00:00Z")

    def test_only_a_trusted_reference_made_before_the_merge_lifts(self) -> None:
        green = {
            "conclusion": "success",
            "event": "push",
            "head_sha": FIX_MERGE,
            "head_branch": "main",
            "head_repository": {"full_name": REPO},
        }
        canary_runs = (
            f"repos/{REPO}/actions/workflows/post-merge-detect-silent-revert.yml/runs"
            f"?head_sha={FIX_MERGE}&event=push&status=success&per_page=100"
        )
        empty_canary = CANARY_BODY + "\n" + policy.lift_block([])
        for body in (REVERT_BODY, empty_canary):
            for name, reference, lifts in (
                ("the identity, before the merge", {}, True),
                ("a person with write access", {"actor": user(OPERATOR)}, True),
                ("a person who can only read", {"actor": user("reader")}, False),
                ("an outside account", {"actor": user("stranger")}, False),
                ("another bot", {"actor": bot("renovate")}, False),
                ("no actor", {"actor": None}, False),
                (
                    "the identity, after the merge",
                    {"referencedAt": "2026-10-13T10:00:00Z"},
                    False,
                ),
            ):
                with self.subTest(body=body.split(" -->")[0], reference=name):
                    gh = self.fake(
                        body, lift_answer([merged_pull()], reference=reference)
                    )
                    gh.rest[canary_runs] = {"workflow_runs": [green]}
                    self.assertEqual(not read_demotion().active, lifts)

    def test_the_earliest_qualifying_merge_is_the_clear(self) -> None:
        later = merged_pull(8, mergedAt="2026-10-14T09:00:00Z")
        self.fake(REVERT_BODY, lift_answer([later, merged_pull()]))
        self.lifted(read_demotion(), "2026-10-13T09:00:00Z")

    def test_a_revert_record_closed_by_the_referencing_pull_request_lifts(self) -> None:
        gh = self.fake(REVERT_BODY, lift_answer([merged_pull()]))
        record = gh.graphql["PolicyDemotionRecords"]["repository"]["i9"]
        record |= {
            "state": "CLOSED",
            "timelineItems": {
                "nodes": [
                    {
                        "createdAt": "2026-10-13T09:00:00Z",
                        "actor": bot("agent-lanes"),
                        "closer": {"__typename": "PullRequest"},
                    }
                ]
            },
        }
        self.lifted(read_demotion(), "2026-10-13T09:00:00Z")

    def test_a_read_back_record_lifts_when_its_pull_request_reads_back(self) -> None:
        own = merged_pull(5, [pin()], mergeCommit={"oid": "b" * 40})
        self.fake(READ_BACK_BODY, lift_answer(pull=own))
        self.lifted(read_demotion(), "2026-10-12T10:00:00Z")

    def test_a_read_back_record_follows_the_pin_hold(self) -> None:
        own = merged_pull(5, [pin("9" * 40)], mergeCommit={"oid": "b" * 40})
        for held in (True, False):
            with self.subTest(pin_hold=held):
                self.fake(READ_BACK_BODY, lift_answer(pull=own))
                with mock.patch.object(policy, "pin_holds", return_value=held) as read:
                    result = read_demotion()
                read.assert_called_once_with(REPO)
                if held:
                    self.assertTrue(result.active)
                else:
                    self.lifted(result, "2026-10-12T10:00:00Z")

    def test_a_read_back_record_lifts_on_a_rung_pin(self) -> None:
        for rung in ("C2", "C3"):
            with self.subTest(rung):
                body = f"<!-- babysit-merge-pin sha={PULL_HEAD} rung={rung} -->\nThe unattended merge path enqueued it."
                own = merged_pull(5, [pin(body=body)], mergeCommit={"oid": "b" * 40})
                self.fake(READ_BACK_BODY, lift_answer(pull=own))
                self.lifted(read_demotion(), "2026-10-12T10:00:00Z")

    def test_a_read_back_record_holds_while_its_pull_request_does_not_read_back(
        self,
    ) -> None:
        for name, comments, fields in (
            ("no pin", [], {}),
            ("an edited pin", [pin(lastEditedAt="2026-10-13T08:30:00Z")], {}),
            (
                "a pin posted after the merge",
                [pin(createdAt="2026-10-13T10:00:00Z")],
                {},
            ),
            ("a pin naming another head", [pin("9" * 40)], {}),
            ("a newer pin naming another head", [pin(), pin("9" * 40)], {}),
            ("someone else's pin", [pin(author=user(OPERATOR))], {}),
            (
                "a User owning the App's bare slug",
                [pin(author=user("agent-lanes"))],
                {},
            ),
            ("another merge commit", [pin()], {"mergeCommit": {"oid": "9" * 40}}),
            (
                "more comments than read",
                [pin()],
                {"comments": {"pageInfo": {"hasNextPage": True}, "nodes": [pin()]}},
            ),
        ):
            with self.subTest(name):
                own = merged_pull(5, comments, mergeCommit={"oid": "b" * 40}) | fields
                self.fake(READ_BACK_BODY, lift_answer(pull=own))
                self.assertEqual(read_demotion().reason, "#9 open")

    def test_a_read_back_record_lifts_on_a_referencing_merge_that_reads_back(
        self,
    ) -> None:
        own = merged_pull(5, [], mergeCommit={"oid": "b" * 40})
        self.fake(
            READ_BACK_BODY, lift_answer([merged_pull(comments=[pin()])], pull=own)
        )
        self.lifted(read_demotion(), "2026-10-13T09:00:00Z")

    def test_a_read_back_record_holds_on_a_referencing_merge_without_a_read_back(
        self,
    ) -> None:
        own = merged_pull(5, [], mergeCommit={"oid": "b" * 40})
        self.fake(
            READ_BACK_BODY,
            lift_answer([merged_pull(comments=[pin("9" * 40)])], pull=own),
        )
        self.assertEqual(read_demotion().reason, "#9 open")

    def test_a_record_a_non_human_edited_never_lifts(self) -> None:
        edits = {
            "totalCount": 2,
            "nodes": [
                {
                    "editedAt": "2026-10-12T10:30:00Z",
                    "deletedAt": None,
                    "editor": bot("renovate"),
                    "diff": REVERT_BODY,
                },
                {
                    "editedAt": "2026-10-12T10:00:00Z",
                    "deletedAt": None,
                    "editor": bot("agent-lanes"),
                    "diff": REVERT_BODY,
                },
            ],
        }
        gh = demotion_fake(
            self,
            body=REVERT_BODY,
            state="OPEN",
            timelineItems={"nodes": []},
            lastEditedAt="2026-10-12T10:30:00Z",
            userContentEdits=edits,
        )
        gh.graphql["PolicyRecordLift"] = lift_answer([merged_pull()])
        self.assertEqual(read_demotion().reason, "#9 open")
        self.assertFalse(
            [c for c in gh.calls if any("PolicyRecordLift" in a for a in c)]
        )

    def test_a_canary_record_without_a_lift_block_never_lifts(self) -> None:
        gh = self.fake(CANARY_BODY, lift_answer([merged_pull()]))
        self.assertEqual(read_demotion().reason, "#9 open")
        self.assertFalse([c for c in gh.calls if c[:2] != ["api", "graphql"]])

    def content(self, gh: GhFake, ref: str, text: Any) -> None:
        """`f.py` at `ref`, read raw: its text, or an HTTP status."""
        gh.rest[f"repos/{REPO}/contents/f.py?ref={ref}"] = (
            text if isinstance(text, int) else RawText(text)
        )

    def test_a_canary_record_lifts_once_its_content_is_back_on_main(self) -> None:
        for name, text, lifts in (
            ("every deleted line back", "keep\ngone one\ngone two\n", True),
            ("back with a line moved", "gone two\nother\ngone one\n", True),
            ("one line still missing", "keep\ngone one\n", False),
            ("the file absent", 404, False),
        ):
            with self.subTest(name):
                gh = self.fake(CANARY_BLOCK_BODY, lift_answer())
                self.content(gh, FIX_MERGE, text)
                if lifts:
                    self.lifted(read_demotion(), "2026-10-12T10:00:00Z")
                else:
                    self.assertEqual(read_demotion().reason, "#9 open")

    def test_a_line_deleted_twice_must_be_back_twice(self) -> None:
        body = CANARY_BODY + "\n" + policy.lift_block([("f.py", b"x"), ("f.py", b"x")])
        for text, lifts in (("x\n", False), ("x\ny\nx\n", True)):
            with self.subTest(text):
                gh = self.fake(body, lift_answer())
                self.content(gh, FIX_MERGE, text)
                self.assertEqual(not read_demotion().active, lifts)

    def test_a_canary_record_lifts_on_a_referencing_merge_with_its_content(
        self,
    ) -> None:
        gh = self.fake(CANARY_BLOCK_BODY, lift_answer([merged_pull()]), tip=MAIN_TIP)
        self.content(gh, MAIN_TIP, "keep\n")
        self.content(gh, FIX_MERGE, "gone one\ngone two\n")
        gh.rest[f"repos/{REPO}/compare/{FIX_MERGE}...{MAIN_TIP}"] = {"status": "ahead"}
        self.lifted(read_demotion(), "2026-10-13T09:00:00Z")
        self.content(gh, FIX_MERGE, "keep\n")
        self.assertEqual(read_demotion().reason, "#9 open")

    def test_a_filers_comment_carries_the_block_of_a_record_filed_without(self) -> None:
        block = policy.lift_block([("f.py", b"gone one")])
        for name, author, edited, lifts in (
            ("the alert's", bot("github-actions"), None, True),
            ("the identity's", bot("agent-lanes"), None, True),
            ("an edited one", bot("github-actions"), "2026-10-13T00:00:00Z", False),
            ("a person's", user(OPERATOR), None, False),
        ):
            with self.subTest(name):
                comment = {"author": author, "body": block, "lastEditedAt": edited}
                gh = self.fake(CANARY_BODY, lift_answer(comments=[comment]))
                self.content(gh, FIX_MERGE, "gone one\n")
                self.assertEqual(not read_demotion().active, lifts)

    def test_a_canary_record_that_deleted_nothing_lifts_on_a_green_canary(self) -> None:
        body = CANARY_BODY + "\n" + policy.lift_block([])
        runs = (
            f"repos/{REPO}/actions/workflows/post-merge-detect-silent-revert.yml/runs"
        )
        listing = f"{runs}?head_sha={FIX_MERGE}&event=push&status=success&per_page=100"
        green = {
            "conclusion": "success",
            "event": "push",
            "head_sha": FIX_MERGE,
            "head_branch": "main",
            "head_repository": {"full_name": REPO},
        }
        for name, answer, lifts in (
            ("a green canary at the merge", {"workflow_runs": [green]}, True),
            ("none", {"workflow_runs": []}, False),
            (
                "a failed one",
                {"workflow_runs": [green | {"conclusion": "failure"}]},
                False,
            ),
            ("unreadable", 502, False),
        ):
            with self.subTest(name):
                gh = self.fake(body, lift_answer([merged_pull()]))
                gh.rest[listing] = answer
                self.assertEqual(not read_demotion().active, lifts)
        with self.subTest("no referencing merge"):
            self.fake(body, lift_answer())
            self.assertEqual(read_demotion().reason, "#9 open")

    def test_a_lane_closed_record_stays_lifted_at_the_commit_it_was_found_at(
        self,
    ) -> None:
        closed = {
            "state": "CLOSED",
            "timelineItems": {
                "nodes": [
                    {
                        "createdAt": "2026-10-14T00:00:00Z",
                        "actor": bot("github-actions"),
                        "closer": None,
                    }
                ]
            },
        }
        evidence = policy.lift_evidence(FIX_MERGE) + "\nThis record lifted."
        for name, comments, lifts in (
            (
                "the lane's evidence comment",
                [
                    {
                        "author": bot("github-actions"),
                        "body": evidence,
                        "lastEditedAt": None,
                    }
                ],
                True,
            ),
            ("no evidence comment", [], False),
            (
                "a person's evidence comment",
                [{"author": user(OPERATOR), "body": evidence, "lastEditedAt": None}],
                False,
            ),
            (
                "an edited one",
                [
                    {
                        "author": bot("github-actions"),
                        "body": evidence,
                        "lastEditedAt": "2026-10-15T00:00:00Z",
                    }
                ],
                False,
            ),
        ):
            with self.subTest(name):
                gh = self.fake(
                    CANARY_BLOCK_BODY, lift_answer(comments=comments), tip=MAIN_TIP
                )
                gh.graphql["PolicyDemotionRecords"]["repository"]["i9"] |= closed
                self.content(gh, MAIN_TIP, "keep\ngone one\n")
                self.content(gh, FIX_MERGE, "gone one\ngone two\n")
                gh.rest[f"repos/{REPO}/compare/{FIX_MERGE}...{MAIN_TIP}"] = {
                    "status": "ahead"
                }
                gh.rest[f"repos/{REPO}/compare/{'b' * 40}...{FIX_MERGE}"] = {
                    "status": "ahead"
                }
                result = read_demotion()
                if lifts:
                    self.lifted(result, "2026-10-12T10:00:00Z")
                else:
                    self.assertEqual(result.reason, "#9 closed-by-non-human")

    def test_a_copy_the_deletion_left_behind_is_not_a_restore(self) -> None:
        body = REVERT_BODY + "\n\n" + policy.lift_block([("f.py", b"moved")])
        for name, at_record, at_tip, lifts in (
            ("only the copy the revert left", "moved\n", "moved\n", False),
            ("one copy beyond it", "moved\n", "moved\nx\nmoved\n", True),
            ("absent at the record, back at the tip", 404, "moved\n", True),
        ):
            with self.subTest(name):
                gh = self.fake(body, lift_answer())
                self.content(gh, "b" * 40, at_record)
                self.content(gh, FIX_MERGE, at_tip)
                self.assertEqual(not read_demotion().active, lifts)

    def test_a_final_newline_is_no_restored_blank_line(self) -> None:
        body = REVERT_BODY + "\n\n" + policy.lift_block([("f.py", b"")])
        for name, at_tip, lifts in (
            ("only a final newline", "a\n", False),
            ("a blank line between lines", "a\n\nb\n", True),
        ):
            with self.subTest(name):
                gh = self.fake(body, lift_answer())
                self.content(gh, "b" * 40, 404)
                self.content(gh, FIX_MERGE, at_tip)
                self.assertEqual(not read_demotion().active, lifts)

    def test_a_revert_record_lifts_once_the_reverted_lines_are_back(self) -> None:
        body = REVERT_BODY + "\n\n" + policy.lift_block([("f.py", b"gone one")])
        for text, lifts in (("gone one\n", True), ("other\n", False)):
            with self.subTest(text):
                gh = self.fake(body, lift_answer())
                self.content(gh, FIX_MERGE, text)
                self.assertEqual(not read_demotion().active, lifts)

    CULPRIT = "4" * 40
    SECOND_CULPRIT = "5" * 40
    BEFORE_RECORD = "c" * 40
    ACK_AT = f"repos/{REPO}/contents/scripts/silent-revert-acknowledged.txt?ref="
    CULPRIT_LINE = (
        f"\n- Pull request: https://github.com/owner/repo/pull/5 (commit `{CULPRIT}`)"
    )
    COMMITS_ANSWER = json.loads(
        (
            pathlib.Path(__file__).parent / "fixtures/commits/until_per_page_1.json"
        ).read_text(encoding="utf-8")
    )

    def acknowledged(self, gh: GhFake, at_tip: Any, at_record: Any = 404) -> None:
        """The ack file at main's tip and at main when the record was filed:
        its text, or an HTTP status. main when the record was filed is the
        captured commits answer naming `BEFORE_RECORD`."""
        gh.rest[
            f"repos/{REPO}/commits?sha={FIX_MERGE}&until=2026-10-12T09:59:59Z&per_page=1"
        ] = [self.COMMITS_ANSWER[0] | {"sha": self.BEFORE_RECORD}]
        for ref, text in ((FIX_MERGE, at_tip), (self.BEFORE_RECORD, at_record)):
            gh.rest[self.ACK_AT + ref] = (
                text if isinstance(text, int) else RawText(text)
            )

    def test_a_canary_record_lifts_once_main_acknowledges_its_culprit(self) -> None:
        for body in (CANARY_BODY, CANARY_BLOCK_BODY):
            with self.subTest(body=body.split("\n\n")[-1][:20]):
                gh = self.fake(body + self.CULPRIT_LINE, lift_answer())
                self.acknowledged(
                    gh, f"# cleared\n{self.CULPRIT}  #5 whitespace-only reformat\n"
                )
                self.lifted(read_demotion(), "2026-10-12T10:00:00Z")

    def test_a_canary_record_holds_without_a_new_acknowledgment_of_its_culprit(
        self,
    ) -> None:
        row = f"{self.CULPRIT}  #5 whitespace-only reformat\n"
        for name, at_tip, at_record in (
            ("no row", "# cleared\n" + "9" * 40 + "  another\n", 404),
            ("a row for another commit", "9" * 40 + "  another\n", 404),
            ("an abbreviated row", f"{self.CULPRIT[:12]}  #5 reformat\n", 404),
            ("no ack file", 404, 404),
            ("a row already on main when the record was filed", row, row),
        ):
            with self.subTest(name):
                gh = self.fake(CANARY_BODY + self.CULPRIT_LINE, lift_answer())
                self.acknowledged(gh, at_tip, at_record)
                self.assertEqual(read_demotion().reason, "#9 open")
                self.assertIn(
                    ["api", self.ACK_AT + FIX_MERGE], [c[:2] for c in gh.calls]
                )

    def test_a_canary_record_lifts_only_once_every_culprit_is_newly_acknowledged(
        self,
    ) -> None:
        line = (
            f"\n- Pull request: https://github.com/owner/repo/pull/5 (commit "
            f"`{self.CULPRIT}`), https://github.com/owner/repo/pull/6 (commit "
            f"`{self.SECOND_CULPRIT}`)"
        )
        first = f"{self.CULPRIT}  #5 whitespace-only reformat\n"
        both = first + f"{self.SECOND_CULPRIT}  #6 whitespace-only reformat\n"
        for name, at_tip, at_record, lifts in (
            ("both acknowledged since the record", both, 404, True),
            ("only one acknowledged", first, 404, False),
            ("one already acknowledged when the record was filed", both, first, False),
        ):
            with self.subTest(name):
                gh = self.fake(CANARY_BODY + line, lift_answer())
                self.acknowledged(gh, at_tip, at_record)
                result = read_demotion()
                if lifts:
                    self.lifted(result, "2026-10-12T10:00:00Z")
                else:
                    self.assertEqual(result.reason, "#9 open")

    def test_a_non_canary_record_never_reads_the_acknowledgments(self) -> None:
        gh = self.fake(REVERT_BODY + self.CULPRIT_LINE, lift_answer())
        self.acknowledged(gh, f"{self.CULPRIT}  #5 whitespace-only reformat\n")
        self.assertEqual(read_demotion().reason, "#9 open")
        self.assertFalse([c for c in gh.calls if c[1].startswith(self.ACK_AT)])

    def test_a_failed_or_truncated_read_holds(self) -> None:
        truncated = lift_answer([merged_pull()])
        truncated["repository"]["issue"]["timelineItems"]["pageInfo"]["hasNextPage"] = (
            True
        )
        for name, lift in (("failed", 502), ("past 100 references", truncated)):
            with self.subTest(name):
                self.fake(REVERT_BODY, lift)
                self.assertEqual(read_demotion().reason, "#9 open")
        with self.subTest("main's tip"):
            gh = self.fake(REVERT_BODY, lift_answer([merged_pull()]))
            gh.rest[f"repos/{REPO}/git/ref/heads/main"] = 502
            self.assertEqual(read_demotion().reason, "#9 open")


class RecordsFake:
    """`read_demotion`'s reads over many records: the identity's listing names
    each of `records`; the batch query answers each alias it asks for, less
    `dropped`, or fails when it asks for any of `failing`; a single read
    answers its record, or nothing for a number with none."""

    ALIAS = re.compile(r"i(\d+):issue\(number:(\d+)\)")

    def __init__(self, records: dict[int, dict[str, Any]]) -> None:
        self.records = records
        self.dropped: set[int] = set()
        self.failing: set[int] = set()
        self.queries: list[str] = []

    def __call__(self, args: list[str], **_: Any) -> subprocess.CompletedProcess[str]:
        if args[1].startswith(GREEN_RUNS_PATH):
            return ok({"workflow_runs": []})
        query = next(a for a in args if a.startswith("query="))
        variables = dict(a.split("=", 1) for a in args if "=" in a and a[0] != "q")
        self.queries.append(query.split("(", 1)[0].removeprefix("query=query "))
        if "PolicyIssuesByAuthor" in query:
            nodes = [
                {"number": n, "body": DEMOTION_BODY, "lastEditedAt": None}
                for n in self.records
                if variables["a"] == IDENTITY
            ]
            page = {"pageInfo": {"hasNextPage": False, "endCursor": None}}
            return ok({"data": {"repository": {"issues": page | {"nodes": nodes}}}})
        if "PolicyDemotionRecords" in query:
            asked = [int(n) for _, n in self.ALIAS.findall(query)]
            if self.failing & set(asked):
                return ok({"errors": [{"type": "NOT_FOUND"}], "data": None})
            repository = {
                f"i{n}": self.records.get(n) for n in asked if n not in self.dropped
            }
            return ok({"data": {"repository": repository}})
        number = int(variables["n"])
        return ok({"data": {"repository": {"issue": self.records.get(number)}}})


def demotion_record(number: int, **issue: Any) -> dict[str, Any]:
    return {
        "number": number,
        "state": "CLOSED",
        "body": DEMOTION_BODY,
        "createdAt": f"2026-10-12T10:{number:02d}:00Z",
        "author": bot("agent-lanes"),
        "userContentEdits": {"totalCount": 0, "nodes": []},
        "timelineItems": {
            "nodes": [
                {
                    "createdAt": f"2026-10-12T12:{number:02d}:00Z",
                    "actor": user(OPERATOR),
                    "closer": None,
                }
            ]
        },
    } | issue


class ReadDemotionBatched(unittest.TestCase):
    """`read_demotion` reads records `DEMOTION_BATCH` to a query and answers
    exactly as reading each one on its own does."""

    def read(self, fake: RecordsFake, *, per_issue: bool = False) -> Any:
        with contextlib.ExitStack() as stack:
            stack.enter_context(mock.patch.object(policy, "gh_capture", fake))
            if per_issue:
                stack.enter_context(
                    mock.patch.object(policy, "_demotion_records", lambda *a: {})
                )
            return read_demotion()

    def test_45_records_take_two_listings_and_three_batches(self) -> None:
        fake = RecordsFake({n: demotion_record(n) for n in range(1, 46)})
        result = self.read(fake)
        self.assertFalse(result.active, result.reason)
        self.assertEqual(result.records, tuple(range(1, 46)))
        self.assertEqual(
            fake.queries,
            ["PolicyIssuesByAuthor"] * 2 + ["PolicyDemotionRecords"] * 3,
        )

    def test_batched_reads_equal_per_issue_reads(self) -> None:
        open_hold = {"state": "OPEN", "timelineItems": {"nodes": []}}
        edit = {"editedAt": "2026-10-12T11:00:00Z", "deletedAt": None}
        edit |= {"editor": bot("agent-lanes"), "diff": "scrubbed"}
        truncated = {
            "body": "scrubbed",
            "userContentEdits": {"totalCount": 150, "nodes": [edit] * 100},
        }
        cases: dict[str, tuple[dict[int, dict[str, Any]], set[int], set[int]]] = {
            "all clear": ({}, set(), set()),
            "a hold before an unreadable record": ({5: open_hold}, set(), set()),
            "a truncated edit history": ({12: truncated}, set(), set()),
            "a batch error falls back": ({3: open_hold}, {7}, set()),
            "an issue missing from the batch answer": ({}, set(), {24}),
            "a missing issue with no single read either": ({}, set(), {30}),
        }
        for name, (overrides, failing, dropped) in cases.items():
            with self.subTest(name):
                records = {n: demotion_record(n) for n in range(1, 31)}
                for n, issue in overrides.items():
                    records[n] |= issue
                if name.startswith("a missing issue"):
                    records[30] = None  # type: ignore[assignment]
                if name.startswith("a hold before"):
                    records[22] = None  # type: ignore[assignment]
                batched_fake = RecordsFake(records)
                batched_fake.failing, batched_fake.dropped = failing, dropped
                batched = self.read(batched_fake)
                expected = self.read(RecordsFake(records), per_issue=True)
                self.assertEqual(batched, expected)
                singles = batched_fake.queries.count("PolicyDemotionRecord")
                if failing:
                    self.assertEqual(singles, policy.DEMOTION_BATCH)
                if dropped:
                    self.assertEqual(singles, len(dropped))

    def test_the_cases_reach_their_answers(self) -> None:
        records = {n: demotion_record(n) for n in range(1, 31)}
        records[12] |= {"userContentEdits": {"totalCount": 101, "nodes": []}}
        self.assertEqual(
            self.read(RecordsFake(records)).reason, "#12 edit-history-incomplete"
        )
        records = {n: demotion_record(n) for n in range(1, 31)}
        records[30] = None  # type: ignore[assignment]
        reason = self.read(RecordsFake(records)).reason
        self.assertEqual(reason, "demotion-unreadable: issue #30 returned nothing")

    OPEN = {"state": "OPEN", "timelineItems": {"nodes": []}}

    def test_a_hold_keeps_the_newest_clear_as_the_floor(self) -> None:
        opened_later = self.OPEN | {"createdAt": "2026-10-12T13:00:00Z"}
        cases = {
            "open after the cleared ones": (4, (1, 2, 3, 4), "12:03"),
            "open before the cleared ones": (1, (1,), "12:04"),
        }
        for name, (held, records, clear) in cases.items():
            with self.subTest(name):
                fake = RecordsFake(
                    {
                        n: demotion_record(n, **(opened_later if n == held else {}))
                        for n in range(1, 5)
                    }
                )
                newest = policy.datetime.fromisoformat(f"2026-10-12T{clear}:00Z")
                self.assertEqual(
                    self.read(fake),
                    policy.Demotion(True, f"#{held} open", records, None, newest),
                )

    def test_a_clear_after_the_hold_began_does_not_raise_the_floor(self) -> None:
        records = {n: demotion_record(n) for n in range(1, 4)}
        records[3] |= self.OPEN | {"createdAt": "2026-10-12T12:01:30Z"}
        self.assertEqual(
            self.read(RecordsFake(records)),
            policy.Demotion(
                True,
                "#3 open",
                (1, 2, 3),
                None,
                policy.datetime.fromisoformat("2026-10-12T12:01:00Z"),
            ),
        )
        records[3] |= {"createdAt": "2026-10-12T12:00:30Z"}
        self.assertEqual(
            self.read(RecordsFake(records)),
            policy.Demotion(True, "#3 open", (1, 2, 3)),
        )

    def test_any_failure_after_a_hold_keeps_the_hold(self) -> None:
        records = {n: demotion_record(n) for n in range(1, 6)}
        records[2] |= self.OPEN
        real = policy._record_hold

        def broken_at(number: int) -> Any:
            def judge(issue: Any, human: Any) -> Any:
                if issue["number"] == number:
                    raise RuntimeError("unexpected shape")
                return real(issue, human)

            return judge

        with mock.patch.object(policy, "_record_hold", broken_at(4)):
            self.assertEqual(
                self.read(RecordsFake(records)),
                policy.Demotion(True, "#2 open", (1, 2)),
            )
        with (
            mock.patch.object(policy, "_record_hold", broken_at(1)),
            self.assertRaises(RuntimeError),
        ):
            self.read(RecordsFake(records))

    def test_a_read_failure_after_a_hold_keeps_the_hold_with_no_clear(self) -> None:
        records = {n: demotion_record(n) for n in range(1, 31)}
        records[5] |= self.OPEN
        records[22] = None  # type: ignore[assignment]
        self.assertEqual(
            self.read(RecordsFake(records)),
            policy.Demotion(True, "#5 open", (1, 2, 3, 4, 5)),
        )

    def test_a_hold_with_no_cleared_record_keeps_the_enabling_commit(self) -> None:
        fake = RecordsFake({1: demotion_record(1, **self.OPEN)})
        result = self.read(fake)
        self.assertEqual(result, policy.Demotion(True, "#1 open", (1,)))
        enabled = policy.datetime.fromisoformat("2026-10-01T00:00:00Z")
        with mock.patch.object(policy, "enabled_since", return_value=enabled):
            self.assertEqual(policy.merged_since_floor(REPO, "a" * 40, result), enabled)
        cleared = policy.replace(
            result, cleared_at=policy.datetime.fromisoformat("2026-10-12T12:03:00Z")
        )
        with mock.patch.object(policy, "enabled_since", return_value=enabled):
            self.assertEqual(
                policy.merged_since_floor(REPO, "a" * 40, cleared), cleared.cleared_at
            )


class GreenRunsApi:
    """GitHub's green-run listing over `runs`: each endpoint's event and
    `created=a..b` range, both ends included, newest first, 100 a page. A
    compare answers ahead and main's tip is `MAIN_TIP`."""

    QUERY = re.compile(
        r"event=(\w+)&status=success&created=([^&]+)\.\.([^&]+)&per_page=100&page=(\d+)$"
    )

    def __init__(self, runs: list[dict[str, Any]]) -> None:
        self.runs = runs
        self.listings: list[str] = []

    def __call__(self, args: list[str], **_: Any) -> subprocess.CompletedProcess[str]:
        endpoint = unquote(args[1])
        if endpoint.startswith(GREEN_RUNS_PATH):
            self.listings.append(endpoint)
            event, since, until, page = self.QUERY.search(endpoint).groups()
            low, high = datetime.fromisoformat(since), datetime.fromisoformat(until)
            hits = sorted(
                (
                    run
                    for run in self.runs
                    if run["event"] == event
                    and low <= datetime.fromisoformat(run["created_at"]) <= high
                ),
                key=lambda run: run["created_at"],
                reverse=True,
            )
            first = (int(page) - 1) * 100
            return ok({"workflow_runs": hits[first : first + 100]})
        if "/compare/" in endpoint:
            return ok({"status": "ahead"})
        if endpoint.endswith("/git/ref/heads/main"):
            return ok({"object": {"sha": MAIN_TIP}})
        raise AssertionError(f"unexpected gh call: {args}")


class PerRecordGreenMain(policy._GreenMain):
    """The reference: each record's span listed by its own `created=` range,
    as `_GreenMain._window` read it before the shared grid. A pin: it proves
    the grid answers the same, not that either answer is right."""

    def _window(self, since: str, until: str) -> list[dict[str, Any]]:
        found: list[dict[str, Any]] = []
        created = policy.quote(f"{since}..{until}", safe=":")
        for event in policy.GREEN_EVENTS:
            for page in range(1, policy.GREEN_PAGES + 1):
                answer = self._read(
                    policy.GREEN_RUNS.format(
                        self.owner, self.name, event, created, page
                    )
                )
                runs = policy.json_array(
                    policy.json_object(answer).get("workflow_runs")
                )
                found += map(policy.json_object, runs)
                if len(runs) < 100:
                    break
            else:
                raise policy.PolicyReadError(
                    f"{event} green runs: more than {policy.GREEN_PAGES} pages"
                )
        return found


def grid_run(created_at: str, **fields: Any) -> dict[str, Any]:
    return green_run(id=next(GRID_IDS), created_at=created_at) | fields


GRID_IDS = iter(range(10_000, 1_000_000))
GRID_RECORD = "2026-10-14T03:00:00Z"


def minutes_from(start: str, count: int, **fields: Any) -> list[dict[str, Any]]:
    base = datetime.fromisoformat(start)
    return [
        grid_run(
            (base + timedelta(minutes=i)).strftime("%Y-%m-%dT%H:%M:%SZ"),
            **({"run_attempt": 2} | fields),
        )
        for i in range(count)
    ]


class SharedGreenGrid(unittest.TestCase):
    """Records read main's green runs from shared `GREEN_GRID` cells, each
    page once per `read_demotion`, and each record's recovery is the one its
    own span listing gives; only a cell overflowing where the span would not
    answers differently, and that holds."""

    def recovered(
        self, green_class: type, runs: list[dict[str, Any]], created: str = GRID_RECORD
    ) -> Any:
        api = GreenRunsApi(runs)
        issue = {
            "body": DEMOTION_BODY,
            "createdAt": created,
            "userContentEdits": {"totalCount": 0, "nodes": []},
        }
        green = green_class("owner", "repo")
        green.local = False
        with mock.patch.object(policy, "gh_capture", api):
            try:
                return policy._recovered_at(issue, lambda _: False, green, NOW)
            except policy.PolicyReadError as exc:
                return exc

    def test_each_recovery_matches_the_per_record_listing(self) -> None:
        at = policy.datetime.fromisoformat
        cases = {
            "none": ([], None),
            "only before the record": ([grid_run("2026-10-13T00:00:00Z")], None),
            "at the record's own second": ([grid_run(GRID_RECORD)], None),
            "after the record": (
                [grid_run("2026-10-14T05:00:00Z")],
                at("2026-10-14T05:00:00Z"),
            ),
            "before and after": (
                [grid_run("2026-10-13T00:00:00Z"), grid_run("2026-10-15T00:00:00Z")],
                at("2026-10-15T00:00:00Z"),
            ),
            "on the line between two cells": (
                [grid_run("2026-10-19T10:00:00Z")],
                at("2026-10-19T10:00:00Z"),
            ),
            "on the line between two spans": (
                [grid_run("2026-10-21T03:00:00Z")],
                at("2026-10-21T03:00:00Z"),
            ),
            "in a later span": (
                [grid_run("2026-10-29T00:00:00Z")],
                at("2026-10-29T00:00:00Z"),
            ),
            "a schedule run beside two pages of dispatch runs": (
                [
                    *minutes_from("2026-10-15T00:00:00Z", 150),
                    grid_run("2026-10-14T04:00:00Z", event="schedule"),
                ],
                at("2026-10-14T04:00:00Z"),
            ),
            "the earliest on a second page": (
                [
                    *minutes_from("2026-10-15T00:00:00Z", 150),
                    grid_run("2026-10-14T04:00:00Z"),
                ],
                at("2026-10-14T04:00:00Z"),
            ),
        }
        for name, (runs, expected) in cases.items():
            with self.subTest(name):
                self.assertEqual(self.recovered(PerRecordGreenMain, runs), expected)
                self.assertEqual(self.recovered(policy._GreenMain, runs), expected)

    def test_a_span_past_the_page_bound_raises_though_no_cell_is(self) -> None:
        runs = [
            grid_run("2026-10-14T03:30:00Z"),
            *minutes_from("2026-10-14T04:00:00Z", 300),
            *minutes_from("2026-10-19T10:00:00Z", 199),
        ]
        for green_class in (PerRecordGreenMain, policy._GreenMain):
            with self.subTest(green_class.__name__):
                got = self.recovered(green_class, runs)
                self.assertIsInstance(got, policy.PolicyReadError)
                self.assertEqual(
                    str(got), "workflow_dispatch green runs: more than 5 pages"
                )
        for green_class in (PerRecordGreenMain, policy._GreenMain):
            self.assertEqual(
                self.recovered(green_class, runs[:-1]),
                policy.datetime.fromisoformat("2026-10-14T03:30:00Z"),
            )

    def test_a_cell_past_its_page_bound_raises_only_after_the_record(self) -> None:
        """1000 runs in the cell before the record: the cell is listed from
        the record, so it holds one run and clears, as the span does. 1000 in
        the next cell after the span ends: the span holds none of them and
        clears, but the shared cell cannot be read whole."""
        before = [
            *minutes_from("2026-10-12T11:00:00Z", 1000),
            grid_run("2026-10-14T05:00:00Z"),
        ]
        for green_class in (PerRecordGreenMain, policy._GreenMain):
            self.assertEqual(
                self.recovered(green_class, before),
                policy.datetime.fromisoformat("2026-10-14T05:00:00Z"),
            )
        after = [
            grid_run("2026-10-14T05:00:00Z"),
            *minutes_from("2026-10-21T04:00:00Z", 1000),
        ]
        self.assertEqual(
            self.recovered(PerRecordGreenMain, after),
            policy.datetime.fromisoformat("2026-10-14T05:00:00Z"),
        )
        got = self.recovered(policy._GreenMain, after)
        self.assertIsInstance(got, policy.PolicyReadError)
        self.assertEqual(
            str(got),
            "workflow_dispatch green runs: more than 10 pages"
            " in the week from 2026-10-19T10:00:00Z",
        )

    def test_a_busy_week_before_the_record_still_reads(self) -> None:
        runs = [
            *minutes_from("2026-10-12T11:00:00Z", 998),
            grid_run("2026-10-14T05:00:00Z"),
        ]
        self.assertEqual(
            self.recovered(policy._GreenMain, runs),
            policy.datetime.fromisoformat("2026-10-14T05:00:00Z"),
        )

    def read(self, records: dict[int, str], runs: list[dict[str, Any]]) -> Any:
        """`read_demotion` over open red-main records filed at `records`'
        times, with `GreenRunsApi(runs)` answering every REST read."""
        api = GreenRunsApi(runs)
        fake = RecordsFake(
            {
                n: demotion_record(
                    n, createdAt=created, state="OPEN", timelineItems={"nodes": []}
                )
                for n, created in records.items()
            }
        )

        def gh(args: list[str], **kwargs: Any) -> subprocess.CompletedProcess[str]:
            return fake(args, **kwargs) if args[:2] == ["api", "graphql"] else api(args)

        with mock.patch.object(policy, "gh_capture", gh):
            return read_demotion(), api.listings

    def test_records_filed_close_together_read_each_page_once(self) -> None:
        records = {
            1: GRID_RECORD,
            2: "2026-10-16T08:00:00Z",
            3: "2026-10-18T20:00:00Z",
        }
        result, listings = self.read(records, [grid_run("2026-10-20T00:00:00Z")])
        self.assertFalse(result.active, result.reason)
        self.assertEqual(
            result.cleared_at, policy.datetime.fromisoformat("2026-10-20T00:00:00Z")
        )
        cells = (
            f"created={GRID_RECORD}..2026-10-19T10:00:00Z",
            "created=2026-10-19T10:00:00Z..2026-10-26T10:00:00Z",
        )
        self.assertEqual(
            sorted(listings),
            sorted(
                f"{GREEN_RUNS_PATH}?branch=main&event={event}&status=success"
                f"&{cell}&per_page=100&page=1"
                for cell in cells
                for event in ("schedule", "workflow_dispatch")
            ),
        )

    def test_one_record_reads_its_first_cell_from_its_own_time(self) -> None:
        """The record's span straddles two cells: the first is listed from
        the record, not from the grid line before it; the second from its
        start."""
        result, listings = self.read(
            {1: GRID_RECORD}, [grid_run("2026-10-14T05:00:00Z")]
        )
        self.assertEqual(
            result.cleared_at, policy.datetime.fromisoformat("2026-10-14T05:00:00Z")
        )
        cells = (
            f"created={GRID_RECORD}..2026-10-19T10:00:00Z",
            "created=2026-10-19T10:00:00Z..2026-10-26T10:00:00Z",
        )
        self.assertEqual(
            sorted(listings),
            sorted(
                f"{GREEN_RUNS_PATH}?branch=main&event={event}&status=success"
                f"&{cell}&per_page=100&page=1"
                for cell in cells
                for event in ("schedule", "workflow_dispatch")
            ),
        )

    def test_a_cell_read_from_a_later_time_is_read_again_for_an_earlier_one(
        self,
    ) -> None:
        """An earlier record's later span can list a cell from inside it
        before a record filed earlier in that cell is read: that record still
        sees the green between its filing and the first listing's start."""
        at = policy.datetime.fromisoformat
        runs = [grid_run("2026-10-13T00:00:00Z"), grid_run("2026-10-14T00:00:00Z")]
        green = policy._GreenMain("owner", "repo")
        with mock.patch.object(policy, "gh_capture", GreenRunsApi(runs)):
            later = next(green.listed(at("2026-10-13T12:00:00Z"), NOW))
            earlier = next(green.listed(at("2026-10-12T12:00:00Z"), NOW))
        self.assertEqual(
            (later["created_at"], earlier["created_at"]),
            ("2026-10-14T00:00:00Z", "2026-10-13T00:00:00Z"),
        )

    def test_a_span_past_the_page_bound_holds_the_record(self) -> None:
        runs = [
            grid_run("2026-10-14T03:30:00Z"),
            *minutes_from("2026-10-14T04:00:00Z", 300),
            *minutes_from("2026-10-19T10:00:00Z", 199),
        ]
        with contextlib.redirect_stderr(io.StringIO()) as err:
            result, _ = self.read({1: GRID_RECORD}, runs)
        self.assertEqual((result.active, result.reason), (True, "#1 open"))
        self.assertIn(
            "recovery read failed: workflow_dispatch green runs", err.getvalue()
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


ISSUE = 40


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


OUTSIDER = "outsider"


class VouchHoldOn(unittest.TestCase):
    """Runs with `merge.vouch-provenance-hold` true; a test sets
    `self.vouch_holds.return_value = False` for the default."""

    def setUp(self) -> None:
        super().setUp()
        patcher = mock.patch.object(policy, "vouch_provenance_holds", return_value=True)
        self.vouch_holds = patcher.start()
        self.addCleanup(patcher.stop)

    def switched_off(self) -> contextlib.AbstractContextManager[io.StringIO]:
        """The switch off, with stderr captured for its log line."""
        self.vouch_holds.return_value = False
        return contextlib.redirect_stderr(io.StringIO())


class IssueVouch(VouchHoldOn):
    """The local gate merges only work a human vouched for: a write-access
    human wrote the linked issue, or one applied the admission label in
    person with no body edit after it."""

    TIMELINE = f"repos/{REPO}/issues/{ISSUE}/timeline?per_page=100"

    def outside_issue(
        self, labels: list[str], labeler: dict[str, str], edited: str | None = None
    ) -> GhFake:
        gh = eligibility_fake(
            self,
            issue={
                "author": user(OUTSIDER),
                "lastEditedAt": edited,
                "labels": {
                    "totalCount": len(labels),
                    "nodes": [{"name": n} for n in labels],
                },
            },
        )
        gh.rest[self.TIMELINE] = [
            {
                "event": "labeled",
                "label": {"name": n},
                "actor": labeler,
                "created_at": "2026-10-11T09:00:00Z",
            }
            for n in labels
        ]
        return gh

    def test_a_human_authored_issue_passes(self) -> None:
        eligibility_fake(self, issue={"labels": {"totalCount": 0, "nodes": []}})
        self.assertTrue(eligibility().eligible)

    def test_an_untriaged_outside_issue_is_refused(self) -> None:
        self.outside_issue([], {"login": OPERATOR, "type": "User"})
        self.assertEqual(
            eligibility().reason,
            "issue-not-vouched:no-human-author-or-admission-label",
        )

    def test_an_outside_issue_labeled_by_the_lane_identity_is_refused(self) -> None:
        self.outside_issue(["agent-ready"], {"login": IDENTITY, "type": "Bot"})
        self.assertEqual(eligibility().reason, "issue-not-vouched:labeler-not-human")

    def test_an_outside_issue_a_human_labeled_agent_ready_passes(self) -> None:
        self.outside_issue(["Agent-Ready"], {"login": OPERATOR, "type": "User"})
        result = eligibility()
        self.assertTrue(result.eligible, result.reason)

    def test_a_body_edit_after_the_label_is_refused(self) -> None:
        self.outside_issue(
            ["agent-ready"],
            {"login": OPERATOR, "type": "User"},
            edited="2026-10-11T10:00:00Z",
        )
        self.assertEqual(
            eligibility().reason, "issue-not-vouched:body-edited-after-label"
        )

    def test_the_admission_label_is_the_resolved_one(self) -> None:
        self.outside_issue(["agent-ready"], {"login": OPERATOR, "type": "User"})
        self.assertEqual(
            eligibility("ready-for-agent").reason,
            "issue-not-vouched:no-human-author-or-admission-label",
        )
        self.outside_issue(["ready-for-agent"], {"login": OPERATOR, "type": "User"})
        self.assertTrue(eligibility("ready-for-agent").eligible)

    def test_the_admission_label_reads_the_tracker_config(self) -> None:
        gh = GhFake().install(self)
        path = f"repos/{REPO}/contents/{TRACKER_YAML}?ref=main"
        mapped = (
            "tracker:\n  config:\n    role_labels:\n      autonomous-eligible: go\n"
        )
        gh.rest[path] = {
            "type": "file",
            "encoding": "base64",
            "content": base64.b64encode(mapped.encode()).decode(),
        }
        self.assertEqual(policy.admission_label("owner", "repo", "main"), "go")
        gh.rest[path] = 404
        gh.rest[f"repos/{REPO}/contents?ref=main"] = []
        self.assertEqual(policy.admission_label("owner", "repo", "main"), "agent-ready")

    def test_an_admission_label_applied_through_an_app_is_refused(self) -> None:
        gh = self.outside_issue(["agent-ready"], {"login": OPERATOR, "type": "User"})
        gh.rest[self.TIMELINE][0]["performed_via_github_app"] = {"slug": "agent"}
        self.assertEqual(eligibility().reason, "issue-not-vouched:labeler-via-app")

    def test_an_admission_label_from_a_read_only_person_is_refused(self) -> None:
        self.outside_issue(["agent-ready"], {"login": "reader", "type": "User"})
        self.assertEqual(eligibility().reason, "issue-not-vouched:labeler-not-human")

    def test_a_failed_timeline_read_refuses(self) -> None:
        gh = self.outside_issue(["agent-ready"], {"login": OPERATOR, "type": "User"})
        gh.rest[self.TIMELINE] = 502
        result = eligibility()
        self.assertFalse(result.eligible)
        self.assertTrue(result.reason.startswith("unreadable:"), result.reason)

    def test_a_title_rename_after_the_label_is_refused(self) -> None:
        gh = self.outside_issue(["agent-ready"], {"login": OPERATOR, "type": "User"})
        gh.rest[self.TIMELINE].append(
            {
                "event": "renamed",
                "actor": {"login": OUTSIDER, "type": "User"},
                "rename": {"from": "Fix a typo", "to": "Rewrite the merge gate"},
                "created_at": "2026-10-11T10:00:00Z",
            }
        )
        self.assertEqual(
            eligibility().reason, "issue-not-vouched:title-edited-after-label"
        )
        gh.rest[self.TIMELINE][-1]["created_at"] = "2026-10-11T08:00:00Z"
        self.assertTrue(eligibility().eligible)

    def test_a_retitle_with_no_recorded_actor_is_refused(self) -> None:
        gh = eligibility_fake(self, issue={"labels": {"totalCount": 0, "nodes": []}})
        gh.rest[self.TIMELINE] = [
            {
                "event": "renamed",
                "actor": None,
                "rename": {"from": "Fix a typo", "to": "Rewrite the merge gate"},
                "created_at": "2026-10-11T10:00:00Z",
            }
        ]
        self.assertEqual(
            eligibility().reason, "issue-not-vouched:title-edited-by-non-human"
        )

    def test_a_human_relabel_after_a_non_human_retitle_vouches(self) -> None:
        gh = eligibility_fake(
            self,
            issue={"labels": {"totalCount": 1, "nodes": [{"name": "agent-ready"}]}},
        )
        gh.rest[self.TIMELINE] = [
            {
                "event": "renamed",
                "actor": {"login": "agent-lanes[bot]", "type": "Bot"},
                "rename": {"from": "Fix a typo", "to": "Rewrite the merge gate"},
                "created_at": "2026-10-11T10:00:00Z",
            },
            {
                "event": "labeled",
                "label": {"name": "agent-ready"},
                "actor": {"login": OPERATOR, "type": "User"},
                "created_at": "2026-10-11T11:00:00Z",
            },
        ]
        result = eligibility()
        self.assertTrue(result.eligible, result.reason)
        gh.rest[self.TIMELINE][1]["created_at"] = "2026-10-11T09:00:00Z"
        self.assertEqual(
            eligibility().reason, "issue-not-vouched:title-edited-by-non-human"
        )

    def test_an_admission_label_with_no_labeled_event_is_refused(self) -> None:
        gh = self.outside_issue(["agent-ready"], {"login": OPERATOR, "type": "User"})
        gh.rest[self.TIMELINE] = []
        self.assertEqual(eligibility().reason, "issue-not-vouched:no-labeled-event")
        with mock.patch.object(policy, "_label_provenance", return_value=None):
            self.assertEqual(eligibility().reason, "issue-not-vouched:no-labeled-event")

    def tracker(self, gh: GhFake, text: str) -> None:
        gh.rest[f"repos/{REPO}/contents/{TRACKER_YAML}?ref=main"] = {
            "type": "file",
            "encoding": "base64",
            "content": base64.b64encode(text.encode()).decode(),
        }

    def test_the_production_default_reads_the_tracker_at_the_base(self) -> None:
        gh = eligibility_fake(
            self,
            pr={"baseRefName": "main"},
            issue={
                "author": user(OUTSIDER),
                "labels": {"totalCount": 1, "nodes": [{"name": "ready-for-agent"}]},
            },
        )
        gh.rest[self.TIMELINE] = [
            {
                "event": "labeled",
                "label": {"name": "ready-for-agent"},
                "actor": {"login": OPERATOR, "type": "User"},
                "created_at": "2026-10-11T09:00:00Z",
            }
        ]
        self.tracker(
            gh,
            "tracker:\n  config:\n    role_labels:\n      autonomous-eligible: ready-for-agent\n",
        )
        production = policy.eligibility(
            REPO, 7, agent_identity=IDENTITY, permission=HUMANS
        )
        self.assertTrue(production.eligible, production.reason)

    def test_a_tracker_config_that_does_not_parse_refuses_unreadable(self) -> None:
        gh = self.outside_issue(["agent-ready"], {"login": OPERATOR, "type": "User"})
        gh.graphql["PolicyEligibility"]["repository"]["pullRequest"]["baseRefName"] = (
            "main"
        )
        self.tracker(gh, "tracker: {provider: github}\n")
        result = policy.eligibility(REPO, 7, agent_identity=IDENTITY, permission=HUMANS)
        self.assertFalse(result.eligible)
        self.assertTrue(result.reason.startswith("unreadable:"), result.reason)

    def edited_issue(self, editor: dict[str, str]) -> GhFake:
        created = "2026-10-10T09:00:00Z"
        gh = eligibility_fake(self, issue={"lastEditedAt": "2026-10-11T10:00:00Z"})
        gh.graphql["PolicyDemotionRecord"] = {
            "repository": {
                "issue": {
                    "number": ISSUE,
                    "createdAt": created,
                    "author": user(OPERATOR),
                    "userContentEdits": {
                        "totalCount": 2,
                        "nodes": [
                            {
                                "editedAt": "2026-10-11T10:00:00Z",
                                "deletedAt": None,
                                "editor": editor,
                                "diff": "rewritten",
                            },
                            {
                                "editedAt": created,
                                "deletedAt": None,
                                "editor": user(OPERATOR),
                                "diff": "original",
                            },
                        ],
                    },
                }
            }
        }
        return gh

    def test_a_human_issue_rewritten_by_the_lane_app_is_refused(self) -> None:
        self.edited_issue(bot("agent-lanes"))
        self.assertEqual(
            eligibility().reason, "issue-not-vouched:body-edited-by-non-human"
        )

    def test_a_human_issue_retitled_by_a_non_human_is_refused(self) -> None:
        gh = eligibility_fake(self, issue={"labels": {"totalCount": 0, "nodes": []}})
        rename = {
            "event": "renamed",
            "actor": {"login": IDENTITY, "type": "Bot"},
            "rename": {"from": "Fix a typo", "to": "Rewrite the merge gate"},
            "created_at": "2026-10-11T10:00:00Z",
        }
        gh.rest[self.TIMELINE] = [rename]
        self.assertEqual(
            eligibility().reason, "issue-not-vouched:title-edited-by-non-human"
        )
        rename["actor"] = {"login": OPERATOR, "type": "User"}
        rename["performed_via_github_app"] = {"slug": "agent"}
        self.assertEqual(
            eligibility().reason, "issue-not-vouched:title-edited-by-non-human"
        )
        del rename["performed_via_github_app"]
        result = eligibility()
        self.assertTrue(result.eligible, result.reason)

    def test_with_the_switch_off_a_bot_s_label_retitle_or_edit_keeps_the_vouch(
        self,
    ) -> None:
        cases = {
            "lane-labeled outside issue": lambda: self.outside_issue(
                ["agent-ready"], {"login": IDENTITY, "type": "Bot"}
            ),
            "label through an App": lambda: (
                self.outside_issue(["agent-ready"], {"login": OPERATOR, "type": "User"})
                .rest[self.TIMELINE][0]
                .update(performed_via_github_app={"slug": "a"})
            ),
            "lane-rewritten human issue": lambda: self.edited_issue(bot("agent-lanes")),
            "lane-retitled human issue": lambda: eligibility_fake(
                self, issue={"labels": {"totalCount": 0, "nodes": []}}
            ).rest.__setitem__(
                self.TIMELINE,
                [
                    {
                        "event": "renamed",
                        "actor": {"login": IDENTITY, "type": "Bot"},
                        "created_at": "2026-10-11T10:00:00Z",
                    }
                ],
            ),
        }
        for name, build in cases.items():
            with self.subTest(name), self.switched_off() as err:
                build()
                result = eligibility()
                self.assertTrue(result.eligible, result.reason)
                self.assertIn("merge.vouch-provenance-hold is off", err.getvalue())

    def test_with_the_switch_off_an_edit_after_the_label_or_no_actor_still_refuses(
        self,
    ) -> None:
        with self.switched_off():
            self.outside_issue(
                ["agent-ready"],
                {"login": IDENTITY, "type": "Bot"},
                edited="2026-10-11T10:00:00Z",
            )
            self.assertEqual(
                eligibility().reason, "issue-not-vouched:body-edited-after-label"
            )
            self.outside_issue(["agent-ready"], None)
            self.assertEqual(
                eligibility().reason, "issue-not-vouched:labeler-not-human"
            )
            gh = eligibility_fake(
                self, issue={"labels": {"totalCount": 0, "nodes": []}}
            )
            gh.rest[self.TIMELINE] = [
                {
                    "event": "renamed",
                    "actor": None,
                    "created_at": "2026-10-11T10:00:00Z",
                }
            ]
            self.assertEqual(
                eligibility().reason, "issue-not-vouched:title-edited-by-non-human"
            )
            self.edited_issue(None)
            self.assertEqual(
                eligibility().reason, "issue-not-vouched:body-edited-by-non-human"
            )

    def test_a_human_relabel_after_a_lane_rewrite_vouches(self) -> None:
        gh = self.edited_issue(bot("agent-lanes"))
        issue = gh.graphql["PolicyEligibility"]["repository"]["pullRequest"][
            "closingIssuesReferences"
        ]["nodes"][0]
        issue["labels"] = {"totalCount": 1, "nodes": [{"name": "agent-ready"}]}
        gh.rest[self.TIMELINE] = [
            {
                "event": "labeled",
                "label": {"name": "agent-ready"},
                "actor": {"login": OPERATOR, "type": "User"},
                "created_at": "2026-10-11T11:00:00Z",
            }
        ]
        result = eligibility()
        self.assertTrue(result.eligible, result.reason)
        gh.rest[self.TIMELINE][0]["created_at"] = "2026-10-11T09:00:00Z"
        self.assertEqual(
            eligibility().reason, "issue-not-vouched:body-edited-by-non-human"
        )

    def test_a_human_issue_edited_only_by_its_author_passes(self) -> None:
        self.edited_issue(user(OPERATOR))
        result = eligibility()
        self.assertTrue(result.eligible, result.reason)

    def test_an_incomplete_edit_history_refuses(self) -> None:
        gh = self.edited_issue(user(OPERATOR))
        record = gh.graphql["PolicyDemotionRecord"]["repository"]["issue"]
        record["userContentEdits"]["totalCount"] = 101
        self.assertEqual(
            eligibility().reason, "issue-not-vouched:edit-history-incomplete"
        )


class Eligibility(VouchHoldOn):
    def test_a_lane_authored_pr_with_one_issue_and_an_earlier_claim(
        self,
    ) -> None:
        eligibility_fake(self)
        result = eligibility()
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(result.issue, ISSUE)

    def test_a_structural_unknown_or_class_less_issue_is_eligible(self) -> None:
        for name, labels in (
            ("structural", ["work-class: structural"]),
            ("class-less", []),
            ("unknown class", ["work-class: bespoke"]),
        ):
            with self.subTest(name):
                eligibility_fake(
                    self,
                    issue={
                        "labels": {
                            "totalCount": len(labels),
                            "nodes": [{"name": n} for n in labels],
                        }
                    },
                )
                result = eligibility()
                self.assertTrue(result.eligible, result.reason)
                self.assertEqual(result.issue, ISSUE)

    def test_an_untrusted_provenance_issue_is_held(self) -> None:
        for label in (
            "provenance: untrusted",
            "Work-Class: Untrusted-Provenance",
            " provenance: untrusted ",
            "work-class:untrusted-provenance",
            "work-class: untrusted_provenance",
            "work-class: untrusted–provenance",
            "untrusted-provenance",
        ):
            with self.subTest(label):
                eligibility_fake(
                    self,
                    issue={
                        "labels": {
                            "totalCount": 2,
                            "nodes": [
                                {"name": "work-class: mechanical"},
                                {"name": label},
                            ],
                        }
                    },
                )
                result = eligibility()
                self.assertFalse(result.eligible)
                self.assertEqual(result.reason, "untrusted-provenance")

    def test_unreadable_issue_labels_hold(self) -> None:
        eligibility_fake(
            self, issue={"labels": {"totalCount": 101, "nodes": [{"name": "a"}]}}
        )
        self.assertEqual(eligibility().reason, "issue-labels-unreadable")

    def test_fork_and_dependency_prs_are_ineligible(self) -> None:
        for name, pr, reason in (
            ("cross repository", {"isCrossRepository": True}, "fork"),
            ("other head owner", {"headRepositoryOwner": {"login": "someone"}}, "fork"),
            ("dependabot", {"author": bot("dependabot")}, "dependency-manager"),
        ):
            with self.subTest(name):
                eligibility_fake(self, pr=pr)
                self.assertEqual(eligibility().reason, reason)

    def test_a_human_pr_needs_the_opt_in_label_from_a_human(self) -> None:
        gh = eligibility_fake(self, pr={"author": user(OPERATOR)})
        self.assertEqual(eligibility().reason, "not-lane-authored-or-opted-in")

        labeled = {"totalCount": 1, "nodes": [{"name": policy.OPT_IN_LABEL}]}
        gh = eligibility_fake(self, pr={"author": user(OPERATOR), "labels": labeled})
        gh.rest[f"repos/{REPO}/issues/7/timeline?per_page=100"] = [
            {
                "event": "labeled",
                "label": {"name": policy.OPT_IN_LABEL},
                "actor": {"login": "maintainer", "type": "User"},
                "created_at": "2026-10-12T12:30:00Z",
            },
        ]
        self.assertTrue(eligibility().eligible)

        gh.rest[f"repos/{REPO}/issues/7/timeline?per_page=100"] = [
            {
                "event": "labeled",
                "label": {"name": policy.OPT_IN_LABEL},
                "actor": {"login": "agent-lanes[bot]", "type": "Bot"},
                "created_at": "2026-10-12T12:30:00Z",
            },
        ]
        self.assertEqual(eligibility().reason, "opt-in-label:labeler-not-human")
        with self.switched_off() as err:
            result = eligibility()
        self.assertTrue(result.eligible, result.reason)
        self.assertIn(
            "labeler-not-human: merge.vouch-provenance-hold is off", err.getvalue()
        )

    def test_the_enqueue_recheck_reads_the_opt_in_again(self) -> None:
        def recheck() -> str | None:
            return policy.recheck_opt_in(
                REPO, 7, agent_identity=IDENTITY, permission=HUMANS
            )

        eligibility_fake(self, pr={"author": user(OPERATOR)})
        self.assertEqual(recheck(), "not-lane-authored-or-opted-in")

        labeled = {"totalCount": 1, "nodes": [{"name": policy.OPT_IN_LABEL}]}
        gh = eligibility_fake(self, pr={"author": user(OPERATOR), "labels": labeled})
        gh.rest[f"repos/{REPO}/issues/7/timeline?per_page=100"] = [
            {
                "event": "labeled",
                "label": {"name": policy.OPT_IN_LABEL},
                "actor": {"login": "maintainer", "type": "User"},
                "created_at": "2026-10-12T12:30:00Z",
            },
            {
                "event": "unlabeled",
                "label": {"name": policy.OPT_IN_LABEL},
                "actor": {"login": "maintainer", "type": "User"},
                "created_at": "2026-10-12T12:40:00Z",
            },
            {
                "event": "labeled",
                "label": {"name": policy.OPT_IN_LABEL},
                "actor": {"login": "some-app[bot]", "type": "Bot"},
                "created_at": "2026-10-12T12:45:00Z",
            },
        ]
        self.assertEqual(recheck(), "opt-in-label:labeler-not-human")

        eligibility_fake(self)
        self.assertIsNone(recheck())

    def test_exactly_one_same_repository_linked_issue(self) -> None:
        second = {
            "number": 41,
            "lastEditedAt": None,
            "repository": {"nameWithOwner": REPO},
            "labels": {"totalCount": 0, "nodes": []},
        }
        eligibility_fake(self, issues=[])
        self.assertEqual(eligibility().reason, "linked-issues:0")
        first = {
            "number": ISSUE,
            "lastEditedAt": None,
            "repository": {"nameWithOwner": REPO},
            "labels": {"totalCount": 1, "nodes": [{"name": "work-class: mechanical"}]},
        }
        eligibility_fake(self, issues=[first, second])
        self.assertEqual(eligibility().reason, "linked-issues:2")
        eligibility_fake(self, issue={"repository": {"nameWithOwner": "other/repo"}})
        self.assertEqual(eligibility().reason, "linked-issue-other-repository")

    def test_a_class_label_s_provenance_no_longer_refuses(self) -> None:
        gh = eligibility_fake(self)
        gh.rest[f"repos/{REPO}/issues/{ISSUE}/timeline?per_page=100"] = [
            {
                "event": "labeled",
                "label": {"name": "work-class: structural"},
                "actor": {"login": "agent-lanes[bot]", "type": "Bot"},
                "created_at": "2026-10-11T09:00:00Z",
            },
        ]
        self.assertIsNone(eligibility().reason)

        IssueVouch.edited_issue(self, user(OPERATOR))
        self.assertIsNone(eligibility().reason)

    def test_the_lane_claim_must_predate_the_pr(self) -> None:
        gh = eligibility_fake(self)
        late = {"holder": IDENTITY}
        gh.rest[f"repos/{REPO}/issues/{ISSUE}/comments?per_page=100"] = [
            {
                "body": f"{policy.LEASE_MARKER}{json.dumps(late)} -->",
                "created_at": "2026-10-12T12:00:01Z",
            },
        ]
        self.assertEqual(eligibility().reason, "claim-missing")

        for poster in (
            {"login": "stranger", "type": "User"},
            {"login": OPERATOR, "type": "User"},
            {"login": "agent-lanes", "type": "User"},
            {"login": "other-app[bot]", "type": "Bot"},
        ):
            with self.subTest(poster):
                gh.rest[f"repos/{REPO}/issues/{ISSUE}/comments?per_page=100"] = [
                    lease_comment(IDENTITY, "2026-10-12T11:00:00Z", poster)
                ]
                self.assertEqual(eligibility().reason, "claim-missing")

        other = {"holder": OPERATOR}
        gh.rest[f"repos/{REPO}/issues/{ISSUE}/comments?per_page=100"] = [
            {
                "body": f"{policy.LEASE_MARKER}{json.dumps(other)} -->",
                "created_at": "2026-10-12T11:00:00Z",
            },
        ]
        self.assertEqual(eligibility().reason, "claim-missing")


class EligibilityAgentSignals(unittest.TestCase):
    """An App acting on a human's token is not the human, so only a human in
    person may lift the untrusted-provenance hold. No other class label's
    history is read."""

    TIMELINE = f"repos/{REPO}/issues/{ISSUE}/timeline?per_page=100"

    def unlabeled(
        self, label: str, actor: dict[str, str], via: Any = None
    ) -> dict[str, Any]:
        return {
            "event": "unlabeled",
            "label": {"name": label},
            "actor": actor,
            "performed_via_github_app": via,
            "created_at": "2026-10-11T10:00:00Z",
        }

    def test_a_class_label_applied_through_an_app_stays_eligible(self) -> None:
        gh = eligibility_fake(self)
        gh.rest[self.TIMELINE][0]["performed_via_github_app"] = {"slug": "agent"}
        self.assertTrue(eligibility().eligible)

    def test_the_trust_label_removed_by_a_non_human_is_held(self) -> None:
        for actor, via in (
            ({"login": IDENTITY, "type": "Bot"}, None),
            ({"login": OPERATOR, "type": "User"}, {"slug": "agent"}),
        ):
            with self.subTest(actor=actor, via=via):
                gh = eligibility_fake(self)
                gh.rest[self.TIMELINE].append(
                    self.unlabeled("Provenance: Untrusted", actor, via)
                )
                self.assertEqual(
                    eligibility().reason, "untrusted-provenance-removed-by-non-human"
                )

    def test_another_class_label_removed_by_a_non_human_stays_eligible(self) -> None:
        for label in ("work-class: structural", "work-class: scoped"):
            with self.subTest(label):
                gh = eligibility_fake(self)
                gh.rest[self.TIMELINE].append(
                    self.unlabeled(label, {"login": IDENTITY, "type": "Bot"})
                )
                self.assertTrue(eligibility().eligible)

    def test_a_human_removing_the_trust_label_lifts_the_hold(self) -> None:
        gh = eligibility_fake(self)
        gh.rest[self.TIMELINE].append(
            self.unlabeled("provenance: untrusted", {"login": OPERATOR, "type": "User"})
        )
        self.assertTrue(eligibility().eligible)

    def test_an_unreadable_timeline_is_ineligible(self) -> None:
        gh = eligibility_fake(self)
        gh.rest[self.TIMELINE] = 502
        result = eligibility()
        self.assertFalse(result.eligible)
        self.assertTrue(result.reason.startswith("unreadable"), result.reason)


class ChangedFiles(unittest.TestCase):
    """Git modes come from the trees API, which the PR files API omits."""

    HEAD = "e" * 40

    def test_modes_come_from_the_head_and_base_trees(self) -> None:
        gh = GhFake().install(self)
        gh.rest[f"repos/{REPO}/pulls/7/files?per_page=100"] = [
            {
                "filename": "docs/a.md",
                "status": "modified",
                "additions": 1,
                "deletions": 0,
                "patch": "@@",
            },
            {
                "filename": "docs/b.md",
                "previous_filename": "docs/old.md",
                "status": "renamed",
                "additions": 0,
                "deletions": 0,
            },
        ]
        gh.rest[f"repos/{REPO}/git/trees/{self.HEAD}?recursive=1"] = {
            "truncated": False,
            "tree": [
                {"path": "docs/a.md", "mode": "100755"},
                {"path": "docs/b.md", "mode": "120000"},
            ],
        }
        gh.rest[f"repos/{REPO}/git/trees/{SHA}?recursive=1"] = {
            "truncated": False,
            "tree": [
                {"path": "docs/a.md", "mode": "100644"},
                {"path": "docs/old.md", "mode": "100644"},
            ],
        }
        pr = {
            "number": 7,
            "changed_files": 2,
            "head": {"sha": self.HEAD},
            "base": {"sha": SHA},
        }
        files, complete = policy.changed_files(REPO, pr)
        self.assertTrue(complete)
        self.assertEqual(
            [(f.path, f.mode, f.previous_mode, f.has_patch) for f in files],
            [
                ("docs/a.md", "100755", "100644", True),
                ("docs/b.md", "120000", "100644", False),
            ],
        )

    def test_blob_ids_come_from_the_head_and_base_trees(self) -> None:
        gh = GhFake().install(self)
        gh.rest[f"repos/{REPO}/pulls/7/files?per_page=100"] = [
            {
                "filename": "docs/b.md",
                "previous_filename": "docs/old.md",
                "status": "renamed",
                "additions": 0,
                "deletions": 0,
            },
            {
                "filename": "docs/e.md",
                "status": "added",
                "additions": 0,
                "deletions": 0,
            },
        ]
        gh.rest[f"repos/{REPO}/git/trees/{self.HEAD}?recursive=1"] = {
            "truncated": False,
            "tree": [
                {"path": "docs/b.md", "mode": "100644", "sha": "b" * 40},
                {"path": "docs/e.md", "mode": "100644", "sha": "e" * 40},
            ],
        }
        gh.rest[f"repos/{REPO}/git/trees/{SHA}?recursive=1"] = {
            "truncated": False,
            "tree": [{"path": "docs/old.md", "mode": "100644", "sha": "a" * 40}],
        }
        pr = {
            "number": 7,
            "changed_files": 2,
            "head": {"sha": self.HEAD},
            "base": {"sha": SHA},
        }
        files, _ = policy.changed_files(REPO, pr)
        self.assertEqual(
            [(f.path, f.blob, f.previous_blob) for f in files],
            [("docs/b.md", "b" * 40, "a" * 40), ("docs/e.md", "e" * 40, None)],
        )

    def test_a_truncated_tree_is_incomplete(self) -> None:
        gh = GhFake().install(self)
        gh.rest[f"repos/{REPO}/pulls/7/files?per_page=100"] = []
        for sha in (self.HEAD, SHA):
            gh.rest[f"repos/{REPO}/git/trees/{sha}?recursive=1"] = {
                "truncated": True,
                "tree": [],
            }
        pr = {
            "number": 7,
            "changed_files": 0,
            "head": {"sha": self.HEAD},
            "base": {"sha": SHA},
        }
        self.assertEqual(policy.changed_files(REPO, pr), ((), False))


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
                    policy.os, "access", side_effect=lambda p, _m: p == root / "a"
                ),
                mock.patch.object(policy.os, "getuid", return_value=-1, create=True),
            ):
                self.assertTrue(policy._lane_writable(target))
            with (
                mock.patch.object(policy.os, "access", return_value=False),
                mock.patch.object(policy.os, "getuid", return_value=-1, create=True),
            ):
                self.assertFalse(policy._lane_writable(target))


EVALUATION = (
    "Effective promotion state (evaluation mode):\n"
    "- C2-auto-merge: bound promoted -> effective promoted\n"
    "- C3-auto-merge: bound unpromoted -> effective unpromoted\n"
)


def _host_configures_promotion() -> bool:
    """Host managed settings that set these options would decide the result."""
    managed = pathlib.Path("/etc/claude-code")
    files = [managed / "managed-settings.json", *managed.glob("managed-settings.d/*")]
    for path in files:
        try:
            if "promotion_evidence_" in path.read_text(encoding="utf-8"):
                return True
        except OSError:
            continue
    return False


@unittest.skipIf(_host_configures_promotion(), "host managed settings set the options")
@needs_node
class RealResolver(unittest.TestCase):
    """`read_promotion` runs the real `resolve-promotion-evidence.mjs`, copied
    into a marketplace install layout so it finds its user settings there. The
    checker is the operator's program, so a recording stub stands in for it.

    Every file here is the test user's own, so the resolver's own writability
    check would refuse first; the cases run its `main()` through a seam wrapper
    that judges every path administrator-owned, leaving the gate's
    `writable` as the layer under test."""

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
        patcher = mock.patch.object(policy, "PROMOTION_RESOLVER", seam)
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
            "worktrees": lambda c: [str(self.checkout)],
            "writable": lambda p: False,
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
        """Set the age bound to 24 hours and write the publisher's sidecar for
        the source, generated `age` ago; return its `generated_at`."""
        import hashlib

        settings = json.loads(self.settings.read_text(encoding="utf-8"))
        options = settings["pluginConfigs"]["source-control@mkt"]["options"]
        options["promotion_evidence_max_age_hours"] = "24"
        self.settings.write_text(json.dumps(settings), encoding="utf-8")
        generated = (
            (policy.datetime.now(policy.UTC) - age)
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
        start = policy.datetime(2026, 10, 11, 7, 0, 0, 500000, tzinfo=policy.UTC)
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
        start = policy.datetime(2026, 10, 11, 7, 0, 0, tzinfo=policy.UTC)
        generated = self.bound_and_sidecar(timedelta(hours=25))
        result = self.read(window_start=start)
        self.assertEqual(
            result.reason,
            f"promotion_evidence_source {self.source} is stale: generated_at "
            f"{generated} is older than promotion_evidence_max_age_hours 24",
        )
        self.assertFalse(result.promoted("C2"))

    def test_a_surface_in_a_sibling_worktree_refuses(self) -> None:
        result = self.read(worktrees=lambda c: [str(self.checkout), str(self.ops)])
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
        with mock.patch.object(policy, "PROMOTION_RESOLVER", self.resolver):
            result = self.read()
        self.assertEqual(
            result.reason,
            "writability-unverifiable-on-win32"
            if sys.platform == "win32"
            else "lane-writable:promotion_evidence_checker",
        )
        self.assertFalse(result.promoted("C2"))


class ReadPromotion(unittest.TestCase):
    """The resolver call shape, with the resolver itself stubbed."""

    CELLS = {c: {"effective": "promoted"} for c in policy.PROMOTABLE_CELLS}

    def run_resolver(
        self, payload: dict[str, Any] | None = None, **kwargs: Any
    ) -> tuple[Any, list[list[str]]]:
        seen: list[list[str]] = []
        options = {
            o: {"value": f"/opt/p/{o}", "scope": "managed", "file": "/etc/m.json"}
            for o in policy.PROMOTION_OPTIONS
        }

        def fake_run(argv: list[str], **_: Any) -> Any:
            seen.append(argv)
            answer = payload or {
                "failClosedReason": None,
                "options": options,
                "cells": self.CELLS,
            }
            return subprocess.CompletedProcess(argv, 0, json.dumps(answer), "")

        arguments: dict[str, Any] = {
            "checkout": pathlib.Path("/w/main"),
            "window_start": None,
            "worktrees": lambda c: [],
            "writable": lambda p: False,
        }
        with mock.patch.object(policy, "run_command", fake_run):
            result = policy.read_promotion(**(arguments | kwargs))
        return result, seen

    def test_every_worktree_is_a_root_the_resolver_refuses(self) -> None:
        roots = ["/w/main", "/w/sibling"]
        _, seen = self.run_resolver(worktrees=lambda c: roots)
        argv = seen[0]
        passed = [argv[i + 1] for i, a in enumerate(argv) if a == "--worktree-root"]
        self.assertEqual(passed, roots)

    def test_unlisted_worktrees_promote_nothing(self) -> None:
        result, seen = self.run_resolver(worktrees=lambda c: None)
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
        with mock.patch.object(policy, "run_command", return_value=proc):
            self.assertEqual(
                policy.worktree_roots(pathlib.Path("/w/main")), ["/w/main", "/w/side"]
            )
        failed = subprocess.CompletedProcess([], 128, "", "not a git repository")
        with mock.patch.object(policy, "run_command", return_value=failed):
            self.assertIsNone(policy.worktree_roots(pathlib.Path("/w/main")))

    def test_credential_roots_check_only_their_settings_file(self) -> None:
        absent = "/nonexistent-probe-host/creds"
        creds_file = "/etc/claude-code/managed-settings.d/20-creds.json"
        payload = {
            "failClosedReason": None,
            "options": {
                o: {"value": f"/opt/p/{o}", "scope": "managed", "file": "/etc/m.json"}
                for o in policy.PROMOTION_OPTIONS
            }
            | {
                "promotion_evidence_credential_roots": {
                    "value": absent,
                    "scope": "managed",
                    "file": creds_file,
                }
            },
            "cells": self.CELLS,
        }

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
        payload = {
            "failClosedReason": None,
            "options": {
                o: {"value": f"/opt/p/{o}", "scope": "managed", "file": "/etc/m.json"}
                for o in policy.PROMOTION_OPTIONS
            }
            | {
                "promotion_evidence_max_age_hours": {
                    "value": "24",
                    "scope": "managed",
                    "file": bound_file,
                }
            },
            "cells": self.CELLS,
        }
        result, _ = self.run_resolver(
            payload, writable=lambda p: p == pathlib.Path(bound_file)
        )
        self.assertEqual(
            result.reason, "settings-lane-writable:promotion_evidence_max_age_hours"
        )
        result, _ = self.run_resolver(payload, writable=lambda p: False)
        self.assertIsNone(result.reason)
        self.assertTrue(result.promoted("C3"))

    def test_unset_credential_roots_are_not_a_refusal(self) -> None:
        result, _ = self.run_resolver()
        self.assertIsNone(result.reason)
        unfiled = {
            "failClosedReason": None,
            "cells": self.CELLS,
            "options": {
                o: {"value": "/opt/p", "scope": "managed", "file": "/etc/m.json"}
                for o in policy.PROMOTION_OPTIONS
            }
            | {"promotion_evidence_credential_roots": {"value": "/srv/probe-creds"}},
        }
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
        options = {
            o: {"value": f"/opt/p/{o}", "scope": "managed", "file": "/etc/m.json"}
            for o in policy.PROMOTION_OPTIONS
        }
        payload = {"failClosedReason": None, "options": options, "cells": cells}
        result, _ = self.run_resolver(payload)
        self.assertTrue(result.promoted("C2"))
        self.assertFalse(result.promoted("C3"))
        self.assertTrue(result.promoted("merge"))
        self.assertFalse(result.promoted("merge-reviewed"))
        payload["cells"] = self.CELLS | {"C2-auto-merge": {"effective": "unpromoted"}}
        result, _ = self.run_resolver(payload)
        self.assertFalse(result.promoted("C2"))
        self.assertFalse(result.promoted("C3"))

    def test_a_fail_closed_resolver_promotes_nothing(self) -> None:
        payload = {"failClosedReason": "checker exited 1", "cells": {}}
        result, _ = self.run_resolver(payload)
        self.assertEqual(result.reason, "checker exited 1")
        self.assertFalse(result.promoted("C2"))


class EntryHold(VouchHoldOn):
    """D3: a hold that lands on a queued identity entry after the enqueue."""

    def fake(self, **pr: Any) -> GhFake:
        gh = GhFake().install(self)
        gh.graphql["PolicyEntryHold"] = {
            "repository": {
                "pullRequest": {
                    "number": 5,
                    "body": "Closes #40",
                    "labels": {"totalCount": 0, "nodes": []},
                    "timelineItems": {"nodes": [{"createdAt": "2026-10-12T10:00:00Z"}]},
                }
                | pr
            }
        }
        for kind in (
            "issues/5/comments",
            "pulls/5/reviews",
            "pulls/5/comments",
            "issues/5/timeline",
        ):
            gh.rest[f"repos/{REPO}/{kind}?per_page=100"] = []
        return gh

    def hold(self) -> str | None:
        return policy.entry_hold(REPO, 5, IDENTITY)

    def test_no_hold(self) -> None:
        self.fake()
        self.assertIsNone(self.hold())

    def test_the_do_not_merge_label(self) -> None:
        self.fake(labels={"totalCount": 1, "nodes": [{"name": "Do-Not-Merge"}]})
        self.assertEqual(self.hold(), "do-not-merge")

    def test_the_pr_verify_failed_label(self) -> None:
        self.fake(labels={"totalCount": 1, "nodes": [{"name": "PR-Verify-Failed"}]})
        self.assertEqual(self.hold(), "pr-verify-failed")

    def test_the_needs_human_label(self) -> None:
        self.fake(labels={"totalCount": 1, "nodes": [{"name": "Needs-Human"}]})
        self.assertEqual(self.hold(), "needs-human")

    def test_a_tracker_binding_hold_label(self) -> None:
        self.fake(labels={"totalCount": 1, "nodes": [{"name": "On Hold"}]})
        self.assertIsNone(self.hold())
        holds = policy.merge_hold_labels(["on hold"])
        with mock.patch.object(
            babysit_postmerge, "_merge_hold_labels", return_value=holds
        ):
            self.assertEqual(self.hold(), "on hold")

    def test_an_unreadable_tracker_binding_is_a_hold(self) -> None:
        self.fake()
        failed = babysit_postmerge.PostMergeReadError("tracker binding: 502")
        with mock.patch.object(
            babysit_postmerge, "_merge_hold_labels", side_effect=failed
        ):
            self.assertEqual(self.hold(), "unreadable: tracker binding: 502")

    def test_a_remapped_human_gated_label(self) -> None:
        self.fake(labels={"totalCount": 1, "nodes": [{"name": "Human-Review"}]})
        with mock.patch.object(
            babysit_postmerge, "_role_label", return_value="human-review"
        ):
            self.assertEqual(self.hold(), "human-review")

    def test_an_unreadable_human_gated_label_is_a_hold(self) -> None:
        self.fake()
        failed = babysit_postmerge.PostMergeReadError("tracker: HTTP 502")
        with mock.patch.object(babysit_postmerge, "_role_label", side_effect=failed):
            self.assertEqual(self.hold(), "unreadable: tracker: HTTP 502")

    def test_body_hold_text_is_no_hold_but_the_label_is(self) -> None:
        for body in (
            "Please do not merge until the release",
            "Refs: #1\r\n\r\nHold: a human merges this",
        ):
            with self.subTest(body=body):
                self.fake(body=body)
                self.assertIsNone(self.hold())
                self.fake(
                    body=body,
                    labels={"totalCount": 1, "nodes": [{"name": "do-not-merge"}]},
                )
                self.assertEqual(self.hold(), "do-not-merge")

    def member_comments(self, body: str) -> GhFake:
        gh = self.fake()
        gh.rest[f"repos/{REPO}/issues/5/comments?per_page=100"] = [
            {
                "user": {"login": OPERATOR, "type": "User"},
                "author_association": "MEMBER",
                "body": body,
            }
        ]
        return gh

    def test_a_human_blocking_comment(self) -> None:
        self.member_comments("This is a blocking regression.")
        self.assertEqual(self.hold(), f"human-blocking-comment:{OPERATOR}")

    def test_a_members_do_not_merge_comment_is_no_hold_but_the_label_is(self) -> None:
        gh = self.member_comments("don't merge this")
        self.assertIsNone(self.hold())
        gh.graphql["PolicyEntryHold"]["repository"]["pullRequest"]["labels"] = {
            "totalCount": 1,
            "nodes": [{"name": "do-not-merge"}],
        }
        self.assertEqual(self.hold(), "do-not-merge")

    def member_says(self, *bodies: str) -> None:
        gh = self.fake()
        gh.rest[f"repos/{REPO}/pulls/5/comments?per_page=100"] = [
            {
                "user": {"login": OPERATOR, "type": "User"},
                "author_association": "MEMBER",
                "created_at": f"2026-10-12T10:0{minute}:00Z",
                "body": body,
            }
            for minute, body in enumerate(bodies)
        ]

    def lane_hold(self) -> str | None:
        return policy.entry_hold(REPO, 5, IDENTITY, authority=policy.PR_MERGE)

    def test_the_lane_keeps_an_entry_a_member_only_mentions_blocking_in(self) -> None:
        self.member_says("A team that wants blocking sets `enforce`.")
        self.assertIsNone(self.lane_hold())
        self.assertEqual(self.hold(), f"human-blocking-comment:{OPERATOR}")

    def test_the_lane_reads_no_member_comment_but_holds_the_label(self) -> None:
        self.member_says("looks fine", "don't merge this", "a blocking regression")
        self.assertIsNone(self.lane_hold())
        self.assertEqual(self.hold(), f"human-blocking-comment:{OPERATOR}")
        gh = self.fake(labels={"totalCount": 1, "nodes": [{"name": "do-not-merge"}]})
        gh.rest[f"repos/{REPO}/pulls/5/comments?per_page=100"] = [
            {
                "user": {"login": OPERATOR, "type": "User"},
                "author_association": "MEMBER",
                "body": "don't merge this",
            }
        ]
        self.assertEqual(self.lane_hold(), "do-not-merge")

    def test_a_strangers_blocking_text_is_no_hold(self) -> None:
        gh = self.fake()
        for kind, association in (
            ("issues/5/comments", "NONE"),
            ("pulls/5/reviews", "CONTRIBUTOR"),
            ("pulls/5/comments", "FIRST_TIME_CONTRIBUTOR"),
        ):
            gh.rest[f"repos/{REPO}/{kind}?per_page=100"] = [
                {
                    "user": {"login": "passer-by", "type": "User"},
                    "author_association": association,
                    "body": "do not merge, this is blocking",
                }
            ]
        self.assertIsNone(self.hold())

    def test_the_opt_in_label_removed_since_the_enqueue(self) -> None:
        gh = self.fake()
        gh.rest[f"repos/{REPO}/issues/5/timeline?per_page=100"] = [
            {
                "event": "labeled",
                "label": {"name": policy.OPT_IN_LABEL},
                "created_at": "2026-10-12T09:00:00Z",
            },
            {
                "event": "unlabeled",
                "label": {"name": policy.OPT_IN_LABEL},
                "created_at": "2026-10-12T10:30:00Z",
            },
        ]
        self.assertEqual(self.hold(), "opt-in-label-removed")

    def relabeled(self, actor: dict[str, Any], via_app: Any = None) -> str | None:
        gh = self.fake(
            labels={"totalCount": 1, "nodes": [{"name": policy.OPT_IN_LABEL}]}
        )
        label = {"name": policy.OPT_IN_LABEL}
        human = {"login": OPERATOR, "type": "User"}
        gh.rest[f"repos/{REPO}/issues/5/timeline?per_page=100"] = [
            {
                "event": "labeled",
                "label": label,
                "actor": human,
                "created_at": "2026-10-12T09:00:00Z",
            },
            {
                "event": "unlabeled",
                "label": label,
                "actor": human,
                "created_at": "2026-10-12T10:30:00Z",
            },
            {
                "event": "labeled",
                "label": label,
                "actor": actor,
                "performed_via_github_app": via_app,
                "created_at": "2026-10-12T10:45:00Z",
            },
        ]
        return policy.entry_hold(REPO, 5, IDENTITY, permission=HUMANS)

    def test_a_revoked_opt_in_restored_by_a_non_human_is_a_hold(self) -> None:
        for name, actor, via_app, hold in (
            (
                "a bot",
                {"login": "some-app[bot]", "type": "Bot"},
                None,
                "opt-in-label:labeler-not-human",
            ),
            (
                "the identity",
                {"login": IDENTITY, "type": "Bot"},
                None,
                "opt-in-label:labeler-not-human",
            ),
            (
                "a human's token through an App",
                {"login": OPERATOR, "type": "User"},
                {"slug": "some-app"},
                "opt-in-label:labeler-via-app",
            ),
        ):
            with self.subTest(name):
                self.assertEqual(self.relabeled(actor, via_app), hold)
            with self.subTest(f"{name}, switch off"), self.switched_off() as err:
                self.assertIsNone(self.relabeled(actor, via_app))
                self.assertIn("merge.vouch-provenance-hold is off", err.getvalue())
            self.vouch_holds.return_value = True

    def test_a_removal_the_timeline_shows_beats_the_label_snapshot(self) -> None:
        gh = self.fake(
            labels={"totalCount": 1, "nodes": [{"name": policy.OPT_IN_LABEL}]}
        )
        label = {"name": policy.OPT_IN_LABEL}
        human = {"login": OPERATOR, "type": "User"}
        gh.rest[f"repos/{REPO}/issues/5/timeline?per_page=100"] = [
            {
                "event": "labeled",
                "label": label,
                "actor": human,
                "created_at": "2026-10-12T09:00:00Z",
            },
            {
                "event": "unlabeled",
                "label": label,
                "actor": human,
                "created_at": "2026-10-12T10:30:00Z",
            },
        ]
        self.assertEqual(
            policy.entry_hold(REPO, 5, IDENTITY, permission=HUMANS),
            "opt-in-label-removed",
        )

    def test_a_revoked_opt_in_restored_by_a_human_is_no_hold(self) -> None:
        self.assertIsNone(self.relabeled({"login": "maintainer", "type": "User"}))

    def test_an_unreadable_entry_is_a_hold(self) -> None:
        self.fake(timelineItems={"nodes": []})
        self.assertEqual(self.hold(), "unreadable")

    def test_a_pull_request_never_queued_is_judged_without_queue_events(self) -> None:
        self.fake(timelineItems={"nodes": []})
        self.assertIsNone(policy.entry_hold(REPO, 5, IDENTITY, queued=False))
        self.fake(
            timelineItems={"nodes": []},
            labels={"totalCount": 1, "nodes": [{"name": "do-not-merge"}]},
        )
        self.assertEqual(
            policy.entry_hold(REPO, 5, IDENTITY, queued=False), "do-not-merge"
        )
        self.fake(timelineItems={"nodes": []}, body="Hold: waiting on a decision")
        self.assertIsNone(policy.entry_hold(REPO, 5, IDENTITY, queued=False))
        self.fake(timelineItems={"nodes": []}, labels={"totalCount": 2, "nodes": []})
        self.assertEqual(
            policy.entry_hold(REPO, 5, IDENTITY, queued=False), "unreadable"
        )


def queue_fake(
    case: unittest.TestCase, entries: list[dict[str, Any]], merges: list[dict[str, Any]]
) -> GhFake:
    gh = GhFake().install(case)
    gh.graphql["PolicyMergeQueue"] = {
        "repository": {
            "mergeQueue": {"entries": {"totalCount": len(entries), "nodes": entries}}
        }
    }
    gh.graphql["PolicyRecentMerges"] = merge_pages([merges])
    return gh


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


FLOOR = policy.datetime.fromisoformat("2026-01-01T00:00:00Z")


class InFlight(unittest.TestCase):
    def flight(self, verified: Any = None) -> Any:
        return policy.in_flight(
            REPO,
            agent_identity=IDENTITY,
            permission=HUMANS,
            verified=verified,
            merged_since=FLOOR,
        )

    def test_an_unset_floor_is_not_clear_and_reads_nothing(self) -> None:
        gh = queue_fake(self, [], [])
        result = policy.in_flight(REPO, agent_identity=IDENTITY, permission=HUMANS)
        self.assertEqual((result.clear, result.reason), (False, "merged-since-unset"))
        self.assertEqual(gh.calls, [])

    def test_a_page_without_a_boolean_has_next_page_is_not_clear(self) -> None:
        for info in ({"endCursor": "p0"}, {"hasNextPage": "false", "endCursor": "p0"}):
            with self.subTest(info):
                gh = queue_fake(self, [], [])
                page = {"pageInfo": info, "nodes": []}
                gh.graphql["PolicyRecentMerges"] = {
                    "repository": {"pullRequests": page}
                }
                result = self.flight()
                self.assertFalse(result.clear)
                self.assertTrue(result.reason.startswith("unreadable"), result.reason)

    def test_a_timestamp_without_an_offset_is_not_clear(self) -> None:
        gh = queue_fake(self, [], [])
        naive = merged(2, user(OPERATOR), user(OPERATOR), "2026-10-12T09:00:00")
        gh.graphql["PolicyRecentMerges"] = merge_pages([[naive]])
        result = self.flight()
        self.assertFalse(result.clear)
        self.assertTrue(result.reason.startswith("unreadable"), result.reason)

    def test_clear_with_no_identity_entry_and_only_human_merges(self) -> None:
        queue_fake(
            self,
            [{"enqueuer": user(OPERATOR), "pullRequest": {"number": 3}}],
            [merged(2, user(OPERATOR), user(OPERATOR))],
        )
        result = self.flight()
        self.assertTrue(result.clear, result.reason)

    def test_an_identity_entry_in_the_queue_is_in_flight(self) -> None:
        queue_fake(
            self, [{"enqueuer": bot("agent-lanes"), "pullRequest": {"number": 3}}], []
        )
        self.assertEqual(self.flight().reason, "identity-entry-queued:#3")

    def capped(self, cap: int | None, queued: int, unverified: int) -> Any:
        """In flight: `queued` identity entries and `unverified` lane merges,
        under `max_in_flight=cap` (None: the default)."""
        queue_fake(
            self,
            [
                {"enqueuer": bot("agent-lanes"), "pullRequest": {"number": 10 + i}}
                for i in range(queued)
            ],
            [merged(20 + i, bot("agent-lanes"), None) for i in range(unverified)],
        )
        cap_kwargs = {} if cap is None else {"max_in_flight": cap}
        return policy.in_flight(
            REPO,
            agent_identity=IDENTITY,
            permission=HUMANS,
            merged_since=FLOOR,
            lane_merges_only=True,
            **cap_kwargs,
        )

    def test_a_cap_of_five_admits_four_in_flight_and_refuses_five(self) -> None:
        admitted = self.capped(5, 2, 2)
        self.assertEqual((admitted.clear, admitted.reason), (True, None))
        self.assertEqual(admitted.unverified, 2)
        self.assertEqual(admitted.count, 4)
        self.assertEqual(self.capped(5, 3, 2).reason, "unverified-auto-merge:#21")
        self.assertEqual(self.capped(5, 5, 0).reason, "identity-entry-queued:#14")

    def test_the_default_cap_refuses_one_in_flight_as_before(self) -> None:
        for cap in (None, 1):
            with self.subTest(cap=cap):
                self.assertEqual(
                    self.capped(cap, 1, 1).reason, "identity-entry-queued:#10"
                )
                self.assertEqual(
                    self.capped(cap, 0, 1).reason, "unverified-auto-merge:#20"
                )
                self.assertTrue(self.capped(cap, 0, 0).clear)

    def test_an_unknown_enqueuer_refuses_under_any_cap(self) -> None:
        queue_fake(
            self,
            [
                {"enqueuer": bot("agent-lanes"), "pullRequest": {"number": 3}},
                {"enqueuer": None, "pullRequest": {"number": 4}},
            ],
            [],
        )
        result = policy.in_flight(
            REPO,
            agent_identity=IDENTITY,
            permission=HUMANS,
            merged_since=FLOOR,
            max_in_flight=5,
        )
        self.assertEqual(result.reason, "entry-enqueuer-unknown:#4")

    def test_the_queue_read_names_every_entry_or_none(self) -> None:
        queue_fake(
            self,
            [
                {"enqueuer": user(OPERATOR), "pullRequest": {"number": 3}},
                {"enqueuer": bot("agent-lanes"), "pullRequest": {"number": 4}},
            ],
            [],
        )
        result = self.flight()
        self.assertEqual(result.reason, "identity-entry-queued:#4")
        self.assertEqual(result.queued, frozenset({3, 4}))
        queue_fake(self, [{"enqueuer": user(OPERATOR), "pullRequest": {}}], [])
        self.assertIsNone(self.flight().queued)

    def test_a_non_human_enqueue_is_an_auto_merge_that_must_be_verified(self) -> None:
        for name, actor, enqueuer in (
            ("app actor, null enqueuer", bot("agent-lanes"), None),
            ("human actor, null enqueuer", user(OPERATOR), None),
            ("other bot", bot("github-actions"), None),
        ):
            with self.subTest(name):
                queue_fake(self, [], [merged(2, actor, enqueuer)])
                self.assertEqual(self.flight().reason, "unverified-auto-merge:#2")
                self.assertTrue(self.flight(verified=lambda m: m.number == 2).clear)

    def test_a_queue_bypassing_merge_counts_by_merged_by(self) -> None:
        bypass = merged(2, None, None)
        bypass["timelineItems"] = {"nodes": []}
        for merged_by, reason in (
            (user(OPERATOR), None),
            (None, "unverified-auto-merge:#2"),
            (bot("agent-lanes"), "unverified-auto-merge:#2"),
        ):
            with self.subTest(merged_by=merged_by):
                queue_fake(self, [], [{**bypass, "mergedBy": merged_by}])
                self.assertEqual(self.flight().reason, reason)

    def test_an_auto_merge_past_the_first_page_is_found(self) -> None:
        gh = queue_fake(self, [], [])
        human = merged(2, user(OPERATOR), user(OPERATOR))
        gh.graphql["PolicyRecentMerges"] = merge_pages(
            [[human], [merged(1, bot("agent-lanes"), None, "2026-10-01T09:00:00Z")]]
        )
        self.assertEqual(self.flight().reason, "unverified-auto-merge:#1")

    def test_a_history_longer_than_the_read_bound_is_not_clear(self) -> None:
        gh = queue_fake(self, [], [])
        human = merged(2, user(OPERATOR), user(OPERATOR))
        gh.graphql["PolicyRecentMerges"] = merge_pages([[human]], endless=True)
        self.assertEqual(self.flight().reason, "merged-history-truncated")

    def test_an_unreadable_queue_or_truncated_history_refuses_under_a_cap_of_five(
        self,
    ) -> None:
        def capped_flight() -> Any:
            return policy.in_flight(
                REPO,
                agent_identity=IDENTITY,
                permission=HUMANS,
                merged_since=FLOOR,
                max_in_flight=5,
            )

        gh = queue_fake(self, [], [])
        gh.graphql["PolicyMergeQueue"] = {
            "repository": {"mergeQueue": {"entries": {"totalCount": 2, "nodes": []}}}
        }
        self.assertEqual(capped_flight().reason, "merge-queue-unreadable")
        gh = queue_fake(self, [], [])
        human = merged(2, user(OPERATOR), user(OPERATOR))
        gh.graphql["PolicyRecentMerges"] = merge_pages([[human]], endless=True)
        self.assertEqual(capped_flight().reason, "merged-history-truncated")

    def test_the_read_stops_at_the_merged_since_floor(self) -> None:
        gh = queue_fake(self, [], [])
        human = merged(2, user(OPERATOR), user(OPERATOR))
        older = merged(1, bot("agent-lanes"), None, "2026-09-01T09:00:00Z")
        gh.graphql["PolicyRecentMerges"] = merge_pages([[human], [older]], endless=True)
        floor = policy.datetime.fromisoformat("2026-10-01T00:00:00Z")
        result = policy.in_flight(
            REPO, agent_identity=IDENTITY, permission=HUMANS, merged_since=floor
        )
        self.assertTrue(result.clear, result.reason)
        reads = [c for c in gh.calls if any("PolicyRecentMerges" in a for a in c)]
        self.assertEqual(len(reads), 3)

    def test_a_gate_floor_past_a_long_verified_history_reads_clear(self) -> None:
        gh = queue_fake(self, [], [])
        human = merged(2, user(OPERATOR), user(OPERATOR))
        older = merged(1, bot("agent-lanes"), None, "2026-09-01T09:00:00Z")
        gh.graphql["PolicyRecentMerges"] = merge_pages([[human], [older]], endless=True)
        policy_floor = policy.datetime.fromisoformat("2026-08-01T00:00:00Z")
        anchor = policy.datetime.fromisoformat("2026-10-01T00:00:00Z")
        gate = policy.PostMergeGate(None, {}, lambda merge: True, anchor)
        for floor, reason in (
            (policy_floor, "merged-history-truncated"),
            (gate.floor_from(policy_floor), None),
        ):
            with self.subTest(floor=floor):
                result = policy.in_flight(
                    REPO,
                    agent_identity=IDENTITY,
                    permission=HUMANS,
                    merged_since=floor,
                    lane_merges_only=True,
                )
                self.assertEqual(result.reason, reason)
        self.assertEqual(gate.floor_from(anchor + policy.timedelta(days=1)).day, 2)

    def test_a_merge_that_jumped_to_page_one_mid_read_is_counted(self) -> None:
        gh = queue_fake(self, [], [])
        human = merged(2, user(OPERATOR), user(OPERATOR))
        jumped = merged(1, bot("agent-lanes"), None, "2026-10-01T09:00:00Z")
        older = merged(0, user(OPERATOR), user(OPERATOR), "2025-12-01T09:00:00Z")
        reads: list[str] = []

        def answer(variables: dict[str, str]) -> dict[str, Any]:
            first = "c" not in variables
            reads.append(variables.get("c", "first"))
            if first and len(reads) > 1:
                nodes, more = [jumped, human], True
            elif first:
                nodes, more = [human], True
            else:
                nodes, more = [older], False
            info = {"hasNextPage": more, "endCursor": "p0"}
            return {"repository": {"pullRequests": {"pageInfo": info, "nodes": nodes}}}

        gh.graphql["PolicyRecentMerges"] = answer
        result = self.flight()
        self.assertFalse(result.clear)
        self.assertEqual(result.reason, "unverified-auto-merge:#1")

    def test_a_merge_before_the_floor_updated_after_it_is_not_judged(self) -> None:
        old = merged(2, bot("agent-lanes"), None, "2025-12-01T09:00:00Z")
        old["updatedAt"] = "2026-10-12T09:00:00Z"
        queue_fake(self, [], [old])
        result = self.flight()
        self.assertTrue(result.clear, result.reason)

    def test_an_unreadable_queue_is_not_clear(self) -> None:
        gh = queue_fake(self, [], [])
        gh.graphql["PolicyMergeQueue"] = 502
        self.assertFalse(self.flight().clear)

    def test_an_unconfigured_identity_is_not_clear(self) -> None:
        queue_fake(self, [], [])
        self.assertFalse(
            policy.in_flight(REPO, agent_identity=None, permission=HUMANS).clear
        )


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


def gate(refusal: str | None = None, verified: Any = None) -> policy.PostMergeGate:
    return policy.PostMergeGate(refusal, {"ok": refusal is None}, verified)


PROMOTED = policy.Promotion(dict.fromkeys(policy.PROMOTABLE_CELLS, "promoted"), None)


class Assess(unittest.TestCase):
    """The readers composed for one pull request, in the wiring order."""

    def fake(self, pipeline: str | None = PIPELINE) -> GhFake:
        gh = config_fake(self, pipeline)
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
        """Identity-only credentials, kill switch on, no cap, no demotion
        record, and the path enabled since ENABLED_AT."""
        gh = self.fake()
        gh.rest["status"] = IDENTITY_ONLY
        variables = f"repos/{REPO}/actions/variables"
        gh.rest[f"{variables}?per_page=1"] = {"variables": []}
        gh.rest[f"repos/{REPO}/actions/organization-variables?per_page=100"] = {
            "variables": [{"name": "FACTORY_LANES_ENABLED", "value": "true"}]
        }
        gh.rest[f"{variables}/FACTORY_LANES_REPO_ENABLED"] = {"value": "true"}
        gh.rest[f"{variables}/FACTORY_LANES_ENABLED"] = 404
        gh.rest[f"{variables}/CLAUDE_LANES_MERGE_RUNG_CAP"] = 404
        empty = {"pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": []}
        gh.graphql["PolicyIssuesByAuthor"] = {"repository": {"issues": empty}}
        history = f"repos/{REPO}/commits?sha={SHA}&path=docs%2Fconventions%2Fpr-pipeline.yaml&per_page=100&page=1"
        gh.rest[history] = [{"sha": SHA, "commit": {"committer": {"date": ENABLED_AT}}}]
        return gh

    def assess(self, **kwargs: Any) -> policy.UnattendedPolicy:
        kwargs.setdefault("acting_login", IDENTITY)
        return policy.assess(REPO, 1, **kwargs)

    def all_clear(self, work_class: str | None = "C2") -> Any:
        """Patch the in-flight and eligibility readers clear."""
        stack = contextlib.ExitStack()
        self.addCleanup(stack.close)
        stack.enter_context(
            mock.patch.object(
                policy, "in_flight", return_value=policy.InFlight(True, None)
            )
        )
        stack.enter_context(
            mock.patch.object(
                policy,
                "eligibility",
                return_value=policy.Eligibility(True, None, work_class, ISSUE),
            )
        )
        return stack

    def test_every_input_good_permits_the_merge(self) -> None:
        self.readable()
        self.all_clear()
        result = self.assess(
            post_merge=lambda floor, who: gate(), promotion=lambda s: PROMOTED
        )
        self.assertIsNone(result.reason)
        self.assertIs(result.enabled, True)
        self.assertIs(result.promoted, True)
        self.assertEqual(result.report()["credentials"], "identity-only")
        self.assertNotIn("configNotes", result.report())

    def test_the_config_notes_reach_the_report(self) -> None:
        self.readable()
        self.all_clear()
        note = "merge.diff-check.c2-contradictions is retired and has no effect"
        tighten = policy.with_default_branch
        with mock.patch.object(
            policy,
            "with_default_branch",
            lambda *a, **k: dataclasses.replace(tighten(*a, **k), notes=(note,)),
        ):
            result = self.assess(post_merge=lambda floor, who: gate())
        self.assertEqual(result.report()["configNotes"], [note])

    def test_a_merged_pull_request_stops_before_the_post_merge_reads(self) -> None:
        gh = self.readable()
        gh.rest[f"repos/{REPO}/pulls/1"].update(state="closed", merged=True)
        later = mock.Mock(side_effect=AssertionError("read after the refusal"))
        with (
            mock.patch.object(policy, "read_demotion", later),
            mock.patch.object(policy, "in_flight", later),
            mock.patch.object(policy, "eligibility", later),
        ):
            result = self.assess(
                post_merge=later, promotion=later, stop_when_closed=True
            )
        later.assert_not_called()
        self.assertEqual(result.reason, "state=MERGED (not OPEN)")
        self.assertIs(result.enabled, False)
        self.assertIs(result.report()["reportOnly"], False)
        for key in ("identity", "branch", "config", "permission", "self_logins"):
            self.assertIn(key, result.inputs)

    def test_a_closed_unmerged_pull_request_is_read_in_full_with_the_stop(
        self,
    ) -> None:
        gh = self.readable()
        gh.rest[f"repos/{REPO}/pulls/1"].update(state="closed", merged=False)
        self.all_clear()
        seen: list[Any] = []
        self.assess(
            post_merge=lambda floor, who: seen.append(who) or gate(),
            promotion=lambda s: PROMOTED,
            stop_when_closed=True,
        )
        self.assertEqual(seen, [IDENTITY])

    def test_a_closed_pull_request_is_read_in_full_without_the_stop(self) -> None:
        gh = self.readable()
        gh.rest[f"repos/{REPO}/pulls/1"].update(state="closed", merged=True)
        self.all_clear()
        seen: list[Any] = []
        self.assess(
            post_merge=lambda floor, who: seen.append(who) or gate(),
            promotion=lambda s: PROMOTED,
        )
        self.assertEqual(seen, [IDENTITY])

    def test_an_open_pull_request_is_read_in_full_with_the_stop(self) -> None:
        gh = self.readable()
        gh.rest[f"repos/{REPO}/pulls/1"].update(state="open", merged=False)
        self.all_clear()
        result = self.assess(
            post_merge=lambda floor, who: gate(),
            promotion=lambda s: PROMOTED,
            stop_when_closed=True,
        )
        self.assertIsNone(result.reason)

    def test_config_is_read_at_the_pull_requests_base_sha(self) -> None:
        gh = self.readable()
        self.all_clear()
        self.assess(post_merge=lambda floor, who: gate(), promotion=lambda s: PROMOTED)
        self.assertIn(
            ["api", f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={SHA}"], gh.calls
        )

    def test_the_floor_and_branch_reach_the_post_merge_check_and_in_flight(
        self,
    ) -> None:
        self.readable()
        seen: list[Any] = []
        verified = lambda merge: True  # noqa: E731
        ineligible = policy.Eligibility(False, "fork")
        with (
            mock.patch.object(
                policy, "in_flight", return_value=policy.InFlight(False, "x")
            ) as flight,
            mock.patch.object(policy, "eligibility", return_value=ineligible),
        ):
            result = self.assess(
                post_merge=lambda floor, who: (
                    seen.append((floor, who)) or gate(verified=verified)
                )
            )
        floor = policy.datetime.fromisoformat(ENABLED_AT)
        self.assertEqual(seen, [(floor, IDENTITY)])
        self.assertEqual(flight.call_args.kwargs["branch"], "trunk")
        self.assertEqual(flight.call_args.kwargs["merged_since"], floor)
        self.assertIs(flight.call_args.kwargs["verified"], verified)
        self.assertEqual(result.reason, "in-flight:x")
        self.assertIs(result.enabled, True)

    def test_an_in_flight_refusal_off_the_queue_reads_nothing_after_it(self) -> None:
        self.readable()
        later = mock.Mock(side_effect=AssertionError("read after the refusal"))
        flight = policy.InFlight(False, "identity-entry-queued:#3", frozenset({3}))
        with (
            mock.patch.object(policy, "in_flight", return_value=flight),
            mock.patch.object(policy, "eligibility", later),
            mock.patch.object(policy, "lane_eligibility", later),
            mock.patch.object(policy, "dependabot_eligibility", later),
        ):
            result = self.assess(post_merge=lambda floor, who: gate(), promotion=later)
        later.assert_not_called()
        self.assertEqual(result.reason, "in-flight:identity-entry-queued:#3")
        self.assertIs(result.enabled, True)
        self.assertNotIn("eligibility", result.inputs)

    def test_a_rung_off_outranks_an_in_flight_refusal_off_the_queue(self) -> None:
        self.readable()
        flight = policy.InFlight(False, "x", frozenset({3}))
        later = mock.Mock(side_effect=AssertionError("read after the rung refusal"))
        with (
            mock.patch.object(policy, "in_flight", return_value=flight) as counted,
            mock.patch.object(
                policy, "rung_cap", return_value=policy.RungCap("off", "cap-set")
            ),
            mock.patch.object(policy, "eligibility", later),
        ):
            result = self.assess(post_merge=lambda floor, who: gate(), promotion=later)
        self.assertEqual(result.reason, "rung-off:rungCap")
        self.assertIs(result.enabled, True)
        counted.assert_not_called()
        later.assert_not_called()
        self.assertNotIn("eligibility", result.inputs)

    def test_the_in_flight_refusal_matches_the_full_judgment(self) -> None:
        self.readable()
        ineligible = policy.Eligibility(False, "fork")
        seen = []
        for queued in (None, frozenset({1, 3}), frozenset({3})):
            flight = policy.InFlight(False, "identity-entry-queued:#3", queued)
            with (
                mock.patch.object(policy, "in_flight", return_value=flight),
                mock.patch.object(
                    policy, "eligibility", return_value=ineligible
                ) as read,
            ):
                result = self.assess(
                    post_merge=lambda floor, who: gate(),
                    promotion=lambda s: PROMOTED,
                )
            seen.append(
                (
                    result.reason,
                    result.enabled,
                    read.called,
                    result.inputs.get("own_refusal"),
                )
            )
        reason = "in-flight:identity-entry-queued:#3"
        self.assertEqual(
            seen,
            [
                (reason, True, True, "ineligible:fork"),
                (reason, True, True, "ineligible:fork"),
                (reason, True, False, None),
            ],
        )

    def test_a_human_clear_of_a_demotion_record_restarts_the_floor(self) -> None:
        self.readable()
        cleared = policy.datetime.fromisoformat("2026-10-11T08:00:00Z")
        seen: list[Any] = []
        with mock.patch.object(
            policy,
            "read_demotion",
            return_value=policy.Demotion(False, None, (9,), cleared, cleared),
        ):
            self.assess(post_merge=lambda floor, who: seen.append(floor) or gate("x"))
        self.assertEqual(seen, [cleared])

    def test_a_post_merge_refusal_stops_before_any_later_read(self) -> None:
        self.readable()
        with mock.patch.object(policy, "in_flight") as flight:
            result = self.assess(post_merge=lambda floor, who: gate("failure:#7"))
        self.assertEqual(result.reason, "post-merge:failure:#7")
        self.assertIs(result.enabled, False)
        flight.assert_not_called()

    def test_a_base_other_than_the_default_branch_refuses_before_any_write(
        self,
    ) -> None:
        for name, answer, reason in (
            ("another branch", {"default_branch": "main"}, "base-not-default:trunk"),
            ("unreadable", 502, "default-branch-unreadable"),
        ):
            with self.subTest(name):
                gh = self.readable()
                gh.rest[f"repos/{REPO}"] = answer
                result = self.assess(post_merge=mock.Mock(side_effect=AssertionError))
                self.assertEqual(result.reason, reason)
                self.assertIs(result.enabled, False)
                self.assertEqual(result.inputs["identity"], IDENTITY)

    def test_the_kill_switch_is_read_before_the_default_branch(self) -> None:
        gh = self.readable()
        gh.rest[f"repos/{REPO}/actions/variables/FACTORY_LANES_REPO_ENABLED"] = {
            "value": "false"
        }
        gh.rest[f"repos/{REPO}"] = 502
        result = self.assess(post_merge=mock.Mock(side_effect=AssertionError))
        self.assertEqual(result.reason, "kill-switch:repo-switch-not-true")

    def test_without_a_post_merge_check_the_path_refuses(self) -> None:
        self.readable()
        self.assertEqual(self.assess().reason, "post-merge:unchecked")

    def test_the_kill_switch_stops_before_the_post_merge_check(self) -> None:
        gh = self.readable()
        gh.rest[f"repos/{REPO}/actions/variables/FACTORY_LANES_REPO_ENABLED"] = {
            "value": "false"
        }
        never = mock.Mock(side_effect=AssertionError("must not run"))
        result = self.assess(post_merge=never)
        self.assertEqual(result.reason, "kill-switch:repo-switch-not-true")
        self.assertIs(result.enabled, False)

    def test_another_listed_account_refuses_before_the_kill_switch(self) -> None:
        gh = self.readable()
        operator = {"login": OPERATOR, "active": False, "host": "github.com"}
        gh.rest["status"] = {
            "hosts": {"github.com": [IDENTITY_ONLY["hosts"]["github.com"][0], operator]}
        }
        result = self.assess(post_merge=mock.Mock(side_effect=AssertionError))
        self.assertEqual(result.reason, "credentials:other-account-listed")
        self.assertFalse(any("variables" in " ".join(c) for c in gh.calls))

    def test_no_work_class_is_a_ceiling_on_the_rung(self) -> None:
        self.readable()
        for work_class in (None, "C3", "C5"):
            with self.subTest(work_class=work_class), self.all_clear(work_class):
                result = self.assess(
                    post_merge=lambda floor, who: gate(), promotion=lambda s: PROMOTED
                )
                self.assertIsNone(result.reason)
                self.assertIs(result.promoted, True)

    def at_rung(self, rung: str) -> Any:
        at = policy.EffectiveRung(rung, {"merge.rung": rung}, None)
        return mock.patch.object(policy, "effective_rung", return_value=at)

    def test_the_rung_names_the_promotion_cells_it_needs(self) -> None:
        only_c2 = policy.Promotion(
            {
                "C2-auto-merge": "promoted",
                "C3-auto-merge": "unpromoted",
                "C3-ai-review-blocking": "unpromoted",
            },
            None,
        )
        none = policy.Promotion(
            dict.fromkeys(policy.PROMOTABLE_CELLS, "unpromoted"), None
        )
        self.readable()
        for rung, promo, reason in (
            ("C2", PROMOTED, None),
            ("C2", only_c2, None),
            ("C2", none, "promotion-unqualified:C2"),
            ("C3", PROMOTED, None),
            ("C3", only_c2, "promotion-unqualified:C3"),
        ):
            for work_class in (None, "C2", "C5"):
                with (
                    self.subTest(rung=rung, work_class=work_class, reason=reason),
                    self.all_clear(work_class),
                    self.at_rung(rung),
                ):
                    result = self.assess(
                        post_merge=lambda floor, who: gate(),
                        promotion=lambda s, p=promo: p,
                    )
                    self.assertEqual(result.reason, reason)
                    self.assertIs(result.promoted, reason is None)
                    self.assertEqual(result.inputs["own_refusal"], reason)

    def test_an_unreadable_resolver_refuses(self) -> None:
        self.readable()
        self.all_clear(None)
        failed = policy.Promotion(None, "resolver-failed")
        result = self.assess(
            post_merge=lambda floor, who: gate(), promotion=lambda s: failed
        )
        self.assertEqual(result.reason, "promotion-unqualified:resolver-failed")
        self.assertIs(result.enabled, True)

    def linked_issue(self, gh: Any, labels: list[str]) -> None:
        issue = {
            "number": ISSUE,
            "lastEditedAt": None,
            "author": user(OPERATOR),
            "repository": {"nameWithOwner": REPO},
            "labels": {
                "totalCount": len(labels),
                "nodes": [{"name": name} for name in labels],
            },
        }
        gh.rest[f"repos/{REPO}/issues/{ISSUE}/timeline?per_page=100"] = [
            {
                "event": "labeled",
                "label": {"name": name},
                "actor": {"login": OPERATOR, "type": "User"},
                "created_at": "2026-10-11T09:00:00Z",
            }
            for name in labels
        ]
        gh.rest[f"repos/{REPO}/collaborators/{OPERATOR}/permission"] = {
            "permission": "admin"
        }
        gh.rest[f"repos/{REPO}/issues/{ISSUE}/comments?per_page=100"] = [
            lease_comment(IDENTITY, "2026-10-12T11:00:00Z")
        ]
        gh.graphql["PolicyEligibility"] = {
            "repository": {
                "pullRequest": {
                    "number": 1,
                    "createdAt": PR_CREATED,
                    "lastEditedAt": None,
                    "isCrossRepository": False,
                    "baseRefName": "trunk",
                    "author": bot("agent-lanes"),
                    "headRepositoryOwner": {"login": "owner"},
                    "labels": {"totalCount": 0, "nodes": []},
                    "closingIssuesReferences": {"totalCount": 1, "nodes": [issue]},
                }
            }
        }

    def test_each_rung_admits_a_class_less_or_structural_item_and_holds_untrusted(
        self,
    ) -> None:
        for rung in ("C2", "C3"):
            for labels, reason in (
                ([], None),
                (["work-class: structural"], None),
                (["provenance: untrusted"], "ineligible:untrusted-provenance"),
            ):
                with self.subTest(rung=rung, labels=labels):
                    gh = self.readable()
                    self.linked_issue(gh, labels)
                    with (
                        self.at_rung(rung),
                        mock.patch.object(
                            policy,
                            "in_flight",
                            return_value=policy.InFlight(True, None),
                        ),
                    ):
                        result = self.assess(
                            post_merge=lambda floor, who: gate(),
                            promotion=lambda s: PROMOTED,
                        )
                    self.assertEqual(result.reason, reason)
                    self.assertIs(result.promoted, True)

    def test_the_real_eligibility_holds_an_untrusted_provenance_issue(self) -> None:
        gh = self.readable()
        issue = {
            "number": ISSUE,
            "lastEditedAt": None,
            "author": user(OPERATOR),
            "repository": {"nameWithOwner": REPO},
            "labels": {
                "totalCount": 1,
                "nodes": [{"name": "provenance: untrusted"}],
            },
        }
        gh.graphql["PolicyEligibility"] = {
            "repository": {
                "pullRequest": {
                    "number": 1,
                    "createdAt": PR_CREATED,
                    "lastEditedAt": None,
                    "isCrossRepository": False,
                    "baseRefName": "trunk",
                    "author": bot("agent-lanes"),
                    "headRepositoryOwner": {"login": "owner"},
                    "labels": {"totalCount": 0, "nodes": []},
                    "closingIssuesReferences": {"totalCount": 1, "nodes": [issue]},
                }
            }
        }
        with mock.patch.object(
            policy, "in_flight", return_value=policy.InFlight(True, None)
        ):
            result = self.assess(
                post_merge=lambda floor, who: gate(), promotion=lambda s: PROMOTED
            )
        self.assertEqual(result.reason, "ineligible:untrusted-provenance")
        self.assertIs(result.enabled, True)

    def test_unread_promotion_refuses_but_the_path_stays_enabled(self) -> None:
        self.readable()
        self.all_clear()
        result = self.assess(post_merge=lambda floor, who: gate())
        self.assertEqual(result.reason, "promotion-unqualified:promotion-unread")
        self.assertIs(result.enabled, True)
        self.assertIs(result.promoted, False)

    def test_the_demotion_window_start_reaches_the_promotion_read(self) -> None:
        self.readable()
        self.all_clear()
        created = policy.datetime.fromisoformat("2026-10-11T07:00:00Z")
        seen: list[Any] = []
        with mock.patch.object(
            policy,
            "read_demotion",
            return_value=policy.Demotion(False, None, (9,), created, created),
        ):
            self.assess(
                post_merge=lambda floor, who: gate(),
                promotion=lambda start: seen.append(start) or PROMOTED,
            )
            restarted = policy.Promotion(
                dict.fromkeys(policy.PROMOTABLE_CELLS, "unpromoted"), None
            )
            held = self.assess(
                post_merge=lambda floor, who: gate(),
                promotion=lambda start: restarted if start == created else PROMOTED,
            )
        self.assertEqual(seen, [created])
        self.assertEqual(held.reason, "promotion-unqualified:C2")

    def test_after_a_demotion_the_rung_waits_for_re_ratified_evidence(self) -> None:
        self.readable()
        self.all_clear()
        created = policy.datetime.fromisoformat("2026-10-11T07:00:00Z")
        options = {
            o: {"value": f"/opt/p/{o}", "scope": "managed", "file": "/etc/m.json"}
            for o in policy.PROMOTION_OPTIONS
        }
        argvs: list[list[str]] = []
        real = policy.run_command

        def resolver(effective: str) -> Any:
            answer = {
                "failClosedReason": None,
                "options": options,
                "cells": {c: {"effective": effective} for c in policy.PROMOTABLE_CELLS},
            }

            def run(argv: list[str], **kwargs: Any) -> Any:
                if str(policy.PROMOTION_RESOLVER) not in argv:
                    return real(argv, **kwargs)
                argvs.append(argv)
                return subprocess.CompletedProcess(argv, 0, json.dumps(answer), "")

            return run

        def promotion(start: Any) -> policy.Promotion:
            return policy.read_promotion(
                checkout=pathlib.Path("/w/main"),
                window_start=start,
                worktrees=lambda c: [],
                writable=lambda p: False,
            )

        demotion = policy.Demotion(False, None, (9,), created, created)
        with mock.patch.object(policy, "read_demotion", return_value=demotion):
            for effective, reason in (
                ("unpromoted", "promotion-unqualified:C2"),
                ("promoted", None),
            ):
                with (
                    self.subTest(effective=effective),
                    mock.patch.object(policy, "run_command", resolver(effective)),
                ):
                    result = self.assess(
                        post_merge=lambda floor, who: gate(), promotion=promotion
                    )
                    self.assertEqual(result.reason, reason)
        for argv in argvs:
            self.assertEqual(
                argv[argv.index("--window-start") + 1], "2026-10-11T07:00:00Z"
            )
        self.assertEqual(len(argvs), 2)

    def test_no_merge_block_is_authority_unconfigured_with_no_identity(self) -> None:
        self.fake(None)
        result = self.assess()
        self.assertFalse(result.enabled)
        self.assertEqual(
            (result.reason, result.agent_identity), ("authority-unconfigured", None)
        )

    def test_a_configured_identity_is_reported_even_while_inert(self) -> None:
        self.fake(PIPELINE.replace("local-babysit", "pr-merge"))
        result = self.assess()
        self.assertEqual(
            (result.reason, result.agent_identity), ("authority-unconfigured", IDENTITY)
        )

    def test_a_parse_error_refuses_rather_than_hiding_the_identity(self) -> None:
        self.fake("merge:\n  rung: [C2\n")
        with self.assertRaises(policy.PolicyReadError):
            self.assess()

    def test_the_first_failing_reader_is_the_reason(self) -> None:
        gh = self.fake()
        result = self.assess(acting_login=OPERATOR)
        self.assertEqual(result.reason, "acting-login-mismatch")
        self.assertNotIn(["auth", "status", "--json", "hosts"], gh.calls)


class CredentialRefusal(unittest.TestCase):
    """The `gh auth status` chokepoint (plan Phase 13): any account other than
    the identity refuses, every run."""

    def refusal(self, hosts: Any) -> str | None:
        gh = GhFake().install(self)
        gh.rest["status"] = hosts
        return policy.credential_refusal(IDENTITY)

    def test_the_identity_alone_passes(self) -> None:
        self.assertIsNone(self.refusal(IDENTITY_ONLY))

    def test_an_app_token_with_no_login_passes_as_the_active_entry(self) -> None:
        entry = {"login": "", "active": True, "host": "github.com"}
        self.assertIsNone(self.refusal({"hosts": {"github.com": [entry]}}))

    def test_a_second_account_on_any_host_refuses(self) -> None:
        second = {"login": OPERATOR, "active": True, "host": "ghe.example.com"}
        hosts = {**IDENTITY_ONLY["hosts"], "ghe.example.com": [second]}
        self.assertEqual(self.refusal({"hosts": hosts}), "other-account-listed")

    def test_the_operator_active_refuses(self) -> None:
        entry = {"login": OPERATOR, "active": True, "host": "github.com"}
        self.assertEqual(
            self.refusal({"hosts": {"github.com": [entry]}}), "other-account-listed"
        )

    def test_an_inactive_entry_with_no_login_refuses(self) -> None:
        unknown = {"login": "", "active": False, "host": "github.com"}
        hosts = {"github.com": [IDENTITY_ONLY["hosts"]["github.com"][0], unknown]}
        self.assertEqual(self.refusal({"hosts": hosts}), "unknown-account-listed")

    def test_no_entry_or_an_unreadable_status_refuses(self) -> None:
        self.assertEqual(self.refusal({"hosts": {}}), "credentials-unreadable")
        self.assertEqual(self.refusal(1), "credentials-unreadable")


class EnabledSince(unittest.TestCase):
    """The post-merge floor's enabling commit: the oldest commit in the run of
    pipeline-file commits that enable the path."""

    HISTORY = (
        f"repos/{REPO}/commits?sha={SHA}"
        "&path=docs%2Fconventions%2Fpr-pipeline.yaml&per_page=100&page=1"
    )

    def commit(self, sha: str, date: str) -> dict[str, Any]:
        return {"sha": sha, "commit": {"committer": {"date": date}}}

    def fake(
        self,
        history: list[dict[str, Any]],
        configs: dict[str, str],
        base: str = SHA,
        clones: tuple[pathlib.Path, ...] = (),
    ) -> GhFake:
        """The commits and contents APIs answering for `base`; `clones` are
        the local clones `enabled_since` may read instead (none by default)."""
        checkouts = mock.patch.object(
            policy, "_history_checkouts", return_value=list(clones)
        )
        checkouts.start()
        self.addCleanup(checkouts.stop)
        gh = GhFake().install(self)
        gh.rest[self.HISTORY.replace(SHA, base)] = history
        for sha, text in configs.items():
            gh.rest[f"repos/{REPO}/contents?ref={sha}"] = []
            gh.rest[f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={sha}"] = (
                file_payload(text)
            )
            gh.rest[f"repos/{REPO}/contents/{TEAM_YAML}?ref={sha}"] = file_payload(
                SOURCE_CONTROL
            )
        return gh

    def test_a_later_edit_that_keeps_it_enabled_does_not_move_the_floor(self) -> None:
        older, oldest = "b" * 40, "c" * 40
        self.fake(
            [
                self.commit(SHA, "2026-10-12T00:00:00Z"),
                self.commit(older, "2026-10-11T00:00:00Z"),
                self.commit(oldest, "2026-10-01T00:00:00Z"),
            ],
            {SHA: PIPELINE, older: PIPELINE, oldest: "merge:\n  rung: C2\n"},
        )
        self.assertEqual(
            policy.enabled_since(REPO, SHA),
            policy.datetime.fromisoformat("2026-10-11T00:00:00Z"),
        )

    def test_a_base_that_does_not_enable_the_path_has_no_floor(self) -> None:
        self.fake(
            [self.commit(SHA, "2026-10-12T00:00:00Z")], {SHA: "merge:\n  rung: C2\n"}
        )
        with self.assertRaises(policy.PolicyReadError):
            policy.enabled_since(REPO, SHA)

    def page(self, n: int) -> str:
        return self.HISTORY.replace("&page=1", f"&page={n}")

    def test_an_enabled_run_longer_than_a_page_reads_the_next_page(self) -> None:
        gh = self.fake([self.commit(SHA, "2026-10-12T00:00:00Z")] * 100, {})
        oldest, disabled = "b" * 40, "c" * 40
        gh.rest[self.page(2)] = [
            self.commit(SHA, "2026-10-11T00:00:00Z"),
            self.commit(oldest, "2026-10-02T00:00:00Z"),
            self.commit(disabled, "2026-10-01T00:00:00Z"),
        ]
        enabled = policy.PipelineConfig(
            SHA, "C2", "local-babysit", IDENTITY, 200, (), None
        )
        off = dataclasses.replace(enabled, authority=None, agent_identity=None)
        configs = {SHA: enabled, oldest: enabled, disabled: off}
        with mock.patch.object(
            policy, "read_config_at", side_effect=lambda _, sha: configs[sha]
        ):
            self.assertEqual(
                policy.enabled_since(REPO, SHA),
                policy.datetime.fromisoformat("2026-10-02T00:00:00Z"),
            )

    def test_a_run_ending_on_the_first_page_reads_no_second(self) -> None:
        older, oldest = "b" * 40, "c" * 40
        history = [self.commit(SHA, "2026-10-12T00:00:00Z")] * 98 + [
            self.commit(older, "2026-10-11T00:00:00Z"),
            self.commit(oldest, "2026-10-01T00:00:00Z"),
        ]
        gh = self.fake(history, {SHA: PIPELINE, older: PIPELINE, oldest: DISABLED})
        self.assertEqual(
            policy.enabled_since(REPO, SHA),
            policy.datetime.fromisoformat("2026-10-11T00:00:00Z"),
        )
        self.assertNotIn(self.page(2), [call[1] for call in gh.calls])

    def test_an_enabled_run_longer_than_every_page_has_no_floor(self) -> None:
        gh = self.fake([self.commit(SHA, "2026-10-12T00:00:00Z")] * 100, {})
        for n in range(2, policy.CONFIG_HISTORY_PAGES + 1):
            gh.rest[self.page(n)] = gh.rest[self.HISTORY]
        enabled = policy.PipelineConfig(
            SHA, "C2", "local-babysit", IDENTITY, 200, (), None
        )
        with (
            mock.patch.object(policy, "read_config_at", return_value=enabled),
            self.assertRaisesRegex(policy.PolicyReadError, "more than 5000"),
        ):
            policy.enabled_since(REPO, SHA)
        last = self.page(policy.CONFIG_HISTORY_PAGES)
        self.assertIn(last, [call[1] for call in gh.calls])

    def test_an_unreadable_later_page_has_no_floor(self) -> None:
        gh = self.fake([self.commit(SHA, "2026-10-12T00:00:00Z")] * 100, {})
        gh.rest[self.page(2)] = 502
        enabled = policy.PipelineConfig(
            SHA, "C2", "local-babysit", IDENTITY, 200, (), None
        )
        with (
            mock.patch.object(policy, "read_config_at", return_value=enabled),
            self.assertRaisesRegex(policy.PolicyReadError, "could not be read"),
        ):
            policy.enabled_since(REPO, SHA)

    def test_an_unreadable_history_has_no_floor(self) -> None:
        self.fake(502, {})  # type: ignore[arg-type]
        with self.assertRaises(policy.PolicyReadError):
            policy.enabled_since(REPO, SHA)


DISABLED = "merge:\n  rung: C2\n"


class LocalEnabledSince(unittest.TestCase):
    """`enabled_since` read from a real local clone holding the base SHA:
    the floor the contents API gives for the same history, with no gh call
    and no 100-commit limit. A clone that is shallow or lacks the base SHA
    leaves the read to the API."""

    commit_record = EnabledSince.commit
    HISTORY = EnabledSince.HISTORY
    fake = EnabledSince.fake

    def setUp(self) -> None:
        self.tmp = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.clone = self.tmp / "clone"
        self.git(self.tmp, "init", "-q", str(self.clone))
        self.scripts = self.clone / "scripts"
        self.scripts.mkdir()

    def git(self, root: pathlib.Path, *args: str, date: str = "") -> str:
        env = {"GIT_COMMITTER_DATE": date, "GIT_AUTHOR_DATE": date} if date else {}
        return subprocess.run(
            ["git", "-C", str(root), "-c", "user.name=t", "-c", "user.email=t@t",
             "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null", *args],
            check=True, capture_output=True, text=True, env={**os.environ, **env},
        ).stdout.strip()  # fmt: skip

    def commit(self, path: str, text: str | None, date: str) -> str:
        """Commit `text` at `path` (None deletes it) with this committer date."""
        if text is None:
            self.git(self.clone, "rm", "-q", path)
        else:
            (self.clone / path).parent.mkdir(parents=True, exist_ok=True)
            (self.clone / path).write_text(text)
            self.git(self.clone, "add", path)
        self.git(self.clone, "commit", "-q", "-m", date, date=date)
        return self.git(self.clone, "rev-parse", "HEAD")

    def pipeline(self, text: str | None, date: str) -> str:
        return self.commit(policy.CONFIG_PATH, text, date)

    def local(self) -> GhFake:
        """No API answers: any gh call fails the test."""
        return self.fake(
            [], {}, base="0" * 40, clones=(self.tmp / "none", self.scripts)
        )

    def test_the_floor_matches_the_contents_api_for_the_same_history(self) -> None:
        oldest = self.pipeline(DISABLED, "2026-10-01T00:00:00Z")
        older = self.pipeline(PIPELINE, "2026-10-11T02:00:00+02:00")
        self.commit("README.md", "unrelated", "2026-10-11T12:00:00Z")
        newest = self.pipeline(PIPELINE + "# edit\n", "2026-10-12T00:00:00Z")
        base = self.commit("README.md", "unrelated too", "2026-10-13T00:00:00Z")
        expected = policy.datetime.fromisoformat("2026-10-11T00:00:00Z")
        gh = self.local()
        self.assertEqual(policy.enabled_since(REPO, base), expected)
        self.assertEqual(policy.enabled_since(REPO, base, "local-babysit"), expected)
        with self.assertRaises(policy.PolicyReadError):
            policy.enabled_since(REPO, base, "pr-merge")
        self.assertEqual(gh.calls, [])
        self.fake(
            [
                self.commit_record(newest, "2026-10-12T00:00:00Z"),
                self.commit_record(older, "2026-10-11T00:00:00Z"),
                self.commit_record(oldest, "2026-10-01T00:00:00Z"),
            ],
            {newest: PIPELINE + "# edit\n", older: PIPELINE, oldest: DISABLED},
            base=base,
        )
        self.assertEqual(policy.enabled_since(REPO, base), expected)

    def test_a_run_longer_than_a_page_matches_the_paged_api(self) -> None:
        limit = policy.CONFIG_HISTORY_LIMIT
        disabled_date = "2026-09-01T00:00:00Z"
        configs = {self.pipeline(DISABLED, disabled_date): (DISABLED, disabled_date)}
        for n in range(limit + 5):
            text = PIPELINE + f"# {n}\n"
            date = f"2026-10-01T{n // 60:02}:{n % 60:02}:00Z"
            configs[self.pipeline(text, date)] = (text, date)
        base = next(reversed(configs))
        expected = policy.datetime.fromisoformat("2026-10-01T00:00:00Z")
        gh = self.local()
        self.assertEqual(policy.enabled_since(REPO, base), expected)
        self.assertEqual(gh.calls, [])
        records = [self.commit_record(sha, date) for sha, (_, date) in configs.items()]
        records.reverse()
        texts = {sha: text for sha, (text, _) in configs.items()}
        gh = self.fake(records[:limit], texts, base=base)
        second = self.HISTORY.replace(SHA, base).replace("&page=1", "&page=2")
        gh.rest[second] = records[limit:]
        self.assertEqual(policy.enabled_since(REPO, base), expected)

    def test_the_newest_config_commit_comes_from_the_same_clone(self) -> None:
        self.pipeline(PIPELINE, "2026-10-11T00:00:00Z")
        newest = self.pipeline(PIPELINE + "# edit\n", "2026-10-12T00:00:00Z")
        base = self.commit("README.md", "unrelated", "2026-10-13T00:00:00Z")
        gh = self.local()
        self.assertEqual(policy.newest_config_commit(REPO, base), newest)
        self.assertEqual(gh.calls, [])

    def test_a_deleted_pipeline_file_ends_the_enabled_run(self) -> None:
        self.pipeline(PIPELINE, "2026-10-01T00:00:00Z")
        self.pipeline(None, "2026-10-05T00:00:00Z")
        base = self.pipeline(PIPELINE, "2026-10-09T00:00:00Z")
        self.local()
        self.assertEqual(
            policy.enabled_since(REPO, base),
            policy.datetime.fromisoformat("2026-10-09T00:00:00Z"),
        )

    def test_more_than_100_enabled_commits_still_have_a_floor(self) -> None:
        for n in range(101):
            base = self.pipeline(
                f"{PIPELINE}# {n % 2}\n", f"2026-02-01T00:{n // 60:02d}:{n % 60:02d}Z"
            )
        gh = self.local()
        self.assertEqual(
            policy.enabled_since(REPO, base),
            policy.datetime.fromisoformat("2026-02-01T00:00:00Z"),
        )
        self.assertEqual(gh.calls, [])

    def test_a_shallow_clone_falls_back_to_the_api(self) -> None:
        self.pipeline(PIPELINE, "2026-10-01T00:00:00Z")
        base = self.pipeline(PIPELINE + "# edit\n", "2026-10-11T00:00:00Z")
        shallow = self.tmp / "shallow"
        self.git(
            self.tmp, "clone", "-q", "--depth", "1", self.clone.as_uri(), str(shallow)
        )
        self.fake(
            [self.commit_record(base, "2026-09-01T00:00:00Z")],
            {base: PIPELINE},
            base=base,
            clones=(shallow,),
        )
        self.assertEqual(
            policy.enabled_since(REPO, base),
            policy.datetime.fromisoformat("2026-09-01T00:00:00Z"),
        )

    def test_a_partial_clone_falls_back_to_the_api(self) -> None:
        self.pipeline(PIPELINE, "2026-10-01T00:00:00Z")
        base = self.pipeline(PIPELINE + "# edit\n", "2026-10-11T00:00:00Z")
        self.git(self.clone, "config", "uploadpack.allowFilter", "true")
        partial = self.tmp / "partial"
        self.git(
            self.tmp,
            "clone",
            "-q",
            "--no-checkout",
            "--filter=blob:none",
            self.clone.as_uri(),
            str(partial),
        )
        self.fake(
            [self.commit_record(base, "2026-09-01T00:00:00Z")],
            {base: PIPELINE},
            base=base,
            clones=(partial,),
        )
        self.assertEqual(
            policy.enabled_since(REPO, base),
            policy.datetime.fromisoformat("2026-09-01T00:00:00Z"),
        )

    def cut_history(self) -> tuple[str, Any]:
        """Three pipeline commits and a base; returns the middle commit and
        `_local_history` of the base before anything cuts the history."""
        self.pipeline(PIPELINE, "2026-10-01T00:00:00Z")
        middle = self.pipeline(PIPELINE + "# a\n", "2026-10-11T00:00:00Z")
        self.pipeline(PIPELINE + "# b\n", "2026-10-12T00:00:00Z")
        self.base = self.commit("README.md", "unrelated", "2026-10-13T00:00:00Z")
        self.local()
        whole = policy._local_history(self.base)
        assert whole is not None and len(whole[1]) == 3
        return middle, whole

    def test_a_graft_file_does_not_cut_the_history(self) -> None:
        middle, whole = self.cut_history()
        (self.clone / ".git" / "info").mkdir(exist_ok=True)
        (self.clone / ".git" / "info" / "grafts").write_text(f"{middle}\n")
        self.assertEqual(policy._local_history(self.base), whole)

    def test_a_replace_ref_does_not_cut_the_history(self) -> None:
        middle, whole = self.cut_history()
        self.git(self.clone, "replace", "--graft", middle)
        self.assertEqual(policy._local_history(self.base), whole)

    def test_the_base_config_comes_from_the_clone(self) -> None:
        self.commit(TEAM_YAML, SOURCE_CONTROL, "2026-10-01T00:00:00Z")
        base = self.pipeline(PIPELINE, "2026-10-02T00:00:00Z")
        gh = self.local()
        config = policy.read_config_at(REPO, base)
        self.assertEqual(
            (config.authority, config.agent_identity, config.loop_merge),
            ("local-babysit", IDENTITY, "c2-mechanical"),
        )
        self.assertEqual(gh.calls, [])

    def test_a_symlinked_config_reads_the_api_as_before(self) -> None:
        self.commit("docs/source-control.yaml", SOURCE_CONTROL, "2026-10-01T00:00:00Z")
        (self.clone / TEAM_YAML).parent.mkdir(parents=True, exist_ok=True)
        (self.clone / TEAM_YAML).symlink_to("../source-control.yaml")
        self.git(self.clone, "add", TEAM_YAML)
        base = self.pipeline(PIPELINE, "2026-10-02T00:00:00Z")
        gh = self.local()
        api = f"repos/{REPO}/contents/{TEAM_YAML}?ref={base}"
        gh.rest[api] = file_payload(SOURCE_CONTROL)
        config = policy.read_config_at(REPO, base)
        self.assertEqual(config.loop_merge, "c2-mechanical")
        self.assertEqual(gh.calls, [["api", api]])

    def test_a_base_missing_from_the_clone_reads_the_api_not_no_config(
        self,
    ) -> None:
        self.pipeline(DISABLED, "2026-10-01T00:00:00Z")
        gh = self.fake([], {SHA: PIPELINE}, clones=(self.scripts,))
        config = policy.read_config_at(REPO, SHA)
        self.assertEqual(
            (config.authority, config.agent_identity), ("local-babysit", IDENTITY)
        )
        self.assertIn(
            ["api", f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={SHA}"], gh.calls
        )

    def test_changed_file_modes_come_from_the_clone(self) -> None:
        base = self.commit("tool.sh", "echo\n", "2026-10-01T00:00:00Z")
        (self.clone / "tool.sh").chmod(0o755)
        self.git(self.clone, "update-index", "--chmod=+x", "tool.sh")
        self.git(self.clone, "commit", "-q", "-m", "x", date="2026-10-02T00:00:00Z")
        head = self.git(self.clone, "rev-parse", "HEAD")
        gh = self.local()
        gh.rest[f"repos/{REPO}/pulls/7/files?per_page=100"] = [
            {
                "filename": "tool.sh",
                "status": "modified",
                "additions": 0,
                "deletions": 0,
            }
        ]
        pr = {
            "number": 7,
            "changed_files": 1,
            "head": {"sha": head},
            "base": {"sha": base},
        }
        files, complete = policy.changed_files(REPO, pr)
        self.assertTrue(complete)
        self.assertEqual(
            [(f.path, f.mode, f.previous_mode) for f in files],
            [("tool.sh", "100755", "100644")],
        )
        blob = self.git(self.clone, "rev-parse", f"{head}:tool.sh")
        self.assertEqual([(f.blob, f.previous_blob) for f in files], [(blob, blob)])
        self.assertEqual([f.diff_read for f in files], [False])
        self.assertEqual(
            gh.calls,
            [
                [
                    "api",
                    f"repos/{REPO}/pulls/7/files?per_page=100",
                    "--paginate",
                    "--slurp",
                ]
            ],
        )

    def test_a_no_patch_file_is_read_from_the_clone_diff_only_as_text(self) -> None:
        base = self.commit("docs/big.md", "old\n", "2026-10-01T00:00:00Z")
        self.commit("docs/big.md", "x" * 4000 + "\n", "2026-10-02T00:00:00Z")
        (self.clone / "tool.bin").write_bytes(b"\0binary\n")
        self.git(self.clone, "add", "tool.bin")
        self.git(self.clone, "commit", "-q", "-m", "y", date="2026-10-03T00:00:00Z")
        head = self.git(self.clone, "rev-parse", "HEAD")
        gh = self.local()
        gh.rest[f"repos/{REPO}/pulls/7/files?per_page=100"] = [
            {"filename": "docs/big.md", "status": "modified", "additions": 1, "deletions": 1},
            {"filename": "tool.bin", "status": "added", "additions": 0, "deletions": 0},
            {
                "filename": "docs/small.md",
                "status": "added",
                "additions": 1,
                "deletions": 0,
                "patch": "@@",
            },
        ]  # fmt: skip
        pr = {
            "number": 7,
            "changed_files": 3,
            "head": {"sha": head},
            "base": {"sha": base},
        }
        files, _ = policy.changed_files(REPO, pr)
        self.assertEqual(
            [(f.path, f.diff_read) for f in files],
            [("docs/big.md", True), ("tool.bin", False), ("docs/small.md", False)],
        )
        self.assertFalse(policy._diff_read("0" * 40, head, "docs/big.md"))

    def test_a_tree_missing_from_the_clone_reads_the_api(self) -> None:
        self.pipeline(PIPELINE, "2026-10-01T00:00:00Z")
        gh = self.fake([], {}, clones=(self.scripts,))
        gh.rest[f"repos/{REPO}/git/trees/{SHA}?recursive=1"] = {
            "truncated": False,
            "tree": [{"path": "docs/a.md", "mode": "100644"}],
        }
        self.assertEqual(
            policy._tree_modes("owner", "repo", SHA), {"docs/a.md": "100644"}
        )

    def test_a_clone_without_the_base_falls_back_to_the_api(self) -> None:
        self.pipeline(PIPELINE, "2026-10-01T00:00:00Z")
        self.fake(
            [self.commit_record(SHA, "2026-09-02T00:00:00Z")],
            {SHA: PIPELINE},
            clones=(self.clone,),
        )
        self.assertEqual(
            policy.enabled_since(REPO, SHA),
            policy.datetime.fromisoformat("2026-09-02T00:00:00Z"),
        )


LANE_PIPELINE = PIPELINE.replace("local-babysit", "pr-merge").replace(
    "  diff-check:",
    "  report-only: true\n  require-verifier-verdict: true\n  diff-check:",
)
MECHANICAL = "work-class: mechanical"
LANE_DENIED = (
    ".github/**",
    "docs/conventions/**",
    "plugins/source-control/skills/babysit-prs/**",
    ".claude/**",
    "plugins/*/skills/**",
    "plugins/*/agents/**",
)
ISSUE_HOLDS = (
    "needs-human",
    "needs-owner-decision",
    "needs-reporter-info",
)


class LaneConfig(unittest.TestCase):
    """`merge.report-only` (plan Phase 1): the lane starts report-only and the
    owner flips it live (D16); anything but true or false keeps it report-only."""

    def test_report_only_is_read(self) -> None:
        config_fake(self, LANE_PIPELINE)
        config = policy.read_config_at(REPO, SHA)
        self.assertEqual((config.authority, config.report_only), ("pr-merge", True))

    def test_absent_is_live_and_an_unknown_value_is_report_only(self) -> None:
        config_fake(self, PIPELINE)
        self.assertIs(policy.read_config_at(REPO, SHA).report_only, False)
        config_fake(
            self, LANE_PIPELINE.replace("report-only: true", "report-only: yes")
        )
        self.assertIs(policy.read_config_at(REPO, SHA).report_only, True)

    def diff_check(self, lines: str) -> Any:
        text = LANE_PIPELINE.replace(
            "    max-changed-lines: 200\n", "".join(f"    {x}\n" for x in lines)
        )
        config_fake(self, text)
        return policy.read_config_at(REPO, SHA)

    def test_the_lane_switches_default_to_off(self) -> None:
        config = self.diff_check([])
        self.assertEqual(
            (
                config.high_path_floor,
                config.max_changed_files,
                config.max_changed_lines,
                config.rung,
            ),
            (False, None, None, "C2"),
        )

    def test_the_lane_switches_are_read(self) -> None:
        config = self.diff_check(
            [
                "high-path-floor: true",
                "max-changed-files: 8",
                "max-changed-lines: 400",
            ]
        )
        self.assertEqual(
            (
                config.high_path_floor,
                config.max_changed_files,
                config.max_changed_lines,
            ),
            (True, 8, 400),
        )

    def test_the_retired_c2_contradictions_key_only_leaves_a_note(self) -> None:
        config = self.diff_check(["c2-contradictions: true"])
        self.assertEqual(config.rung, "C2")
        self.assertEqual(
            config.notes,
            (
                "merge.diff-check.c2-contradictions is retired and has no effect:"
                " no work class is read",
            ),
        )
        self.assertFalse(hasattr(config, "c2_contradictions"))
        self.assertEqual(self.diff_check(["c2-contradictions: false"]).notes, ())

    def test_path_holds_are_off_unless_set_true(self) -> None:
        self.assertIs(self.diff_check([]).path_holds, False)
        self.assertIs(self.diff_check(["path-holds: false"]).path_holds, False)
        self.assertIs(self.diff_check(["path-holds: true"]).path_holds, True)
        self.assertIs(self.diff_check(["path-holds: True"]).path_holds, True)
        config = self.diff_check(["path-holds: maybe"])
        self.assertIs(config.path_holds, False)
        self.assertEqual(len(config.notes), 1)

    def pin_hold(self, line: str) -> Any:
        config_fake(
            self, LANE_PIPELINE.replace("  diff-check:", f"{line}  diff-check:")
        )
        return policy.read_config_at(REPO, SHA)

    def test_the_pin_hold_is_on_only_when_true(self) -> None:
        for line, held, notes in (
            ("", False, 0),
            ("  pin-hold: false\n", False, 0),
            ("  pin-hold: maybe\n", False, 1),
            ("  pin-hold: true\n", True, 0),
        ):
            with self.subTest(line):
                config = self.pin_hold(line)
                self.assertIs(config.pin_hold, held)
                self.assertEqual(len(config.notes), notes)

    def test_either_side_setting_the_pin_hold_holds(self) -> None:
        off = self.pin_hold("")
        on = dataclasses.replace(off, pin_hold=True)
        self.assertIs(policy.stricter_config(off, on).pin_hold, True)
        self.assertIs(policy.stricter_config(on, off).pin_hold, True)
        self.assertIs(policy.stricter_config(off, off).pin_hold, False)

    def test_pin_holds_reads_the_default_branch_and_is_off_when_unreadable(
        self,
    ) -> None:
        on = self.pin_hold("  pin-hold: true\n")
        with mock.patch.object(policy, "_default_branch_config", return_value=on):
            self.assertIs(policy.pin_holds(REPO), True)
        for error in (policy.PolicyReadError("x"), policy.StopReadError("y", "z")):
            with (
                self.subTest(type(error).__name__),
                mock.patch.object(policy, "_default_branch_config", side_effect=error),
            ):
                self.assertIs(policy.pin_holds(REPO), False)

    def test_a_switch_neither_true_nor_false_is_off_and_a_bad_cap_is_off(
        self,
    ) -> None:
        config = self.diff_check(["high-path-floor: maybe"])
        self.assertIs(config.high_path_floor, False)
        self.assertEqual(len(config.notes), 1)
        config = self.diff_check(["max-changed-files: lots"])
        self.assertEqual((config.rung, config.max_changed_files), ("off", None))


class LaneEligibility(unittest.TestCase):
    """The pr-merge lane's eligibility (merge-criterion plan, Design 1 and 2):
    a pull request the lanes App opened, not a fork or a dependency
    manager's, with exactly one closing issue in this repository and a diff
    touching no denied path, is fixed class C2. No `work-class:` label is
    read, on the issue or the pull request, but the trust hold
    (`trust_refusal`) still refuses an issue carrying a label naming untrusted
    work, or one a non-human removed; the verifier verdict, bound to that
    closing issue, is the merge criterion."""

    ISSUE = 41
    TIMELINE = f"repos/{REPO}/issues/41/timeline?per_page=100"
    FILES = f"repos/{REPO}/pulls/7/files?per_page=100"
    COMMENTS = f"repos/{REPO}/issues/41/comments?per_page=100"

    def issue_node(
        self,
        number: int = 41,
        labels: list[str] | None = None,
        repository: str = REPO,
    ) -> dict[str, Any]:
        names = [] if labels is None else labels
        return {
            "number": number,
            "lastEditedAt": None,
            "repository": {"nameWithOwner": repository},
            "labels": {"totalCount": len(names), "nodes": [{"name": n} for n in names]},
        }

    def fake(
        self,
        *,
        labels: list[str] | None = None,
        files: list[str] | None = None,
        pr_labels: list[str] | None = None,
        closing: list[dict[str, Any]] | None = None,
        author: dict[str, str] | None = None,
        base_ref: str = "main",
        body: str | None = None,
        timeline: Any = (),
    ) -> GhFake:
        issues = [self.issue_node(labels=labels)] if closing is None else closing
        names = pr_labels or []
        gh = GhFake().install(self)
        gh.rest[f"repos/{REPO}"] = {"default_branch": "main"}
        gh.rest[self.TIMELINE] = list(timeline) if timeline != 502 else 502
        gh.graphql["PolicyEligibility"] = {
            "repository": {
                "pullRequest": {
                    "number": 7,
                    "body": body,
                    "baseRefName": base_ref,
                    "createdAt": PR_CREATED,
                    "lastEditedAt": "2026-10-12T13:00:00Z",
                    "isCrossRepository": False,
                    "author": author or bot("agent-lanes"),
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
        self.paths = ["docs/guide.md"] if files is None else files
        gh.rest[self.FILES] = [{"filename": p} for p in self.paths]
        return gh

    def eligibility(
        self, changed: int | None = None, holds: tuple[str, ...] = ISSUE_HOLDS
    ) -> Any:
        pr = {
            "number": 7,
            "base": {"sha": SHA},
            "changed_files": len(self.paths) if changed is None else changed,
        }
        return policy.lane_eligibility(
            REPO,
            7,
            pr=pr,
            denied_paths=LANE_DENIED,
            agent_identity=IDENTITY,
            permission=HUMANS,
            issue_holds=holds,
        )

    def test_a_lane_pr_whose_issue_has_no_class_label_is_eligible_as_c2(self) -> None:
        gh = self.fake()
        result = self.eligibility()
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual((result.work_class, result.issue), ("C2", 41))
        calls = [" ".join(c) for c in gh.calls]
        self.assertEqual(sum(self.TIMELINE in c for c in calls), 1)
        self.assertFalse(any(self.COMMENTS in c for c in calls))

    def test_a_class_label_on_the_issue_or_the_pr_is_ignored(self) -> None:
        for labels in (
            ["work-class: scoped"],
            ["Work-Class: Structural"],
        ):
            with self.subTest(labels=labels):
                self.fake(labels=labels, pr_labels=["work-class: structural"])
                result = self.eligibility()
                self.assertTrue(result.eligible, result.reason)
                self.assertEqual(result.work_class, "C2")

    def test_an_issue_labeled_untrusted_refuses_in_any_spelling(self) -> None:
        for label in (
            "provenance: untrusted",
            "Work-Class: Untrusted_Provenance",
            "untrusted",
        ):
            with self.subTest(label=label):
                self.fake(labels=[MECHANICAL, label])
                result = self.eligibility()
                self.assertFalse(result.eligible)
                self.assertEqual(result.reason, "untrusted-provenance")

    def test_the_label_match_agrees_with_the_queue_step(self) -> None:
        table = json.loads(
            (
                pathlib.Path(__file__).parent / "fixtures/untrusted-labels.json"
            ).read_text(encoding="utf-8")
        )
        for want, labels in ((True, table["holds"]), (False, table["passes"])):
            for label in labels:
                with self.subTest(label=label):
                    self.assertIs(policy._untrusted(label), want)

    def test_the_trust_label_removed_by_a_non_human_refuses(self) -> None:
        def unlabeled(actor: dict[str, str], via: Any = None) -> dict[str, Any]:
            return {
                "event": "unlabeled",
                "label": {"name": "provenance: untrusted"},
                "actor": actor,
                "performed_via_github_app": via,
            }

        for event in (
            unlabeled({"login": IDENTITY, "type": "Bot"}),
            unlabeled({"login": OPERATOR, "type": "User"}, {"slug": "agent"}),
            unlabeled({"login": "reader", "type": "User"}),
        ):
            with self.subTest(event=event):
                self.fake(timeline=[event])
                self.assertEqual(
                    self.eligibility().reason,
                    "untrusted-provenance-removed-by-non-human",
                )
        self.fake(timeline=[unlabeled({"login": "maintainer", "type": "User"})])
        self.assertTrue(self.eligibility().eligible)

    def test_unreadable_labels_or_timeline_refuse(self) -> None:
        cut = self.issue_node(labels=[MECHANICAL])
        cut["labels"]["totalCount"] = 101
        self.fake(closing=[cut])
        self.assertEqual(self.eligibility().reason, "issue-labels-unreadable")
        self.fake(timeline=502)
        self.assertTrue(str(self.eligibility().reason).startswith("unreadable: "))

    def test_a_pr_the_lanes_app_did_not_open_is_ineligible(self) -> None:
        for author in (user(OPERATOR), bot("other-app")):
            with self.subTest(author["login"]):
                self.fake(author=author)
                result = self.eligibility()
                self.assertFalse(result.eligible)
                self.assertEqual(result.reason, "not-lane-authored")

    def test_no_or_several_closing_issues_refuse(self) -> None:
        self.fake(closing=[])
        self.assertEqual(self.eligibility().reason, "linked-issues:0")
        self.fake(closing=[self.issue_node(), self.issue_node(number=42)])
        self.assertEqual(self.eligibility().reason, "linked-issues:2")

    def test_a_closing_issue_in_another_repository_refuses(self) -> None:
        self.fake(closing=[self.issue_node(repository="other/repo")])
        self.assertEqual(self.eligibility().reason, "linked-issue-other-repository")

    def test_a_denied_path_pr_refuses(self) -> None:
        for path in (
            ".github/workflows/x.yml",
            "docs/conventions/pr-pipeline.yaml",
            "plugins/source-control/skills/babysit-prs/scripts/babysit_merge.py",
            ".claude/rules/x.md",
            "plugins/foo/skills/bar/SKILL.md",
            "plugins/foo/agents/baz.md",
        ):
            with self.subTest(path):
                self.fake(files=["docs/guide.md", path])
                result = self.eligibility()
                self.assertFalse(result.eligible)
                self.assertEqual(result.reason, f"denied-path:{path}")

    def test_the_live_config_denies_no_path(self) -> None:
        live = pathlib.Path(__file__).resolve().parents[6] / policy.CONFIG_PATH
        values = policy._concern_values(
            live.read_text(encoding="utf-8"),
            [("merge.diff-check.denied-paths", True)],
        )
        denied = tuple((values or {}).get("merge.diff-check.denied-paths", ()))
        self.assertEqual(denied, ())
        for path in (
            ".github/workflows/x.yml",
            "docs/conventions/pr-pipeline.yaml",
            "plugins/source-control/skills/babysit-prs/scripts/babysit_merge.py",
            ".claude/rules/x.md",
            "plugins/foo/skills/bar/SKILL.md",
            "plugins/foo/agents/baz.md",
            "plugins/foo/hooks/hooks.json",
            "plugins/foo/.claude-plugin/plugin.json",
            "scripts/check-convention-yaml.sh",
            "plugins/source-control/scripts/source-control-babysit-merge",
        ):
            with self.subTest(path):
                self.fake(files=["docs/guide.md", path])
                result = policy.lane_eligibility(
                    REPO,
                    7,
                    pr={"number": 7, "base": {"sha": SHA}, "changed_files": 2},
                    denied_paths=denied,
                    agent_identity=IDENTITY,
                    issue_holds=ISSUE_HOLDS,
                )
                self.assertTrue(result.eligible, result.reason)
                self.assertEqual(result.work_class, "C2")

    def test_a_renamed_file_from_a_denied_path_refuses(self) -> None:
        gh = self.fake()
        gh.rest[self.FILES] = [
            {"filename": "docs/moved.md", "previous_filename": ".claude/old.md"}
        ]
        self.assertEqual(self.eligibility().reason, "denied-path:.claude/old.md")

    def test_a_file_listing_short_of_the_changed_count_refuses(self) -> None:
        self.fake()
        self.assertEqual(
            self.eligibility(changed=3001).reason, "changed-files-incomplete"
        )

    def test_no_denied_paths_configured_allows_any_path(self) -> None:
        self.fake(files=["plugins/source-control/skills/babysit-prs/scripts/x.py"])
        result = policy.lane_eligibility(
            REPO,
            7,
            pr={"number": 7, "base": {"sha": SHA}, "changed_files": 1},
            denied_paths=(),
            agent_identity=IDENTITY,
            issue_holds=ISSUE_HOLDS,
        )
        self.assertTrue(result.eligible, result.reason)

    def test_no_identity_trusts_no_author(self) -> None:
        self.fake()
        result = policy.lane_eligibility(
            REPO,
            7,
            pr={"number": 7, "base": {"sha": SHA}, "changed_files": 1},
            denied_paths=LANE_DENIED,
            agent_identity=None,
        )
        self.assertEqual(result.reason, "not-lane-authored")

    def test_a_pr_into_another_branch_refuses(self) -> None:
        self.fake(base_ref="release")
        self.assertEqual(self.eligibility().reason, "base-not-default:release")
        self.assertEqual(
            policy.recheck_lane_issue(REPO, 7, issue=41, holds=ISSUE_HOLDS),
            "base-not-default:release",
        )

    def test_an_unreadable_default_branch_refuses(self) -> None:
        gh = self.fake()
        gh.rest[f"repos/{REPO}"] = 502
        self.assertTrue(self.eligibility().reason.startswith("unreadable:"))
        reason = policy.recheck_lane_issue(REPO, 7, issue=41, holds=ISSUE_HOLDS)
        self.assertTrue(str(reason).startswith("unreadable:"))

    def test_the_enqueue_recheck_reads_the_closing_issue_again(self) -> None:
        def recheck(issue: int | None = 41) -> str | None:
            return policy.recheck_lane_issue(REPO, 7, issue=issue, holds=ISSUE_HOLDS)

        self.fake()
        self.assertIsNone(recheck())
        self.fake(labels=[])
        self.assertIsNone(recheck())
        self.fake(closing=[self.issue_node(number=42)])
        self.assertEqual(recheck(), "closing-issue-changed:41>42")
        self.fake(closing=[])
        self.assertEqual(recheck(), "linked-issues:0")
        self.fake(closing=[self.issue_node(repository="other/repo")])
        self.assertEqual(recheck(), "linked-issue-other-repository")
        self.fake()
        self.assertEqual(recheck(None), "closing-issue-changed:None>41")

    def test_each_configured_hold_on_the_issue_refuses_at_both_reads(self) -> None:
        for label in ISSUE_HOLDS:
            with self.subTest(label=label):
                self.fake(labels=["agent-ready", label.upper()])
                self.assertEqual(
                    self.eligibility().reason, f"closing-issue-held:{label}"
                )
                self.assertEqual(
                    policy.recheck_lane_issue(REPO, 7, issue=41, holds=ISSUE_HOLDS),
                    f"closing-issue-held:{label}",
                )

    def test_an_unheld_issue_passes_both_reads(self) -> None:
        self.fake(labels=["agent-ready", "priority: low"])
        result = self.eligibility()
        self.assertTrue(result.eligible, result.reason)
        self.assertIsNone(
            policy.recheck_lane_issue(REPO, 7, issue=41, holds=ISSUE_HOLDS)
        )

    def test_a_hold_on_a_refs_issue_refuses(self) -> None:
        gh = self.fake(closing=[], body="Refs: #41")
        gh.graphql["PolicyRefsIssue"] = refs_answer(
            self.issue_node(labels=["needs-owner-decision"])
        )
        self.assertEqual(
            self.eligibility().reason, "closing-issue-held:needs-owner-decision"
        )

    def test_no_resolved_hold_label_refuses_at_both_reads(self) -> None:
        self.fake()
        self.assertEqual(
            self.eligibility(holds=()).reason, "closing-issue-holds-unresolved"
        )
        self.assertEqual(
            policy.recheck_lane_issue(REPO, 7, issue=41),
            "closing-issue-holds-unresolved",
        )

    def test_issue_labels_read_short_refuse_at_the_recheck(self) -> None:
        node = self.issue_node(labels=["agent-ready"])
        node["labels"]["totalCount"] = 101
        self.fake(closing=[node])
        self.assertEqual(
            policy.recheck_lane_issue(REPO, 7, issue=41, holds=ISSUE_HOLDS),
            "issue-labels-unreadable",
        )


class IssueHoldLabels(unittest.TestCase):
    """#7783: the labels a lane pull request's linked issue holds it on are
    resolve-issue's `labels-absent`, read through the merge config reader,
    else the tracker's human-gated role label."""

    def test_the_configured_list_is_the_hold_set(self) -> None:
        text = (
            LANE_PIPELINE
            + "activities:\n  resolve-issue:\n    applies-when:\n"
            + "      labels-absent: [needs-human, needs-owner-decision, needs-reporter-info]\n"
        )
        config_fake(self, text)
        config = policy.read_config_at(REPO, SHA)
        self.assertEqual(config.issue_holds, ISSUE_HOLDS)
        self.assertEqual(policy.issue_hold_labels(config, "awaiting"), ISSUE_HOLDS)

    def test_without_the_list_the_human_gated_label_holds(self) -> None:
        config_fake(self, LANE_PIPELINE)
        config = policy.read_config_at(REPO, SHA)
        self.assertEqual(config.issue_holds, ())
        self.assertEqual(policy.issue_hold_labels(config, "awaiting"), ("awaiting",))
        self.assertEqual(policy.issue_hold_labels(config, None), ())
        issue = LaneEligibility.issue_node(self, labels=["Awaiting"])
        self.assertEqual(
            policy.issue_hold_refusal(issue, ("awaiting",)),
            "closing-issue-held:awaiting",
        )
        self.assertIsNone(policy.issue_hold_refusal(issue, ("needs-human",)))

    def test_with_a_work_status_reader_a_mapped_hold_label_holds_nothing(self) -> None:
        config = policy.IssueStatusConfig(
            field_id=48484079,
            options=(("1", "needs-human"), ("2", "agent-ready")),
            labels=(
                ("needs-human", ("needs-human",)),
                ("agent-ready", ("agent-ready",)),
            ),
            order=("needs-human", "agent-ready"),
        )

        class FieldReads(policy.IssueStatusReader):
            def __call__(self, number: int) -> str | None:
                return states[number]

        states = {41: "agent-ready", 42: "needs-human"}
        reader = FieldReads(REPO, config)
        holds = ("needs-human", "attended")
        labeled = LaneEligibility.issue_node(self, labels=["needs-human"])
        self.assertIsNone(
            policy.issue_hold_refusal({**labeled, "number": 41}, holds, reader)
        )
        self.assertEqual(
            policy.issue_hold_refusal({**labeled, "number": 42}, holds, reader),
            "closing-issue-held:needs-human",
        )
        attended = LaneEligibility.issue_node(self, labels=["attended"])
        self.assertEqual(
            policy.issue_hold_refusal({**attended, "number": 41}, holds, reader),
            "closing-issue-held:attended",
        )

    def test_the_stricter_config_holds_on_both_sides_lists(self) -> None:
        base = policy.PipelineConfig(
            SHA, "C2", "pr-merge", IDENTITY, None, (), None, issue_holds=("a",)
        )
        main = dataclasses.replace(base, base_sha="b" * 40, issue_holds=("b", "a"))
        self.assertEqual(policy.stricter_config(base, main).issue_holds, ("a", "b"))


class BaselineFile(unittest.TestCase):
    """`merge.baseline-file` is read through the merge config reader, unset is
    None, and the stricter config keeps it only when both sides name it."""

    FILE = "docs/upstream/claude-code-native-surfaces.min.json"

    def test_the_configured_file_is_read(self) -> None:
        text = LANE_PIPELINE.replace(
            "  diff-check:", f"  baseline-file: {self.FILE}\n  diff-check:"
        )
        config_fake(self, text)
        self.assertEqual(policy.read_config_at(REPO, SHA).baseline_file, self.FILE)

    def test_unset_is_none(self) -> None:
        config_fake(self, LANE_PIPELINE)
        self.assertIsNone(policy.read_config_at(REPO, SHA).baseline_file)

    def test_the_stricter_config_keeps_only_an_agreed_file(self) -> None:
        base = policy.PipelineConfig(
            SHA, "C2", "pr-merge", IDENTITY, None, (), None, baseline_file=self.FILE
        )
        for other, want in ((self.FILE, self.FILE), (None, None), ("docs/x", None)):
            with self.subTest(other=other):
                main = dataclasses.replace(base, base_sha="b" * 40, baseline_file=other)
                self.assertEqual(policy.stricter_config(base, main).baseline_file, want)
                self.assertEqual(policy.stricter_config(main, base).baseline_file, want)


class SyncedCopy(unittest.TestCase):
    """`merge.synced-copy` is read through the merge config reader, unset is
    none, a non-id entry takes no App, and the stricter config keeps only the
    Apps and the branch both sides name."""

    BRANCH = "chore/standards-sync"

    def config(self, apps: str) -> str:
        return LANE_PIPELINE.replace(
            "  diff-check:",
            f"  synced-copy:\n    apps: {apps}\n    branch: {self.BRANCH}\n  diff-check:",
        )

    def test_the_configured_key_is_read(self) -> None:
        config_fake(self, self.config("[300666570]"))
        read = policy.read_config_at(REPO, SHA)
        self.assertEqual(read.synced_copy_apps, (300666570,))
        self.assertEqual(read.synced_copy_branch, self.BRANCH)

    def test_unset_is_none(self) -> None:
        config_fake(self, LANE_PIPELINE)
        read = policy.read_config_at(REPO, SHA)
        self.assertEqual(read.synced_copy_apps, ())
        self.assertIsNone(read.synced_copy_branch)

    def test_an_entry_that_is_no_id_takes_no_app(self) -> None:
        config_fake(self, self.config("[300666570, sync-bot]"))
        read = policy.read_config_at(REPO, SHA)
        self.assertEqual(read.synced_copy_apps, ())
        self.assertTrue(any("merge.synced-copy.apps" in note for note in read.notes))

    def test_the_stricter_config_keeps_only_what_both_sides_name(self) -> None:
        base = policy.PipelineConfig(
            SHA,
            "C2",
            "pr-merge",
            IDENTITY,
            None,
            (),
            None,
            synced_copy_apps=(7, 8),
            synced_copy_branch=self.BRANCH,
        )
        for apps, branch, want_apps, want_branch in (
            ((7, 8), self.BRANCH, (7, 8), self.BRANCH),
            ((8,), self.BRANCH, (8,), self.BRANCH),
            ((), self.BRANCH, (), self.BRANCH),
            ((7, 8), None, (7, 8), None),
            ((7, 8), "chore/other", (7, 8), None),
        ):
            with self.subTest(apps=apps, branch=branch):
                main = dataclasses.replace(
                    base,
                    base_sha="b" * 40,
                    synced_copy_apps=apps,
                    synced_copy_branch=branch,
                )
                for merged in (
                    policy.stricter_config(base, main),
                    policy.stricter_config(main, base),
                ):
                    self.assertEqual(sorted(merged.synced_copy_apps), sorted(want_apps))
                    self.assertEqual(merged.synced_copy_branch, want_branch)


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


class RefsIssueEligibility(unittest.TestCase):
    """Owner decision 2026-10-23: a pull request that closes no issue and
    names one with a plain `Refs: #<n>` line is read as if that issue closed
    it. The expected numbers are the ones each body names."""

    issue_node = LaneEligibility.issue_node
    fake = LaneEligibility.fake
    FILES = LaneEligibility.FILES
    TIMELINE = LaneEligibility.TIMELINE
    eligibility = LaneEligibility.eligibility

    def refs_calls(self, gh: GhFake) -> int:
        return sum("query PolicyRefsIssue" in " ".join(c) for c in gh.calls)

    def test_a_lane_pr_naming_one_issue_with_refs_is_eligible(self) -> None:
        gh = self.fake(closing=[], body="Refs: #41\n\n## Summary\n\nPart one.")
        gh.graphql["PolicyRefsIssue"] = refs_answer(self.issue_node())
        result = self.eligibility()
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual((result.work_class, result.issue), ("C2", 41))
        self.assertIsNone(
            policy.recheck_lane_issue(REPO, 7, issue=41, holds=ISSUE_HOLDS)
        )

    def test_hidden_refs_lines_name_nothing(self) -> None:
        for body in (
            "<!-- Refs: #41 -->",
            "<!--\nRefs: #41",
            "```\nRefs: #41\n```",
            "~~~~\nRefs: #41\n~~~\n~~~~",
            "````md\nRefs: #41",
            "    Refs: #41",
            "> Refs: #41",
            "Fixes nothing. Refs: #41",
        ):
            with self.subTest(body=body):
                gh = self.fake(closing=[], body=body)
                self.assertEqual(self.eligibility().reason, "linked-issues:0")
                self.assertEqual(self.refs_calls(gh), 0)

    def test_a_refs_line_after_a_closed_fence_counts(self) -> None:
        gh = self.fake(closing=[], body="```\nRefs: #9\n```\r\nRefs: #41")
        gh.graphql["PolicyRefsIssue"] = refs_answer(self.issue_node())
        result = self.eligibility()
        self.assertEqual((result.reason, result.issue), (None, 41))

    def test_another_repository_or_several_issues_refuse(self) -> None:
        for body, reason in (
            ("Refs: other/repo#41", "refs-line-not-plain"),
            ("Refs: https://github.com/other/repo/issues/41", "refs-line-not-plain"),
            ("Refs: #41, #42", "refs-line-not-plain"),
            ("refs: #41", "refs-line-not-plain"),
            ("Refs: #41\nRefs: other/repo#42", "refs-line-not-plain"),
            ("Refs: #41\n\nRefs: #42", "refs-issues:2"),
        ):
            with self.subTest(body=body):
                gh = self.fake(closing=[], body=body)
                self.assertEqual(self.eligibility().reason, reason)
                self.assertEqual(self.refs_calls(gh), 0)
        gh = self.fake(closing=[], body="Refs: #41\nRefs: #41")
        gh.graphql["PolicyRefsIssue"] = refs_answer(self.issue_node())
        self.assertEqual(self.eligibility().issue, 41)

    def test_a_refs_number_that_is_a_pull_request_or_moved_refuses(self) -> None:
        gh = self.fake(closing=[], body="Refs: #41")
        gh.graphql["PolicyRefsIssue"] = refs_answer(pulls=(41,))
        self.assertEqual(self.eligibility().reason, "refs-not-an-issue")
        gh = self.fake(closing=[], body="Refs: #41")
        gh.graphql["PolicyRefsIssue"] = refs_answer(
            self.issue_node(repository="other/repo")
        )
        self.assertEqual(self.eligibility().reason, "linked-issue-other-repository")
        gh = self.fake(closing=[], body="Refs: #41")
        gh.graphql["PolicyRefsIssue"] = 502
        self.assertTrue(self.eligibility().reason.startswith("unreadable:"))

    def test_a_refs_number_that_names_nothing_refuses_as_no_issue(self) -> None:
        gh = self.fake(closing=[], body="Refs: #99999")
        gh.graphql["PolicyRefsIssue"] = refs_answer(self.issue_node())
        self.assertEqual(self.eligibility().reason, "refs-not-an-issue")
        self.assertTrue(policy.no_issue_here("refs-not-an-issue"))
        self.assertEqual(
            policy.recheck_lane_issue(REPO, 7, issue=41), "refs-not-an-issue"
        )
        for errors in (
            [{"type": "NOT_FOUND", "path": ["repository"]}],
            [
                {"type": "NOT_FOUND", "path": ["repository", "issueOrPullRequest"]},
                {"type": "INTERNAL"},
            ],
            [{"type": "RATE_LIMITED", "path": ["repository", "issueOrPullRequest"]}],
        ):
            with self.subTest(errors=errors):
                gh = self.fake(closing=[], body="Refs: #99999")
                answer = {
                    "data": {"repository": {"issueOrPullRequest": None}},
                    "errors": errors,
                }
                gh.graphql["PolicyRefsIssue"] = subprocess.CompletedProcess(
                    [], 1, json.dumps(answer), "gh: error"
                )
                self.assertTrue(self.eligibility().reason.startswith("unreadable:"))
        gh = self.fake(closing=[], body="Refs: #41")
        gh.graphql["PolicyRefsIssue"] = {}
        self.assertTrue(self.eligibility().reason.startswith("unreadable:"))
        gh = self.fake(closing=[], body="Refs: #41")
        gh.graphql["PolicyRefsIssue"] = {"repository": {"issueOrPullRequest": None}}
        self.assertTrue(self.eligibility().reason.startswith("unreadable:"))

    def test_a_closing_issue_wins_over_refs(self) -> None:
        gh = self.fake(body="Refs: #42")
        result = self.eligibility()
        self.assertEqual((result.reason, result.issue), (None, 41))
        self.assertEqual(self.refs_calls(gh), 0)
        self.fake(
            closing=[self.issue_node(), self.issue_node(number=42)], body="Refs: #41"
        )
        self.assertEqual(self.eligibility().reason, "linked-issues:2")
        self.fake(closing=[self.issue_node(repository="other/repo")], body="Refs: #41")
        self.assertEqual(self.eligibility().reason, "linked-issue-other-repository")

    def test_the_enqueue_recheck_reads_the_refs_line_again(self) -> None:
        gh = self.fake(closing=[], body="Refs: #42")
        gh.graphql["PolicyRefsIssue"] = refs_answer(self.issue_node(number=42))
        self.assertEqual(
            policy.recheck_lane_issue(REPO, 7, issue=41), "closing-issue-changed:41>42"
        )
        self.fake(closing=[], body="<!-- Refs: #41 -->")
        self.assertEqual(
            policy.recheck_lane_issue(REPO, 7, issue=41), "linked-issues:0"
        )

    def test_the_worker_tier_reads_the_trust_hold_and_claim_from_the_refs_issue(
        self,
    ) -> None:
        def refs_issue(label: str) -> dict[str, Any]:
            return {
                "number": ISSUE,
                "lastEditedAt": None,
                "author": user(OPERATOR),
                "repository": {"nameWithOwner": REPO},
                "labels": {"totalCount": 1, "nodes": [{"name": label}]},
            }

        gh = eligibility_fake(self, issues=[], pr={"body": f"Refs: #{ISSUE}"})
        gh.graphql["PolicyRefsIssue"] = refs_answer(
            refs_issue("work-class: structural")
        )
        timeline = gh.rest[f"repos/{REPO}/issues/{ISSUE}/timeline?per_page=100"]
        timeline[0]["label"]["name"] = "work-class: structural"
        timeline[0]["actor"] = {"login": "agent-lanes[bot]", "type": "Bot"}
        result = eligibility()
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(result.issue, ISSUE)
        gh.graphql["PolicyRefsIssue"] = refs_answer(refs_issue("provenance: untrusted"))
        self.assertEqual(eligibility().reason, "untrusted-provenance")

    def test_an_unclaimed_refs_issue_is_refused_claim_missing(self) -> None:
        gh = eligibility_fake(self, issues=[], pr={"body": f"Refs: #{ISSUE}"})
        gh.graphql["PolicyRefsIssue"] = refs_answer(
            {
                "number": ISSUE,
                "lastEditedAt": None,
                "author": user(OPERATOR),
                "repository": {"nameWithOwner": REPO},
                "labels": {
                    "totalCount": 1,
                    "nodes": [{"name": "work-class: mechanical"}],
                },
            }
        )
        gh.rest[f"repos/{REPO}/issues/{ISSUE}/comments?per_page=100"] = []
        self.assertEqual(eligibility().reason, "claim-missing")


OWNER_LOGIN = "kyle-sexton"
OWNER_ID = 153232337
ADOPT_NOW = datetime(2026, 10, 12, 12, tzinfo=UTC)
IDLE = "2026-10-11T11:00:00Z"
FRESH = "2026-10-11T13:00:00Z"
NOW_ISH = "2026-10-11T14:00:00Z"
REMOVED = "2026-10-11T13:30:00Z"
SEEN = "2026-10-11T12:50:00Z"
HEAD = "c" * 40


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


class AdoptIdleOwnerPullRequests(unittest.TestCase):
    """Owner decision Q22: a ready, unheld pull request the owner account
    opened, idle `adoption.idle-hours` by its trusted activity and its head
    commit, is adopted by the pr-merge lane."""

    ISSUE = LaneEligibility.ISSUE
    TIMELINE = LaneEligibility.TIMELINE
    FILES = LaneEligibility.FILES
    COMMENTS = LaneEligibility.COMMENTS
    COMMIT = f"repos/{REPO}/commits/{HEAD}"
    SUITES = f"repos/{REPO}/commits/{HEAD}/check-suites?app_id=15368&per_page=100"
    PR_TIMELINE = f"repos/{REPO}/issues/7/timeline?per_page=100"
    issue_node = LaneEligibility.issue_node
    fake_lane = LaneEligibility.fake

    def refusal(self, pr: dict[str, Any] | None = None, **kwargs: Any) -> Any:
        args: dict[str, Any] = {
            "idle_hours": 24,
            "owner_ids": (OWNER_ID,),
            "human_gated": "needs-human",
            "now": ADOPT_NOW,
        }
        args.update(kwargs)
        committed = args.pop("committed", IDLE)
        activity = args.pop("activity", IDLE)
        return policy.adoption_refusal(
            owner_pr() if pr is None else pr,
            lambda: committed,
            activity=lambda: activity,
            **args,
        )

    def test_an_idle_ready_unheld_owner_pr_is_adopted(self) -> None:
        self.assertIsNone(self.refusal())

    def test_idle_exactly_the_configured_hours_is_adopted(self) -> None:
        at = "2026-10-11T12:00:00Z"
        self.assertIsNone(self.refusal(activity=at, committed=at))

    def test_a_draft_is_not_adopted(self) -> None:
        self.assertEqual(self.refusal(owner_pr(draft=True)), "draft")
        self.assertEqual(self.refusal(owner_pr(draft=None)), "draft")

    def test_another_account_is_not_adopted(self) -> None:
        for user in (
            {"login": "someone", "id": 1, "type": "User"},
            {"login": OWNER_LOGIN, "type": "User"},
            {"login": "agent-lanes[bot]", "id": 2, "type": "Bot"},
        ):
            with self.subTest(user=user):
                self.assertEqual(self.refusal(owner_pr(user=user)), "author-not-owner")

    def test_the_owner_login_with_another_id_is_not_adopted(self) -> None:
        for login in (OWNER_LOGIN, OWNER_LOGIN.upper()):
            with self.subTest(login=login):
                spoof = {
                    "login": login,
                    "id": OWNER_ID + 1,
                    "type": "User",
                }
                self.assertEqual(self.refusal(owner_pr(user=spoof)), "author-not-owner")

    def test_a_listed_app_is_adopted_with_no_idle_wait(self) -> None:
        app = {"login": "melodic-release[bot]", "id": 337859524, "type": "Bot"}
        fresh = owner_pr(user=app)
        self.assertIsNone(
            self.refusal(
                fresh,
                committed=FRESH,
                activity=FRESH,
                owner_ids=(OWNER_ID, 337859524),
            )
        )
        self.assertEqual(
            self.refusal(fresh, committed=FRESH, activity=FRESH), "author-not-owner"
        )
        org = {"login": OWNER_LOGIN, "id": OWNER_ID, "type": "Organization"}
        self.assertEqual(self.refusal(owner_pr(user=org)), "author-not-owner")

    def test_recent_trusted_activity_is_not_adopted(self) -> None:
        self.assertEqual(self.refusal(activity=FRESH), "updated-fresh")

    def test_the_raw_update_time_decides_nothing(self) -> None:
        self.assertIsNone(self.refusal(owner_pr(updated_at=FRESH)))

    def test_a_recent_head_commit_is_not_adopted(self) -> None:
        self.assertEqual(self.refusal(committed=FRESH), "head-fresh")

    def test_an_unreadable_time_is_not_idle(self) -> None:
        for bad in (None, "", "yesterday", "2026-10-10T00:00:00"):
            with self.subTest(bad=bad):
                self.assertEqual(self.refusal(activity=bad), "updated-fresh")
                self.assertEqual(self.refusal(committed=bad), "head-fresh")

        def unreadable() -> str:
            raise policy.PolicyReadError("502")

        for committed, activity, refused in (
            (unreadable, lambda: IDLE, "head-fresh"),
            (lambda: IDLE, unreadable, "updated-fresh"),
        ):
            with self.subTest(refused=refused):
                self.assertEqual(
                    policy.adoption_refusal(
                        owner_pr(),
                        committed,
                        activity=activity,
                        idle_hours=24,
                        owner_ids=(OWNER_ID,),
                        human_gated="needs-human",
                        now=ADOPT_NOW,
                    ),
                    refused,
                )

    def test_the_owner_ids_come_from_the_caller(self) -> None:
        other = {"login": "other", "id": 77, "type": "User"}
        self.assertIsNone(self.refusal(owner_pr(user=other), owner_ids=(5, 77)))
        self.assertEqual(self.refusal(owner_ids=(77,)), "author-not-owner")
        self.assertEqual(self.refusal(owner_ids=()), "author-not-owner")

    def test_the_head_commit_is_not_read_for_a_pr_refused_earlier(self) -> None:
        def unread() -> str:
            raise AssertionError("head commit read")

        for pr, activity in (
            (owner_pr(draft=True), IDLE),
            (owner_pr(user={"login": "x", "id": 1, "type": "User"}), IDLE),
            (owner_pr(), FRESH),
            (owner_pr(labels=[{"name": "do-not-merge"}]), IDLE),
        ):
            with self.subTest(pr=pr):
                self.assertIsNotNone(
                    policy.adoption_refusal(
                        pr,
                        unread,
                        activity=lambda at=activity: at,
                        idle_hours=24,
                        owner_ids=(OWNER_ID,),
                        human_gated="needs-human",
                        now=ADOPT_NOW,
                    )
                )

    def test_the_do_not_merge_label_holds(self) -> None:
        pr = owner_pr(labels=[{"name": "Do-Not-Merge"}])
        self.assertEqual(self.refusal(pr), "hold-label:do-not-merge")

    def test_the_pr_verify_failed_label_holds(self) -> None:
        pr = owner_pr(labels=[{"name": "pr-verify-failed"}])
        self.assertEqual(self.refusal(pr), "hold-label:pr-verify-failed")

    def test_a_binding_hold_label_holds_and_an_unread_binding_adopts_none(
        self,
    ) -> None:
        pr = owner_pr(labels=[{"name": "On Hold"}])
        self.assertIsNone(self.refusal(pr))
        holds = policy.merge_hold_labels(["on hold"])
        self.assertEqual(self.refusal(pr, hold_labels=holds), "hold-label:on hold")
        self.assertEqual(self.refusal(hold_labels=None), "merge-hold-labels-unresolved")

    def test_the_resolved_human_gated_label_holds(self) -> None:
        pr = owner_pr(labels=[{"name": "awaiting-owner"}])
        self.assertEqual(
            self.refusal(pr, human_gated="awaiting-owner"),
            "hold-label:awaiting-owner",
        )
        pr = owner_pr(labels=[{"name": "needs-human"}])
        self.assertIsNone(self.refusal(pr, human_gated="awaiting-owner"))
        self.assertEqual(self.refusal(pr), "hold-label:needs-human")

    def test_an_unresolved_human_gated_label_is_not_adopted(self) -> None:
        self.assertEqual(self.refusal(human_gated=None), "human-gated-label-unresolved")

    def test_body_hold_text_is_no_refusal_but_the_label_is(self) -> None:
        for body in (
            "Closes #41\n\nHold: waiting on the owner",
            "  hold: x",
            "Do not merge",
        ):
            with self.subTest(body=body):
                self.assertIsNone(self.refusal(owner_pr(body=body)))
                pr = owner_pr(body=body, labels=[{"name": "do-not-merge"}])
                self.assertEqual(self.refusal(pr), "hold-label:do-not-merge")

    def test_a_fresh_update_keeps_adoption_while_the_lane_entry_is_queued(self) -> None:
        self.assertIsNone(self.refusal(activity=FRESH, queued_at_head=lambda: True))
        self.assertEqual(
            self.refusal(activity=FRESH, queued_at_head=lambda: False),
            "updated-fresh",
        )
        self.assertEqual(self.refusal(activity=FRESH), "updated-fresh")

    def test_a_queued_entry_still_needs_an_idle_head_commit(self) -> None:
        self.assertEqual(
            self.refusal(activity=FRESH, committed=FRESH, queued_at_head=lambda: True),
            "head-fresh",
        )

    def test_a_queued_entry_still_answers_to_every_hold(self) -> None:
        for pr, refused in (
            (owner_pr(labels=[{"name": "do-not-merge"}]), "hold-label:do-not-merge"),
            (owner_pr(labels=[{"name": "needs-human"}]), "hold-label:needs-human"),
            (owner_pr(draft=True), "draft"),
        ):
            with self.subTest(refused=refused):
                self.assertEqual(
                    self.refusal(pr, activity=FRESH, queued_at_head=lambda: True),
                    refused,
                )

    def test_the_queue_is_not_read_for_an_idle_update(self) -> None:
        def unread() -> bool:
            raise AssertionError("queue read")

        self.assertIsNone(self.refusal(queued_at_head=unread))

    def test_the_lane_entry_is_its_own_at_the_current_head(self) -> None:
        cases = (
            ("queued and pinned at the head", [7], HEAD, True),
            ("no entry of the identity", [8], HEAD, False),
            ("pinned at another head", [7], "d" * 40, False),
            ("no pin, or an edited one", [7], None, False),
        )
        for label, queued, pinned, expected in cases:
            with self.subTest(label):
                with (
                    mock.patch.object(
                        babysit_postmerge, "identity_queue", return_value=(queued, 0)
                    ) as queue,
                    mock.patch.object(
                        babysit_postmerge, "read_pin", return_value=pinned
                    ) as read,
                ):
                    self.assertIs(
                        policy.lane_queued_at_head(REPO, 7, "trunk", IDENTITY, HEAD),
                        expected,
                    )
                    queue.assert_called_once_with(REPO, "trunk", IDENTITY)
                    if queued == [7]:
                        read.assert_called_once_with(REPO, 7, IDENTITY, alone=True)

    def test_a_comment_after_the_pin_ends_the_queued_excuse(self) -> None:
        pin = {
            "author": bot("agent-lanes"),
            "body": babysit_postmerge.pin_comment(HEAD),
            "createdAt": "2026-10-11T13:00:00Z",
            "lastEditedAt": None,
        }
        wait = {
            "author": user(OWNER_LOGIN),
            "body": "Please wait on this one",
            "createdAt": "2026-10-11T14:00:00Z",
            "lastEditedAt": None,
        }
        for comments, reviews, expected in (
            ([pin], [], None),
            ([pin, wait], [], "updated-fresh"),
            (
                [pin],
                [{"author": user(OWNER_LOGIN), "submittedAt": "2026-10-11T14:00:00Z"}],
                "updated-fresh",
            ),
            ([pin], None, "updated-fresh"),
        ):
            with self.subTest(comments=len(comments), reviews=reviews):
                answer = {
                    "data": {
                        "repository": {
                            "pullRequest": {
                                "comments": {
                                    "pageInfo": {
                                        "hasNextPage": False,
                                        "endCursor": None,
                                    },
                                    "nodes": comments,
                                },
                                "reviews": {"nodes": reviews},
                            }
                        }
                    }
                }
                with (
                    mock.patch.object(
                        babysit_postmerge, "identity_queue", return_value=([7], 0)
                    ),
                    mock.patch.object(babysit_postmerge, "_read", return_value=answer),
                ):
                    self.assertEqual(
                        self.refusal(
                            activity=FRESH,
                            queued_at_head=lambda: policy.lane_queued_at_head(
                                REPO, 7, "trunk", IDENTITY, HEAD
                            ),
                        ),
                        expected,
                    )

    def test_an_unreadable_queue_or_pin_is_not_queued(self) -> None:
        error = babysit_postmerge.PostMergeReadError("502")
        for target in ("identity_queue", "read_pin"):
            with self.subTest(target):
                with (
                    mock.patch.object(
                        babysit_postmerge, "identity_queue", return_value=([7], 0)
                    ),
                    mock.patch.object(babysit_postmerge, "read_pin", return_value=HEAD),
                    mock.patch.object(babysit_postmerge, target, side_effect=error),
                ):
                    self.assertFalse(
                        policy.lane_queued_at_head(REPO, 7, "trunk", IDENTITY, HEAD)
                    )
        self.assertFalse(policy.lane_queued_at_head(REPO, 7, "trunk", IDENTITY, ""))

    RECORDED = datetime(2026, 10, 11, 13, tzinfo=UTC)

    def reasons(self, head: str = HEAD, author: str = IDENTITY) -> dict[str, Any]:
        """A reasons comment recording a whole-review request at `head`."""
        record = policy.whole_review.record_line(head, self.RECORDED)
        return {
            "user": {"login": author, "type": "Bot" if author == IDENTITY else "User"},
            "created_at": "2026-10-11T12:59:00Z",
            "updated_at": "2026-10-11T13:00:00Z",
            "body": f"{policy.whole_review.RISK_MARKER}\nrisk **MED**\n\n{record}",
        }

    def toggled(
        self,
        comments: Any,
        reviews: Any = (),
        converted: Any = ("agent-lanes", RECORDED + timedelta(minutes=1)),
    ) -> Any:
        gh = GhFake().install(self)
        for kind, items in (
            ("issues/7/comments", comments),
            ("pulls/7/reviews", list(reviews)),
            ("pulls/7/comments", []),
        ):
            gh.rest[f"repos/{REPO}/{kind}?per_page=100"] = items
        answer = (
            {"side_effect": converted}
            if isinstance(converted, Exception)
            else {"return_value": converted}
        )
        with mock.patch.object(policy.whole_review, "_converter", **answer) as read:
            refusal = self.refusal(
                activity=FRESH,
                toggled_at_head=lambda: policy.lane_toggled_at_head(
                    REPO, 7, IDENTITY, HEAD, "PR_7"
                ),
            )
        if read.called:
            read.assert_called_once_with("PR_7")
        return refusal

    def test_the_lanes_recorded_toggle_at_the_head_keeps_adoption(self) -> None:
        review = {"user": {"login": "claude[bot]", "type": "Bot"}}
        review["submitted_at"] = "2026-10-11T14:00:00Z"
        self.assertIsNone(self.toggled([self.reasons()], [review]))

    def test_only_the_lanes_record_at_this_head_excuses_a_fresh_update(self) -> None:
        wait = {
            "user": {"login": OWNER_LOGIN, "type": "User"},
            "created_at": "2026-10-11T14:00:00Z",
            "updated_at": "2026-10-11T14:00:00Z",
            "body": "Please wait on this one",
        }
        for label, comments in (
            ("a record at another head", [self.reasons("d" * 40)]),
            ("a record a person wrote", [self.reasons(author=OWNER_LOGIN)]),
            ("a person spoke after the record", [self.reasons(), wait]),
            ("no reasons comment", []),
            ("an unreadable discussion", 502),
        ):
            with self.subTest(label):
                self.assertEqual(self.toggled(comments), "updated-fresh")

    def test_a_record_with_no_lane_conversion_after_it_does_not_excuse(self) -> None:
        late = self.RECORDED + policy.whole_review.CONVERT_WINDOW + timedelta(minutes=1)
        for label, converted in (
            ("no conversion read", None),
            ("a conversion read that raised", RuntimeError("gh timed out")),
            ("a person's conversion", (OWNER_LOGIN, self.RECORDED)),
            ("the lane's conversion long after", ("agent-lanes", late)),
            (
                "the lane's conversion before the record",
                ("agent-lanes", self.RECORDED - timedelta(minutes=5)),
            ),
        ):
            with self.subTest(label):
                self.assertEqual(
                    self.toggled([self.reasons()], converted=converted),
                    "updated-fresh",
                )

    def test_without_a_record_only_the_comments_are_read(self) -> None:
        gh = GhFake().install(self)
        gh.rest[f"repos/{REPO}/issues/7/comments?per_page=100"] = [
            self.reasons("d" * 40)
        ]
        with mock.patch.object(policy.whole_review, "_converter") as read:
            self.assertFalse(
                policy.lane_toggled_at_head(REPO, 7, IDENTITY, HEAD, "PR_7")
            )
        read.assert_not_called()
        self.assertEqual(
            [c for c in gh.calls if "pulls/7" in " ".join(map(str, c))], []
        )

    def test_a_recorded_toggle_still_needs_an_idle_head_and_no_hold(self) -> None:
        pr = owner_pr(updated_at=FRESH)
        self.assertEqual(
            self.refusal(pr, committed=FRESH, toggled_at_head=lambda: True),
            "head-fresh",
        )
        for held, refused in (
            (owner_pr(labels=[{"name": "do-not-merge"}]), "hold-label:do-not-merge"),
            (owner_pr(draft=True), "draft"),
        ):
            with self.subTest(refused=refused):
                held["updated_at"] = FRESH
                self.assertEqual(
                    self.refusal(held, toggled_at_head=lambda: True), refused
                )

    def test_the_toggle_is_not_read_for_an_idle_update_or_a_queued_entry(self) -> None:
        def unread() -> bool:
            raise AssertionError("toggle read")

        self.assertIsNone(self.refusal(toggled_at_head=unread))
        self.assertIsNone(
            self.refusal(
                owner_pr(updated_at=FRESH),
                queued_at_head=lambda: True,
                toggled_at_head=unread,
            )
        )

    def test_no_idle_hours_adopts_nothing(self) -> None:
        self.assertEqual(self.refusal(idle_hours=None), "idle-hours-invalid")

    def test_idle_hours_come_from_the_caller(self) -> None:
        self.assertEqual(self.refusal(idle_hours=26), "updated-fresh")
        self.assertIsNone(self.refusal(activity=FRESH, committed=FRESH, idle_hours=1))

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

    def idle_activity(self, gh: GhFake, timeline: Any = (), pushed: str = IDLE) -> None:
        """The owner pull request's timeline and its head's check suites."""
        gh.rest[self.PR_TIMELINE] = list(timeline) if timeline != 502 else 502
        gh.rest[self.SUITES] = {
            "total_count": 1,
            "check_suites": [{"head_branch": "feat/x", "created_at": pushed}],
        }

    def test_an_adopted_owner_pr_is_eligible_and_says_why(self) -> None:
        self.owner_fake()
        result = self.eligibility(owner_pr())
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual((result.work_class, result.issue), ("C2", 41))
        self.assertEqual(result.adoption, "idle-owner:24h")

    def test_an_adopted_pr_with_no_issue_here_is_its_own_intent(self) -> None:
        committed = {"sha": HEAD, "commit": {"committer": {"date": IDLE}}}
        for closing, reason, issue in (
            ([], None, None),
            ([self.issue_node(repository="other/repo")], None, None),
            ([self.issue_node(), self.issue_node(number=42)], "linked-issues:2", None),
        ):
            with self.subTest(closing=closing):
                gh = self.fake_lane(author=user(OWNER_LOGIN), closing=closing)
                gh.rest[self.COMMIT] = committed
                self.idle_activity(gh)
                result = self.eligibility(owner_pr())
                self.assertEqual((result.reason, result.issue), (reason, issue))
        self.fake_lane(author=user(OWNER_LOGIN), closing=[])
        self.assertIsNone(policy.recheck_lane_issue(REPO, 7, issue=None))

    def test_an_adopted_pr_reads_a_refs_issue_as_a_closing_one(self) -> None:
        committed = {"sha": HEAD, "commit": {"committer": {"date": IDLE}}}
        for body, issue in (
            ("Refs: #41", 41),
            ("Refs: #41\nRefs: #42", None),
            ("Refs: other/repo#41", None),
        ):
            with self.subTest(body=body):
                gh = self.fake_lane(author=user(OWNER_LOGIN), closing=[], body=body)
                gh.graphql["PolicyRefsIssue"] = refs_answer(self.issue_node())
                gh.rest[self.COMMIT] = committed
                self.idle_activity(gh)
                result = self.eligibility(owner_pr(body=body))
                self.assertEqual((result.reason, result.issue), (None, issue))
                self.assertEqual(result.body_is_intent, True)
                self.assertIsNone(
                    policy.recheck_lane_issue(REPO, 7, issue=issue, holds=ISSUE_HOLDS)
                )

    def test_only_a_script_written_apps_body_is_its_intent(self) -> None:
        release = {
            "login": "melodic-release[bot]",
            "id": 337859524,
            "type": "Bot",
        }
        claude = {"login": "claude[bot]", "id": 209825114, "type": "Bot"}
        cursoragent = {"login": "cursoragent", "id": 199161495, "type": "User"}
        ids = (OWNER_ID, release["id"], claude["id"], cursoragent["id"])
        for author, reason in (
            (release, None),
            (claude, "linked-issues:0"),
            (cursoragent, "linked-issues:0"),
        ):
            with self.subTest(author=author["login"]):
                gh = self.fake_lane(author=user(author["login"]), closing=[])
                gh.rest[self.COMMIT] = {
                    "sha": HEAD,
                    "commit": {"committer": {"date": IDLE}},
                }
                self.idle_activity(gh)
                result = self.eligibility(
                    owner_pr(user=author),
                    adoption_owner_ids=ids,
                    spec_from_body_ids=(OWNER_ID, release["id"]),
                )
                self.assertEqual(result.reason, reason)
                self.assertEqual(result.body_is_intent, reason is None)
        self.fake_lane(author=user(OWNER_LOGIN), closing=[])
        self.assertIsNone(policy.recheck_lane_issue(REPO, 7, issue=None))

    def test_spec_from_body_apps_reads_the_setting(self) -> None:
        for text, expected in (
            (PIPELINE, ()),
            (PIPELINE + "adoption:\n  spec-from-body-apps: [5, 77]\n", (5, 77)),
            (PIPELINE + "adoption:\n  spec-from-body-apps: [5, x]\n", ()),
        ):
            with self.subTest(text=text):
                config_fake(self, text)
                config = policy.read_config_at(REPO, SHA)
                self.assertEqual(config.spec_from_body_apps, expected)

    def test_self_merging_apps_reads_the_setting(self) -> None:
        for text, expected in (
            (PIPELINE, ()),
            (PIPELINE + "adoption:\n  self-merging-apps: [5, 77]\n", (5, 77)),
            (PIPELINE + "adoption:\n  self-merging-apps: [5, x]\n", ()),
        ):
            with self.subTest(text=text):
                config_fake(self, text)
                config = policy.read_config_at(REPO, SHA)
                self.assertEqual(config.self_merging_apps, expected)

    def test_a_fresh_owner_pr_is_not_adopted(self) -> None:
        self.owner_fake(committed=FRESH)
        result = self.eligibility(owner_pr())
        self.assertFalse(result.eligible)
        self.assertEqual(result.reason, "not-adopted:head-fresh")
        self.assertIsNone(result.adoption)

    def test_a_fresh_owner_pr_queued_by_the_lane_stays_adopted(self) -> None:
        self.owner_fake()
        pr = owner_pr(created_at=FRESH)
        result = self.eligibility(pr, queued_at_head=lambda: True)
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(result.adoption, "idle-owner:24h")
        result = self.eligibility(pr, queued_at_head=lambda: False)
        self.assertEqual(result.reason, "not-adopted:updated-fresh")

    def test_a_fresh_owner_pr_the_lane_toggled_stays_adopted(self) -> None:
        self.owner_fake()
        pr = owner_pr(created_at=FRESH)
        result = self.eligibility(pr, toggled_at_head=lambda: True)
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(result.adoption, "idle-owner:24h")
        result = self.eligibility(pr, toggled_at_head=lambda: False)
        self.assertEqual(result.reason, "not-adopted:updated-fresh")

    OWNER = {"login": OWNER_LOGIN, "id": OWNER_ID, "type": "User"}
    STRANGER = {"login": "stranger", "id": 99, "type": "User"}
    LANE = {"login": "agent-lanes[bot]", "id": 2, "type": "Bot"}

    @staticmethod
    def commented(who: Any, at: str, edited: str | None = None) -> dict[str, Any]:
        """A REST timeline `commented` event."""
        return {
            "event": "commented",
            "actor": who,
            "user": who,
            "created_at": at,
            "updated_at": edited or at,
        }

    def activity(self, *timeline: Any, ids: Any = (OWNER_ID,), **pr: Any) -> Any:
        return policy._time(
            policy.trusted_activity(owner_pr(**pr), list(timeline), ids)
        )

    def test_hourly_untrusted_comments_leave_an_owner_pr_idle(self) -> None:
        hourly = [
            self.commented(self.STRANGER, (ADOPT_NOW - timedelta(hours=h)).isoformat())
            for h in range(1, 49)
        ]
        pin = self.commented(self.LANE, NOW_ISH)
        pin["body"] = babysit_postmerge.pin_comment(HEAD)
        self.owner_fake(timeline=[*hourly, pin])
        result = self.eligibility(owner_pr(updated_at=NOW_ISH))
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(result.adoption, "idle-owner:24h")

    def test_a_trusted_actors_fresh_activity_is_not_adopted(self) -> None:
        claude = {"login": "claude[bot]", "id": 209825114, "type": "Bot"}
        for event, ids in (
            (self.commented(self.OWNER, FRESH), (OWNER_ID,)),
            (self.commented(self.OWNER, IDLE, edited=FRESH), (OWNER_ID,)),
            (
                {"event": "reviewed", "user": claude, "submitted_at": FRESH},
                (OWNER_ID, claude["id"]),
            ),
            (
                {"event": "labeled", "actor": self.OWNER, "created_at": FRESH},
                (OWNER_ID,),
            ),
        ):
            with self.subTest(event=event["event"]):
                self.owner_fake(timeline=[event])
                result = self.eligibility(owner_pr(), adoption_owner_ids=ids)
                self.assertEqual(result.reason, "not-adopted:updated-fresh")

    BLOCKERS = ("OWNER", "MEMBER", "COLLABORATOR")
    DRIVE_BY = ("NONE", "CONTRIBUTOR", "FIRST_TIME_CONTRIBUTOR", "FIRST_TIMER", None)

    @staticmethod
    def tag(association: str | None) -> dict[str, Any]:
        return {} if association is None else {"author_association": association}

    def holds(self, association: str | None) -> list[dict[str, Any]]:
        """A stranger's changes-requested review, written with `association`."""
        return [
            {
                "event": "reviewed",
                "user": self.STRANGER,
                "state": "changes_requested",
                "body": "",
                "submitted_at": FRESH,
                **self.tag(association),
            }
        ]

    def hold_phrases(self, association: str | None) -> list[dict[str, Any]]:
        """A stranger's hold-phrase comment, review and inline comment, each
        written with `association`."""
        tag = self.tag(association)
        events: list[dict[str, Any]] = []
        for body in ("do not merge, this leaks X", "Don't merge yet", "Hold: see #1"):
            comment = {**self.commented(self.STRANGER, FRESH), "body": body, **tag}
            thread = {
                "event": "line-commented",
                "comments": [
                    {"user": self.STRANGER, "created_at": FRESH, "body": body, **tag}
                ],
            }
            events += [comment, {**comment, "event": "reviewed"}, thread]
        return events

    def test_a_members_untrusted_hold_is_not_adopted(self) -> None:
        for association in self.BLOCKERS:
            for event in self.holds(association):
                with self.subTest(association=association, event=event):
                    self.owner_fake(timeline=[event])
                    result = self.eligibility(owner_pr())
                    self.assertEqual(result.reason, "not-adopted:updated-fresh")

    def test_a_members_hold_phrase_leaves_an_owner_pr_idle(self) -> None:
        for association in self.BLOCKERS:
            for event in self.hold_phrases(association):
                with self.subTest(association=association, event=event):
                    self.owner_fake(timeline=[event])
                    result = self.eligibility(owner_pr())
                    self.assertTrue(result.eligible, result.reason)
                    self.assertEqual(result.adoption, "idle-owner:24h")
                    labeled = owner_pr(labels=[{"name": "do-not-merge"}])
                    self.assertEqual(
                        self.eligibility(labeled).reason,
                        "not-adopted:hold-label:do-not-merge",
                    )

    def test_a_drive_by_accounts_hold_leaves_an_owner_pr_idle(self) -> None:
        for association in self.DRIVE_BY:
            for event in [*self.holds(association), *self.hold_phrases(association)]:
                with self.subTest(association=association, event=event):
                    self.owner_fake(timeline=[event])
                    result = self.eligibility(owner_pr())
                    self.assertTrue(result.eligible, result.reason)
                    self.assertEqual(result.adoption, "idle-owner:24h")

    def test_other_untrusted_activity_leaves_an_owner_pr_idle(self) -> None:
        comment = self.commented(self.STRANGER, FRESH)
        comment["body"] = "Looks fine; the do-not-merge label is gone."
        comment["author_association"] = "MEMBER"
        bot = {"login": "github-actions[bot]", "id": 41898282, "type": "Bot"}
        quoted = self.commented(bot, FRESH)
        quoted["body"] = 'a collaborator comments "do not merge, this leaks X"'
        quoted["author_association"] = "COLLABORATOR"
        for event in (
            comment,
            quoted,
            {
                "event": "reviewed",
                "user": self.STRANGER,
                "state": "commented",
                "body": "a nit",
                "submitted_at": FRESH,
                "author_association": "MEMBER",
            },
            {
                "event": "reviewed",
                "user": self.STRANGER,
                "state": "approved",
                "body": "",
                "submitted_at": FRESH,
                "author_association": "MEMBER",
            },
            {"event": "labeled", "actor": self.STRANGER, "created_at": FRESH},
        ):
            with self.subTest(event=event["event"], body=event.get("body")):
                self.owner_fake(timeline=[event])
                result = self.eligibility(owner_pr())
                self.assertTrue(result.eligible, result.reason)
                self.assertEqual(result.adoption, "idle-owner:24h")

    def test_an_unreadable_timeline_or_actor_is_not_idle(self) -> None:
        for timeline in (
            502,
            [self.commented(None, IDLE)],
            [self.commented({"login": OWNER_LOGIN, "type": "User"}, IDLE)],
            [{"event": "commented", "actor": self.OWNER}],
            [{"event": "labeled", "actor": self.OWNER, "created_at": "yesterday"}],
        ):
            with self.subTest(timeline=timeline):
                self.owner_fake(timeline=timeline)
                result = self.eligibility(owner_pr())
                self.assertEqual(result.reason, "not-adopted:updated-fresh")

    def test_a_fresh_push_of_an_old_commit_is_not_adopted(self) -> None:
        self.owner_fake(pushed=FRESH)
        result = self.eligibility(owner_pr())
        self.assertEqual(result.reason, "not-adopted:updated-fresh")
        self.owner_fake().rest[self.SUITES] = 502
        result = self.eligibility(owner_pr())
        self.assertEqual(result.reason, "not-adopted:updated-fresh")

    def test_trusted_activity_reads_each_events_actor_and_time(self) -> None:
        idle, fresh = policy._time(IDLE), policy._time(FRESH)
        thread = {
            "event": "line-commented",
            "comments": [{"user": self.OWNER, "created_at": IDLE, "updated_at": FRESH}],
        }
        stranger_thread = {
            "event": "line-commented",
            "comments": [{"user": self.STRANGER, "created_at": FRESH}],
        }
        mention = {"event": "mentioned", "actor": self.OWNER, "created_at": FRESH}
        commit = {"event": "committed", "committer": {"date": FRESH}}
        for label, args, kwargs, expected in (
            ("opening", (), {"created_at": FRESH}, fresh),
            ("no activity", (), {}, idle),
            ("inline thread", (thread,), {}, fresh),
            ("stranger's inline thread", (stranger_thread,), {}, idle),
            ("mention", (mention,), {}, idle),
            ("commit", (commit,), {}, idle),
            ("stranger", (self.commented(self.STRANGER, FRESH),), {}, idle),
            ("owner", (self.commented(self.OWNER, FRESH),), {}, fresh),
        ):
            with self.subTest(label):
                self.assertEqual(self.activity(*args, **kwargs), expected)
        with self.assertRaises(policy.PolicyReadError):
            self.activity(created_at=None)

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
            "quiet_since": lambda when: True,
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

        def unreadable(when: Any) -> bool:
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
        import babysit_merge  # noqa: PLC0415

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
            mock.patch.object(policy, "_paginated", return_value=commits),
            mock.patch.object(policy, "_get", side_effect=get),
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
                mock.patch.object(policy, "_paginated", return_value=[commit]),
                mock.patch.object(
                    policy, "_get", return_value=(200, {"files": files[commit["sha"]]})
                ),
            ):
                self.assertEqual(
                    policy.foreign_paths(REPO, owner_pr(), changed), frozenset(expected)
                )

    def test_some_paths_are_never_the_authors_own(self) -> None:
        changed = frozenset(
            {
                ".github/workflows/factory-pr-pipeline.yml",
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
            ".github/workflows/factory-pr-pipeline.yml",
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
                mock.patch.object(policy, "foreign_paths", return_value=frozenset()),
            ):
                self.assertEqual(
                    policy.own_paths(
                        REPO, owner_pr(user=user), changed, floor=REPO_FLOOR
                    ),
                    own,
                )
        with mock.patch.object(policy, "foreign_paths", return_value=None):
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
        with mock.patch.object(policy, "foreign_paths", return_value=frozenset()):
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
            policy, "_paginated", side_effect=policy.PolicyReadError("502")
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
    LANES = {"login": "melodic-automation-lanes[bot]", "id": 337595936, "type": "Bot"}

    def reviewed(
        self, user=None, others=frozenset(), humans=(OWNER_ID,), verified=True
    ):
        pr = owner_pr() if user is None else owner_pr(user=user)
        with mock.patch.object(policy, "foreign_paths", return_value=others):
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
        with mock.patch.object(policy, "foreign_paths", return_value=frozenset()):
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


class LaneEnabledSince(unittest.TestCase):
    """Authority pr-merge reads its own enabled run (plan Design "Lane mode")."""

    HISTORY = EnabledSince.HISTORY
    commit = EnabledSince.commit
    fake = EnabledSince.fake

    def test_authority_pr_merge_reads_its_own_enabled_since(self) -> None:
        older, oldest = "b" * 40, "c" * 40
        self.fake(
            [
                self.commit(SHA, "2026-10-12T00:00:00Z"),
                self.commit(older, "2026-10-11T00:00:00Z"),
                self.commit(oldest, "2026-10-01T00:00:00Z"),
            ],
            {SHA: LANE_PIPELINE, older: LANE_PIPELINE, oldest: PIPELINE},
        )
        expected = policy.datetime.fromisoformat("2026-10-11T00:00:00Z")
        self.assertEqual(policy.enabled_since(REPO, SHA, "pr-merge"), expected)
        self.assertEqual(policy.enabled_since(REPO, SHA), expected)
        with self.assertRaises(policy.PolicyReadError):
            policy.enabled_since(REPO, SHA, "local-babysit")

    def test_pr_merge_without_an_identity_does_not_enable(self) -> None:
        inert = "merge:\n  rung: C2\n  authority: pr-merge\n"
        self.fake([self.commit(SHA, "2026-10-12T00:00:00Z")], {SHA: inert})
        with self.assertRaises(policy.PolicyReadError):
            policy.enabled_since(REPO, SHA, "pr-merge")


class LaneAssess(unittest.TestCase):
    """`assess(authority="pr-merge")`: the lane's own authority, floor,
    eligibility, and no local promotion read (D16)."""

    fake = Assess.fake
    assess = Assess.assess

    def readable(self) -> GhFake:
        gh = Assess.readable(self)
        gh.rest[f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={SHA}"] = file_payload(
            LANE_PIPELINE
        )
        return gh

    def lane_clear(self) -> mock.Mock:
        stack = contextlib.ExitStack()
        self.addCleanup(stack.close)
        stack.enter_context(
            mock.patch.object(
                policy, "in_flight", return_value=policy.InFlight(True, None)
            )
        )
        lane = stack.enter_context(
            mock.patch.object(
                policy,
                "lane_eligibility",
                return_value=policy.Eligibility(True, None, "C2"),
            )
        )
        stack.enter_context(
            mock.patch.object(policy, "eligibility", side_effect=AssertionError)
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

    def test_adoption_settings_reach_the_lane_and_the_report(self) -> None:
        gh = self.unreadable_variables()
        gh.rest[f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={SHA}"] = file_payload(
            LANE_PIPELINE + "adoption:\n  idle-hours: 48\n"
        )
        policy._TRUSTED_IDS.clear()
        gh.rest[f"repos/{REPO}/contents/{policy.TRUSTED_ACTORS_PATH}?ref={SHA}"] = (
            file_payload(
                json.dumps(
                    {
                        "version": 1,
                        "actors": [
                            {"id": 5, "login": "a", "kind": "human"},
                            {"id": 77, "login": "b[bot]", "kind": "bot"},
                            {"id": 9, "login": IDENTITY, "kind": "bot"},
                            {"id": 49699333, "login": "dependabot[bot]", "kind": "bot"},
                        ],
                    }
                )
            )
        )
        lane = self.lane_clear()
        lane.return_value = policy.Eligibility(
            True, None, "C2", 41, adoption="idle-owner:24h"
        )
        result = self.lane_assess(
            post_merge=lambda floor, who: gate(), human_gated="awaiting-owner"
        )
        self.assertIsNone(result.reason)
        kwargs = lane.call_args.kwargs
        self.assertEqual(kwargs["human_gated"], "awaiting-owner")
        with mock.patch.object(
            policy, "lane_queued_at_head", return_value=True
        ) as queued:
            self.assertTrue(kwargs["queued_at_head"]())
        queued.assert_called_once_with(REPO, 1, "trunk", IDENTITY, "e" * 40)
        with mock.patch.object(
            policy, "lane_toggled_at_head", return_value=True
        ) as toggled:
            self.assertTrue(kwargs["toggled_at_head"]())
        toggled.assert_called_once_with(REPO, 1, IDENTITY, "e" * 40, "PR_1")
        self.assertEqual(kwargs["adoption_idle_hours"], 48)
        self.assertEqual(kwargs["adoption_owner_ids"], (5, 77))
        self.assertEqual(kwargs["spec_from_body_ids"], (5,))
        self.assertEqual(kwargs["adoption_human_ids"], (5,))
        with mock.patch.object(policy, "ejected_enqueue", return_value=None) as read:
            self.assertIsNone(kwargs["ejected_enqueue"]())
        read.assert_called_once_with(REPO, 1)
        self.assertEqual(result.details["eligibility"]["adoption"], "idle-owner:24h")

    def test_an_empty_workflow_cap_allows_the_configured_rung(self) -> None:
        gh = self.unreadable_variables()
        self.lane_clear()
        result = self.lane_assess(post_merge=lambda floor, who: gate())
        self.assertIsNone(result.reason)
        self.assertEqual(result.report()["rung"], "C2")
        self.assertEqual(
            result.report()["rungCap"], {"value": None, "reason": "no-cap"}
        )
        self.assertFalse(any("actions/" in " ".join(c) for c in gh.calls))

    def test_a_workflow_cap_below_the_rung_refuses(self) -> None:
        for cap in ("off", None, "C9", " C2"):
            with self.subTest(cap=cap):
                self.unreadable_variables()
                self.lane_clear()
                result = self.lane_assess(
                    post_merge=lambda floor, who: gate(), lane_rung_cap=cap
                )
                self.assertEqual(result.reason, "rung-off:rungCap")

    def test_a_workflow_cap_at_the_rung_allows_it(self) -> None:
        self.unreadable_variables()
        self.lane_clear()
        result = self.lane_assess(
            post_merge=lambda floor, who: gate(), lane_rung_cap="C3"
        )
        self.assertIsNone(result.reason)

    def test_local_babysit_reads_the_cap_from_the_variables(self) -> None:
        gh = Assess.readable(self)
        gh.rest[f"repos/{REPO}/actions/variables/CLAUDE_LANES_MERGE_RUNG_CAP"] = {
            "value": "off"
        }
        Assess.all_clear(self)
        result = self.assess(
            post_merge=lambda floor, who: gate(),
            promotion=lambda s: PROMOTED,
            lane_rung_cap="",
        )
        self.assertEqual(result.reason, "rung-off:rungCap")

    def test_the_lane_takes_the_kill_switch_from_the_workflow(self) -> None:
        gh = self.readable()
        gh.rest[f"repos/{REPO}/actions/variables?per_page=1"] = 403
        gh.rest[f"repos/{REPO}/actions/organization-variables?per_page=100"] = 403
        self.lane_clear()
        result = self.lane_assess(post_merge=lambda floor, who: gate())
        self.assertEqual(
            result.report()["killSwitch"], {"proceed": True, "reason": "proceed"}
        )
        self.assertFalse(str(result.reason).startswith("kill-switch:"))
        read = " ".join(" ".join(c) for c in gh.calls)
        self.assertNotIn("organization-variables", read)
        self.assertNotIn("FACTORY_LANES_REPO_ENABLED", read)

    def test_the_lane_refuses_without_the_workflow_kill_switch(self) -> None:
        for value, reason in (
            (None, "kill-switch:lane-value-missing"),
            ("", "kill-switch:lane-value-missing"),
            ("true", "kill-switch:lane-value-not-proceed"),
            ("Proceed", "kill-switch:lane-value-not-proceed"),
            (" proceed", "kill-switch:lane-value-not-proceed"),
        ):
            with self.subTest(value=value):
                self.readable()
                never = mock.Mock(side_effect=AssertionError("must not run"))
                result = self.lane_assess(post_merge=never, lane_kill_switch=value)
                self.assertEqual(result.reason, reason)
                self.assertIs(result.enabled, False)

    def test_local_babysit_ignores_a_passed_kill_switch_value(self) -> None:
        gh = Assess.readable(self)
        gh.rest[f"repos/{REPO}/actions/variables/FACTORY_LANES_REPO_ENABLED"] = {
            "value": "false"
        }
        result = self.assess(
            post_merge=mock.Mock(side_effect=AssertionError),
            lane_kill_switch="proceed",
        )
        self.assertEqual(result.reason, "kill-switch:repo-switch-not-true")

    def test_the_lane_counts_only_its_own_merges_in_flight(self) -> None:
        self.readable()
        self.lane_clear()
        self.lane_assess(post_merge=lambda floor, who: gate())
        self.assertIs(policy.in_flight.call_args.kwargs["lane_merges_only"], True)

    def test_local_babysit_counts_every_auto_merge_in_flight(self) -> None:
        Assess.readable(self)
        Assess.all_clear(self)
        self.assess(post_merge=lambda floor, who: gate(), promotion=lambda s: PROMOTED)
        self.assertIs(policy.in_flight.call_args.kwargs["lane_merges_only"], False)

    def test_the_lane_permits_without_a_promotion_read(self) -> None:
        self.readable()
        lane = self.lane_clear()
        result = self.lane_assess(
            post_merge=lambda floor, who: gate(),
            promotion=mock.Mock(side_effect=AssertionError("no local promotion")),
        )
        self.assertIsNone(result.reason)
        self.assertIs(result.promoted, True)
        self.assertIs(result.report()["reportOnly"], True)
        self.assertEqual(
            lane.call_args.kwargs["denied_paths"],
            (".github/**", "docs/conventions/pr-pipeline.yaml"),
        )

    def test_the_lane_refuses_when_the_verdict_is_not_required(self) -> None:
        key = "  require-verifier-verdict: true\n"
        for value in ("", key.replace("true", "false")):
            with self.subTest(value=value):
                gh = self.readable()
                path = f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={SHA}"
                gh.rest[path] = file_payload(LANE_PIPELINE.replace(key, value))
                self.lane_clear()
                result = self.lane_assess(post_merge=lambda floor, who: gate())
                self.assertEqual(result.reason, "verifier-verdict-not-required")
                self.assertEqual(
                    result.inputs["own_refusal"], "verifier-verdict-not-required"
                )

    def test_authority_pr_merge_reads_its_own_enabled_since(self) -> None:
        self.readable()
        self.lane_clear()
        seen: list[Any] = []
        self.lane_assess(post_merge=lambda floor, who: seen.append(floor) or gate())
        self.assertEqual(seen, [policy.datetime.fromisoformat(ENABLED_AT)])

    def test_the_lane_refuses_a_local_babysit_config(self) -> None:
        gh = self.readable()
        gh.rest[f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={SHA}"] = file_payload(
            PIPELINE
        )
        self.assertEqual(self.lane_assess().reason, "authority-unconfigured")

    def test_local_babysit_refuses_a_pr_merge_config(self) -> None:
        self.readable()
        self.assertEqual(self.assess().reason, "authority-unconfigured")


MAIN_SHA = "c" * 40
CONFIG_SHA = "d" * 40
NEWEST_CONFIG = (
    f"repos/{REPO}/commits?sha={SHA}"
    "&path=docs%2Fconventions%2Fpr-pipeline.yaml&per_page=1"
)


class TheInFlightCapIsTheDefaultBranchHeads(unittest.TestCase):
    """`merge.max-in-flight` caps the one merge queue, so every candidate of
    a run reads it at the default branch head, not at its own base; a failed
    head read refuses, since the head's config tightens every other setting
    (`TheStricterOfBaseAndMainGoverns`), and is never shared."""

    readable = LaneAssess.readable
    fake = Assess.fake
    assess = Assess.assess
    lane_assess = LaneAssess.lane_assess
    lane_clear = LaneAssess.lane_clear
    HEAD_CONFIG = f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={MAIN_SHA}"

    def moved(self, head_config: Any) -> GhFake:
        """Main has moved past the base (whose config has no cap) to a head
        whose config read answers `head_config`."""
        gh = self.readable()
        gh.rest[f"repos/{REPO}/git/ref/heads/trunk"] = {"object": {"sha": MAIN_SHA}}
        gh.rest[self.HEAD_CONFIG] = head_config
        gh.rest[f"repos/{REPO}/contents/{TEAM_YAML}?ref={MAIN_SHA}"] = file_payload(
            SOURCE_CONTROL
        )
        return gh

    def cap(self) -> tuple[int, dict[str, Any]]:
        self.lane_clear()
        result = self.lane_assess(post_merge=lambda floor, who: gate())
        (call,) = policy.in_flight.call_args_list
        return call.kwargs["max_in_flight"], result.details["inFlight"]

    def test_the_heads_cap_governs_a_base_without_one(self) -> None:
        for base in (
            LANE_PIPELINE,
            LANE_PIPELINE.replace("merge:\n", "merge:\n  max-in-flight: 1\n"),
        ):
            with self.subTest(base=base):
                gh = self.moved(
                    file_payload(
                        LANE_PIPELINE.replace(
                            "merge:\n", "merge:\n  max-in-flight: 5\n"
                        )
                    )
                )
                gh.rest[f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={SHA}"] = (
                    file_payload(base)
                )
                cap, details = self.cap()
                self.assertEqual(cap, 5)
                self.assertEqual(details["cap"], 5)
                self.assertEqual(details["capSource"], "default-branch")

    def test_an_unreadable_head_config_refuses_and_an_unparsable_one_stops(
        self,
    ) -> None:
        for answer in (502, file_payload("merge: [unclosed\n")):
            with self.subTest(answer=answer):
                gh = self.moved(answer)
                gh.rest[f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={SHA}"] = (
                    file_payload(
                        LANE_PIPELINE.replace(
                            "merge:\n", "merge:\n  max-in-flight: 3\n"
                        )
                    )
                )
                if answer == 502:
                    with self.assertRaises(policy.PolicyReadError):
                        self.cap()
                    continue
                self.lane_clear()
                result = self.lane_assess(post_merge=lambda floor, who: gate())
                self.assertEqual(result.reason, "default-branch-unreadable")
                policy.in_flight.assert_not_called()

    def test_the_heads_cap_is_shared_per_cache_window_and_a_failure_never(
        self,
    ) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        env = {"BABYSIT_RUN_CACHE": str(pathlib.Path(tmp.name, "run.json"))}
        patcher = mock.patch.dict("os.environ", env)
        patcher.start()
        self.addCleanup(patcher.stop)
        gh = self.moved(502)
        for _ in range(2):
            self.lane_clear()
            with self.assertRaises(policy.PolicyReadError):
                self.lane_assess(post_merge=lambda floor, who: gate())
        self.assertEqual(gh.calls.count(["api", self.HEAD_CONFIG]), 2)
        gh.rest[self.HEAD_CONFIG] = file_payload(
            LANE_PIPELINE.replace("merge:\n", "merge:\n  max-in-flight: 5\n")
        )
        for _ in range(2):
            self.assertEqual(self.cap()[0], 5)
        self.assertEqual(gh.calls.count(["api", self.HEAD_CONFIG]), 3)


LOOSE_PIPELINE = """\
merge:
  rung: C3
  authority: pr-merge
  agent-identity: agent-lanes[bot]
  report-only: false
  require-verifier-verdict: false
  max-queue-ejections: 5
  queue-ejection-infra-causes: [rate-limit, kill-switch, main-red]
  max-verify-fails: 4
  earlier-fail-supersede: latest-pass
  verify-cap-attempts: 3
  risk-escalation-minutes: 90
  check-inputs: ["x/**"]
  dependabot:
    mode: enforce
    majors: review
  diff-check:
    denied-paths: [".github/**"]
    high-path-floor: false
    path-holds: false
    max-changed-lines: 500
"""
STRICT_PIPELINE = """\
merge:
  rung: C2
  authority: pr-merge
  agent-identity: agent-lanes[bot]
  report-only: true
  require-verifier-verdict: true
  max-queue-ejections: 1
  queue-ejection-infra-causes: [rate-limit, read-floor]
  max-verify-fails: 2
  earlier-fail-supersede: same-change-carries
  verify-cap-attempts: 0
  risk-escalation-minutes: 10
  check-inputs: ["y/**"]
  dependabot:
    mode: report
    majors: hold
  diff-check:
    denied-paths: [".github/**", "docs/**"]
    high-path-floor: true
    path-holds: true
    max-changed-lines: 100
    max-changed-files: 0
"""
LOOSE_SOURCE = "babysit_loop_merge: c3-autonomous\n"


class TheStricterOfBaseAndMainGoverns(unittest.TestCase):
    """GitHub never moves a pull request's base SHA as the default branch
    advances, so the gate combines the merge config at the base with the one
    at the default branch head, taking the stricter value of each setting: a
    tightening on main reaches pull requests opened before it, and a pull
    request still cannot drop its own base's declaration. Expected values are
    the per-setting rules the owner decided."""

    readable = LaneAssess.readable
    fake = Assess.fake
    assess = Assess.assess
    lane_assess = LaneAssess.lane_assess
    lane_clear = LaneAssess.lane_clear
    MAIN_CONFIG = f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={MAIN_SHA}"

    def moved(
        self,
        base: str,
        main: Any,
        *,
        base_source: str = SOURCE_CONTROL,
        main_source: str = SOURCE_CONTROL,
    ) -> GhFake:
        """The base's pipeline is `base`; main has moved to MAIN_SHA, whose
        pipeline read answers `main` (text, an HTTP status, or None for an
        absent file)."""
        gh = self.readable()
        gh.rest[f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={SHA}"] = file_payload(
            base
        )
        gh.rest[f"repos/{REPO}/contents/{TEAM_YAML}?ref={SHA}"] = file_payload(
            base_source
        )
        gh.rest[f"repos/{REPO}/git/ref/heads/trunk"] = {"object": {"sha": MAIN_SHA}}
        gh.rest[f"repos/{REPO}/contents?ref={MAIN_SHA}"] = []
        gh.rest[self.MAIN_CONFIG] = (
            404
            if main is None
            else (main if isinstance(main, int) else file_payload(main))
        )
        gh.rest[f"repos/{REPO}/contents/{TEAM_YAML}?ref={MAIN_SHA}"] = file_payload(
            main_source
        )
        return gh

    def config(self) -> Any:
        self.lane_clear()
        result = self.lane_assess(post_merge=lambda floor, who: gate())
        return result.inputs["config"]

    def assert_strict(self, config: Any, escalation_minutes: int) -> None:
        expected = {
            "rung": "C2",
            "loop_merge": "c2-mechanical",
            "report_only": True,
            "require_verifier_verdict": True,
            "high_path_floor": True,
            "path_holds": True,
            "max_changed_lines": 100,
            "max_changed_files": 0,
            "dependabot_mode": "report",
            "dependabot_majors": "hold",
            "max_queue_ejections": 1,
            "max_verify_fails": 2,
            "queue_ejection_infra_causes": ("rate-limit",),
            "verify_cap_attempts": 0,
            "earlier_fail_supersede": "same-change-carries",
            "agent_identity": IDENTITY,
            "risk_escalation_minutes": escalation_minutes,
        }
        for name, value in expected.items():
            with self.subTest(setting=name):
                self.assertEqual(getattr(config, name), value)
        unions = {
            "denied_paths": {".github/**", "docs/**"},
        }
        for name, value in unions.items():
            with self.subTest(setting=name):
                self.assertEqual(set(getattr(config, name)), value)
        with self.subTest(setting="check_inputs"):
            self.assertEqual(
                set(config.check_inputs) | set(config.head_check_inputs),
                {"x/**", "y/**"},
            )

    def test_a_stricter_main_tightens_every_setting(self) -> None:
        self.moved(
            LOOSE_PIPELINE,
            STRICT_PIPELINE,
            base_source=LOOSE_SOURCE,
            main_source=SOURCE_CONTROL,
        )
        self.assert_strict(self.config(), 90)

    def test_a_stricter_base_is_never_loosened_by_main(self) -> None:
        self.moved(
            STRICT_PIPELINE,
            LOOSE_PIPELINE,
            base_source=SOURCE_CONTROL,
            main_source=LOOSE_SOURCE,
        )
        self.assert_strict(self.config(), 10)

    def test_main_turning_report_only_on_reports_the_base_pull_request(
        self,
    ) -> None:
        self.moved(LOOSE_PIPELINE, STRICT_PIPELINE)
        self.lane_clear()
        result = self.lane_assess(post_merge=lambda floor, who: gate())
        self.assertIs(result.details["reportOnly"], True)

    def test_main_turning_the_rung_off_refuses(self) -> None:
        self.moved(LOOSE_PIPELINE, LOOSE_PIPELINE.replace("rung: C3", "rung: off"))
        self.lane_clear()
        result = self.lane_assess(post_merge=lambda floor, who: gate())
        self.assertEqual(result.reason, "rung-off:merge.rung")

    def test_main_dropping_the_pipeline_or_identity_stops_the_lane(self) -> None:
        for main in (
            None,
            LOOSE_PIPELINE.replace("  agent-identity: agent-lanes[bot]\n", ""),
        ):
            with self.subTest(main=main):
                self.moved(LOOSE_PIPELINE, main)
                self.lane_clear()
                result = self.lane_assess(post_merge=lambda floor, who: gate())
                self.assertEqual(result.reason, "authority-differs")
                self.assertEqual(result.inputs["identity"], IDENTITY)

    def test_an_implicit_and_an_explicit_pr_merge_authority_agree(self) -> None:
        implicit = LOOSE_PIPELINE.replace("  authority: pr-merge\n", "")
        for base, main in ((implicit, LOOSE_PIPELINE), (LOOSE_PIPELINE, implicit)):
            with self.subTest(base=base is implicit):
                self.moved(base, main)
                self.lane_clear()
                result = self.lane_assess(post_merge=lambda floor, who: gate())
                self.assertIs(result.enabled, True)

    def test_an_identity_differing_only_in_case_agrees(self) -> None:
        self.moved(
            LOOSE_PIPELINE,
            LOOSE_PIPELINE.replace("agent-lanes[bot]", "Agent-Lanes[bot]"),
        )
        self.lane_clear()
        result = self.lane_assess(post_merge=lambda floor, who: gate())
        self.assertIs(result.enabled, True)

    def test_main_turning_dependabot_enforce_down_reports_a_dependabot_pr(
        self,
    ) -> None:
        gh = self.moved(LOOSE_PIPELINE, STRICT_PIPELINE)
        gh.rest[f"repos/{REPO}/pulls/1"]["user"] = {
            "login": "dependabot[bot]",
            "type": "Bot",
        }
        tier = policy.dependabot.Classification("auto")
        self.lane_clear()
        with mock.patch.object(
            policy,
            "dependabot_eligibility",
            return_value=policy.Eligibility(True, None, "C2", dependabot=tier),
        ):
            result = self.lane_assess(post_merge=lambda floor, who: gate())
        self.assertIs(result.details["reportOnly"], True)
        self.assertEqual(result.details["dependabot"]["mode"], "report")

    def test_main_enabling_another_authority_disables_the_lane(self) -> None:
        self.moved(LOOSE_PIPELINE, LOOSE_PIPELINE.replace("pr-merge", "local-babysit"))
        self.lane_clear()
        result = self.lane_assess(post_merge=lambda floor, who: gate())
        self.assertEqual(result.reason, "authority-differs")
        self.assertIs(result.enabled, False)

    def test_an_unreadable_main_config_refuses(self) -> None:
        self.moved(LOOSE_PIPELINE, 502)
        self.lane_clear()
        with self.assertRaises(policy.PolicyReadError):
            self.lane_assess(post_merge=lambda floor, who: gate())

    def test_an_unparsable_main_config_stops(self) -> None:
        duplicate = LOOSE_PIPELINE.replace("merge:\n", "merge:\n  rung: C2\n")
        for main in ("merge: [unclosed\n", duplicate):
            with self.subTest(main=main):
                self.moved(LOOSE_PIPELINE, main)
                self.lane_clear()
                result = self.lane_assess(post_merge=lambda floor, who: gate())
                self.assertEqual(result.reason, "default-branch-unreadable")
                self.assertIs(result.enabled, False)
                self.assertEqual(result.inputs["identity"], IDENTITY)

    def test_an_unreadable_main_head_refuses(self) -> None:
        gh = self.moved(LOOSE_PIPELINE, LOOSE_PIPELINE)
        gh.rest[f"repos/{REPO}/git/ref/heads/trunk"] = 502
        self.lane_clear()
        with self.assertRaises(policy.PolicyReadError):
            self.lane_assess(post_merge=lambda floor, who: gate())

    def test_a_different_identity_on_main_stops(self) -> None:
        self.moved(
            LOOSE_PIPELINE, LOOSE_PIPELINE.replace("agent-lanes[bot]", "other[bot]")
        )
        self.lane_clear()
        result = self.lane_assess(post_merge=lambda floor, who: gate())
        self.assertEqual(result.reason, "authority-differs")
        self.assertIs(result.enabled, False)
        self.assertEqual(result.inputs["identity"], IDENTITY)

    def test_the_plain_merge_identity_read_names_both_identities(
        self,
    ) -> None:
        self.moved(
            LOOSE_PIPELINE, LOOSE_PIPELINE.replace("agent-lanes[bot]", "other[bot]")
        )
        resolved = policy.resolve(REPO, 1)
        self.assertEqual(resolved.agent_identity, IDENTITY)
        self.assertEqual(resolved.details["agentIdentities"], [IDENTITY, "other[bot]"])

    def test_main_is_read_once_per_cache_window_and_a_failure_never_saved(
        self,
    ) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        env = {"BABYSIT_RUN_CACHE": str(pathlib.Path(tmp.name, "run.json"))}
        patcher = mock.patch.dict("os.environ", env)
        patcher.start()
        self.addCleanup(patcher.stop)
        gh = self.moved(LOOSE_PIPELINE, 502)
        for _ in range(2):
            self.lane_clear()
            with self.assertRaises(policy.PolicyReadError):
                self.lane_assess(post_merge=lambda floor, who: gate())
        self.assertEqual(gh.calls.count(["api", self.MAIN_CONFIG]), 2)
        gh.rest[self.MAIN_CONFIG] = file_payload(STRICT_PIPELINE)
        for _ in range(3):
            self.assertEqual(self.config().rung, "C2")
        self.assertEqual(gh.calls.count(["api", self.MAIN_CONFIG]), 3)


class TheStricterConfigEdges(unittest.TestCase):
    """The combination never lets the default branch's config loosen the
    base's through a side door: the in-flight fallback, a cached copy, or a
    check-inputs pathspec."""

    BASE = policy.PipelineConfig(
        SHA, "C2", "pr-merge", IDENTITY, None, (), "c2-mechanical", max_in_flight=5
    )

    def test_a_failed_cap_re_read_never_exceeds_mains_cap(self) -> None:
        main = dataclasses.replace(self.BASE, base_sha=MAIN_SHA, max_in_flight=1)
        gh = GhFake().install(self)
        gh.rest[f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={MAIN_SHA}"] = 502
        cap, _ = policy._run_max_in_flight(
            REPO,
            "trunk",
            MAIN_SHA,
            policy.stricter_config(self.BASE, main),
            shared=False,
        )
        self.assertEqual(cap, 1)

    def test_every_field_is_combined_or_declared_base_kept(self) -> None:
        main = dataclasses.replace(self.BASE, base_sha=MAIN_SHA)
        with mock.patch.object(policy, "replace", wraps=dataclasses.replace) as combine:
            policy.stricter_config(self.BASE, main)
        combined = set(combine.call_args.kwargs)
        kept = set(policy.BASE_KEPT_FIELDS)
        self.assertEqual(combined & kept, set())
        self.assertEqual(
            combined | kept,
            {f.name for f in dataclasses.fields(policy.PipelineConfig)},
        )

    def test_an_exclude_pathspec_on_main_never_removes_a_base_path(self) -> None:
        base = dataclasses.replace(self.BASE, check_inputs=("scripts/a.txt",))
        for exclude in (
            ":!scripts/a.txt",
            ":(exclude)scripts/a.txt",
            ":^scripts/a.txt",
        ):
            with self.subTest(exclude=exclude):
                main = dataclasses.replace(
                    base, base_sha=MAIN_SHA, check_inputs=("scripts/b.txt", exclude)
                )
                combined = policy.stricter_config(base, main)
                self.assertEqual(combined.check_inputs, ("scripts/a.txt",))
                self.assertEqual(combined.head_check_inputs, ("scripts/b.txt", exclude))

    def test_a_malformed_cached_main_config_is_read_again(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        env = {"BABYSIT_RUN_CACHE": str(pathlib.Path(tmp.name, "run.json"))}
        patcher = mock.patch.dict("os.environ", env)
        patcher.start()
        self.addCleanup(patcher.stop)
        good = dataclasses.asdict(dataclasses.replace(self.BASE, base_sha=MAIN_SHA))
        for broken in (
            {**good, "rung": "C9"},
            {**good, "dependabot_mode": "always"},
            {**good, "max_in_flight": "five"},
            {**good, "notes": 7},
            {**good, "denied_paths": [1, 2]},
            {**good, "adoption_idle_hours": 0},
            {**good, "adoption_idle_hours": 721},
        ):
            with self.subTest(broken=broken):
                pathlib.Path(env["BABYSIT_RUN_CACHE"]).unlink(missing_ok=True)
                policy.run_cache.put(policy.DEFAULT_BRANCH_CONFIG_SECTION, REPO, broken)
                gh = config_fake(self, PIPELINE.replace("local-babysit", "pr-merge"))
                gh.rest[f"repos/{REPO}"] = {"default_branch": "trunk"}
                gh.rest[f"repos/{REPO}/git/ref/heads/trunk"] = {
                    "object": {"sha": MAIN_SHA}
                }
                gh.rest[f"repos/{REPO}/contents?ref={MAIN_SHA}"] = []
                for path, text in (
                    (policy.CONFIG_PATH, PIPELINE.replace("local-babysit", "pr-merge")),
                    (TEAM_YAML, SOURCE_CONTROL),
                ):
                    gh.rest[f"repos/{REPO}/contents/{path}?ref={MAIN_SHA}"] = (
                        file_payload(text)
                    )
                combined = policy.with_default_branch(
                    REPO, dataclasses.replace(self.BASE, max_changed_lines=200)
                )
                self.assertEqual(combined.rung, "C2")
                self.assertIn(
                    [
                        "api",
                        f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={MAIN_SHA}",
                    ],
                    gh.calls,
                )


EVERY_SETTING = """\
merge:
  rung: C3
  authority: pr-merge
  agent-identity: agent-lanes[bot]
  diff-check:
    max-changed-lines: 200
    max-changed-files: 9
    high-path-floor: true
    path-holds: true
    denied-paths: [".github/**"]
    floor-paths:
      - glob: "docs/**"
        class: gate
        author-lift: true
  pin-hold: true
  vouch-provenance-hold: true
  report-only: true
  require-verifier-verdict: true
  dependabot:
    mode: enforce
    majors: review
  max-in-flight: 3
  max-queue-ejections: 4
  queue-ejection-infra-causes: [rate-limit]
  risk-escalation-minutes: 7
  max-verify-fails: 2
  verify-cap-attempts: 2
  earlier-fail-supersede: same-change-carries
  check-inputs: ["scripts/**"]
  quarantine-days: 3
  lane-prs: gate
  baseline-file: base.json
  synced-copy:
    apps: [42]
    branch: chore/sync
adoption:
  idle-hours: 5
  spec-from-body-apps: [7]
  self-merging-apps: [8]
red-main:
  confirm-wait-minutes: 9
activities:
  resolve-issue:
    applies-when:
      labels-absent: [blocked]
models:
  issue-status:
    field-id: 48484079
    options:
      "84879216": needs-human
    labels:
      needs-human:
        - needs-human
    order:
      - needs-human
"""


class EveryConfigFieldHasOneDeclarationRow(unittest.TestCase):
    """`CONFIG_FIELDS` declares each `PipelineConfig` field once; the read,
    the stricter-of combine and the cache check all follow from its row."""

    NOT_READ = {"base_sha", "error", "notes", "loop_merge", "head_check_inputs"}

    def read_every_setting(self) -> policy_models.PipelineConfig:
        files = {policy_types.CONFIG_PATH: EVERY_SETTING, TEAM_YAML: SOURCE_CONTROL}
        return config_read.read_config_at(REPO, SHA, lambda path, _sha: files.get(path))

    def test_every_field_has_exactly_one_row(self) -> None:
        names = [row.name for row in config_read.CONFIG_FIELDS]
        self.assertEqual(len(names), len(set(names)))
        self.assertEqual(
            set(names),
            {f.name for f in dataclasses.fields(policy_models.PipelineConfig)},
        )

    def test_every_row_declares_its_read_combine_and_cache_check(self) -> None:
        concern_keys = dict(config_read._CONFIG_CONCERN_KEYS)
        for row in config_read.CONFIG_FIELDS:
            with self.subTest(row.name):
                self.assertTrue(callable(row.valid))
                self.assertTrue(callable(row.combine) or row.combine)
                self.assertEqual(row.read is None, row.name in self.NOT_READ)
                if row.key is not None:
                    self.assertEqual(concern_keys[row.key], row.many)
        self.assertEqual(
            {r.name for r in config_read.CONFIG_FIELDS if isinstance(r.combine, str)},
            set(policy_config.BASE_KEPT_FIELDS),
        )

    def test_every_read_row_reads_its_setting(self) -> None:
        config = self.read_every_setting()
        self.assertEqual((config.notes, config.error), ((), None))
        unset = policy_models.PipelineConfig(SHA, "off", None, None, None, (), None)
        for row in config_read.CONFIG_FIELDS:
            if row.read is not None:
                with self.subTest(row.name):
                    self.assertNotEqual(
                        getattr(config, row.name), getattr(unset, row.name)
                    )

    def test_a_saved_read_of_every_setting_round_trips(self) -> None:
        config = self.read_every_setting()
        saved = json.loads(json.dumps(dataclasses.asdict(config)))
        self.assertEqual(policy_config._cached_config(saved), config)

    def test_an_invalid_saved_value_for_any_field_is_a_miss(self) -> None:
        good = json.loads(json.dumps(dataclasses.asdict(self.read_every_setting())))
        for row in config_read.CONFIG_FIELDS:
            with self.subTest(row.name):
                self.assertIsNone(
                    policy_config._cached_config({**good, row.name: {"not": "saved"}})
                )
        for name, value in (
            ("quarantine_days", 0),
            ("quarantine_days", policy_models.MAX_QUARANTINE_DAYS + 1),
            ("quarantine_days", "7"),
            ("confirm_wait_minutes", -1),
            ("confirm_wait_minutes", policy_models.MAX_CONFIRM_WAIT_MINUTES + 1),
            ("lane_prs", "sometimes"),
            ("synced_copy_apps", [0]),
            ("synced_copy_apps", ["42"]),
            ("synced_copy_branch", 5),
            ("max_in_flight", policy_types.MAX_IN_FLIGHT_CEILING + 1),
            ("max_queue_ejections", policy_models.MAX_QUEUE_EJECTIONS_LIMIT + 1),
        ):
            with self.subTest(name=name, value=value):
                self.assertIsNone(policy_config._cached_config({**good, name: value}))


class ConfigAtIsSharedByCommit(unittest.TestCase):
    """`config_at`: one read of the config files per commit per run, shared
    through the run cache by commit; a read with a note is read again."""

    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        env = {"BABYSIT_RUN_CACHE": str(pathlib.Path(tmp.name, "run.json"))}
        patcher = mock.patch.dict("os.environ", env)
        patcher.start()
        self.addCleanup(patcher.stop)

    def reads(self, gh: GhFake, sha: str) -> int:
        endpoint = f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={sha}"
        return gh.calls.count(["api", endpoint])

    def test_a_commit_is_read_once_and_another_commit_again(self) -> None:
        gh = config_fake(self, PIPELINE)
        first = policy.config_at(REPO, SHA)
        second = policy.config_at(REPO, SHA)
        self.assertEqual((first.rung, second.rung), ("C2", "C2"))
        self.assertEqual(second.loop_merge, "c2-mechanical")
        self.assertEqual(self.reads(gh, SHA), 1)
        other = "b" * 40
        gh.rest[f"repos/{REPO}/contents?ref={other}"] = []
        for path, text in (
            (policy.CONFIG_PATH, PIPELINE.replace("rung: C2", "rung: C3")),
            (TEAM_YAML, SOURCE_CONTROL),
        ):
            gh.rest[f"repos/{REPO}/contents/{path}?ref={other}"] = file_payload(text)
        self.assertEqual(policy.config_at(REPO, other).rung, "C3")
        self.assertEqual(self.reads(gh, other), 1)

    def test_a_read_with_a_note_is_not_saved(self) -> None:
        gh = config_fake(self, PIPELINE, 502)
        self.assertIsNone(policy.config_at(REPO, SHA).loop_merge)
        policy.config_at(REPO, SHA)
        self.assertEqual(self.reads(gh, SHA), 2)

    def test_the_default_branch_config_is_read_again_only_when_its_head_moves(
        self,
    ) -> None:
        gh = config_fake(self, PIPELINE.replace("local-babysit", "pr-merge"))
        gh.rest[f"repos/{REPO}"] = {"default_branch": "trunk"}
        gh.rest[f"repos/{REPO}/git/ref/heads/trunk"] = {"object": {"sha": SHA}}
        start = datetime(2026, 10, 24, 12, 0, tzinfo=UTC)
        base = policy.PipelineConfig(MAIN_SHA, "C2", "pr-merge", None, None, (), None)
        for minutes in (0, 3, 6):
            with mock.patch.object(
                policy.run_cache, "now", return_value=start + timedelta(minutes=minutes)
            ):
                policy.with_default_branch(REPO, base)
        self.assertEqual(
            gh.calls.count(["api", f"repos/{REPO}/git/ref/heads/trunk"]), 3
        )
        self.assertEqual(self.reads(gh, SHA), 1)


class TheDefaultBranchHeadIsReadByItsFullRef(unittest.TestCase):
    """`_default_branch_head` reads the branch by its full ref (`base_tip`),
    so no tag or other ref of the same name answers for it."""

    HEAD_REF = f"repos/{REPO}/git/ref/heads/trunk"

    def test_the_head_is_read_by_its_full_ref(self) -> None:
        gh = GhFake().install(self)
        gh.rest[self.HEAD_REF] = {"ref": "refs/heads/trunk", "object": {"sha": SHA}}
        self.assertEqual(policy._default_branch_head(REPO, "trunk"), ("trunk", SHA))
        self.assertEqual(gh.calls, [["api", self.HEAD_REF]])

    def test_an_absent_ref_or_a_malformed_sha_raises(self) -> None:
        gh = GhFake().install(self)
        for answer in (
            404,
            {},
            {"object": {}},
            {"object": {"sha": "A" * 40}},
            {"object": {"sha": "a" * 39}},
            {"object": {"sha": 7}},
        ):
            with self.subTest(answer=answer):
                gh.rest[self.HEAD_REF] = answer
                with self.assertRaises(policy.PolicyReadError):
                    policy._default_branch_head(REPO, "trunk")


class SharedPostMergeAnswer(unittest.TestCase):
    """`assess(shared=...)`: the pr-merge run's one demotion, floor and
    post-merge answer stands in for each candidate's own reads only while it
    is bound to the default branch head, the base's pipeline-config commit,
    the identity, self logins and lane, and is fresh. The expected decisions
    are the fresh path's own (a pin of the reads it replaces)."""

    readable = LaneAssess.readable
    fake = Assess.fake
    assess = Assess.assess
    lane_assess = LaneAssess.lane_assess

    def bound(self) -> GhFake:
        gh = self.readable()
        gh.rest[f"repos/{REPO}/git/ref/heads/trunk"] = {"object": {"sha": MAIN_SHA}}
        for sha in (MAIN_SHA, "f" * 40):
            gh.rest[f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={sha}"] = (
                file_payload(LANE_PIPELINE)
            )
            gh.rest[f"repos/{REPO}/contents/{TEAM_YAML}?ref={sha}"] = file_payload(
                SOURCE_CONTROL
            )
        gh.rest[NEWEST_CONFIG] = [{"sha": CONFIG_SHA}]
        self.computed_at = policy.datetime.now(policy.UTC)
        gh.rest[self.issues_since()] = []
        return gh

    def issues_since(self) -> str:
        """The demotion re-read: issues updated since the answer, to the
        second GitHub's `since` takes, less the clock margin."""
        since = (self.computed_at - policy.SINCE_CLOCK_MARGIN).strftime(
            "%Y-%m-%dT%H:%M:%SZ"
        )
        return f"repos/{REPO}/issues?state=all&since={since}&per_page=100"

    def shared(self, gate_: policy.PostMergeGate, **overrides: Any) -> Any:
        fields: dict[str, Any] = {
            "main_sha": MAIN_SHA,
            "config_sha": CONFIG_SHA,
            "identity": IDENTITY,
            "self_logins": frozenset(),
            "lane_merges_only": True,
            "computed_at": self.computed_at,
            "demotion": policy.Demotion(False, None, ()),
            "floor": policy.datetime.fromisoformat(ENABLED_AT),
            "gate": gate_,
        }
        return policy.SharedPostMerge(**{**fields, **overrides})

    def flight(self) -> mock.Mock:
        patcher = mock.patch.object(
            policy, "in_flight", return_value=policy.InFlight(True, None)
        )
        self.addCleanup(patcher.stop)
        flight = patcher.start()
        lane = mock.patch.object(
            policy,
            "lane_eligibility",
            return_value=policy.Eligibility(True, None, "C2"),
        )
        lane.start()
        self.addCleanup(lane.stop)
        return flight

    def decided(self, result: policy.UnattendedPolicy) -> tuple[Any, ...]:
        details = {
            k: v for k, v in (result.details or {}).items() if k != "postMergeShared"
        }
        if isinstance(details.get("inFlight"), dict):
            details["inFlight"] = {
                k: v for k, v in details["inFlight"].items() if k != "capSource"
            }
        return result.reason, result.enabled, result.promoted, details

    def test_a_bound_answer_decides_as_the_fresh_reads_do(self) -> None:
        verified = lambda merge: True  # noqa: E731
        for answer in (gate("failure:canary#7708"), gate(verified=verified)):
            with self.subTest(refusal=answer.refusal):
                self.bound()
                self.flight()
                fresh = self.lane_assess(post_merge=lambda floor, who: answer)
                self.bound()
                flight = self.flight()
                never = mock.Mock(side_effect=AssertionError("read fresh"))
                with (
                    mock.patch.object(policy, "read_demotion", never),
                    mock.patch.object(policy, "enabled_since", never),
                ):
                    reused = self.lane_assess(
                        post_merge=never, shared=self.shared(answer)
                    )
                self.assertEqual(self.decided(reused), self.decided(fresh))
                self.assertEqual(reused.details["postMergeShared"], "used")
                if answer.refusal is None:
                    self.assertIs(flight.call_args.kwargs["verified"], verified)

    def moved(self, merges: Any) -> GhFake:
        """Bound, but the default branch moved to a head that merged
        `merges` (a PolicyRecentMerges answer) since the floor."""
        gh = self.bound()
        gh.rest[f"repos/{REPO}/git/ref/heads/trunk"] = {"object": {"sha": "f" * 40}}
        gh.graphql["PolicyRecentMerges"] = merges
        return gh

    def test_a_moved_head_with_no_new_lane_merge_decides_as_the_fresh_reads_do(
        self,
    ) -> None:
        counted = policy.PostMergeGate(
            None, {"ok": True, "autoMerges": [{"number": 7}]}, lambda m: True
        )
        merges = merge_pages(
            [
                [
                    merged(9, user(OPERATOR), user(OPERATOR)),
                    merged(8, bot("release"), bot("release")),
                    merged(7, bot("agent-lanes"), None),
                ]
            ]
        )
        self.moved(merges)
        self.flight()
        fresh = self.lane_assess(post_merge=lambda floor, who: counted)
        gh = self.moved(merges)
        gh.rest[f"repos/{REPO}/git/ref/heads/trunk"] = {"object": {"sha": "f" * 40}}
        self.flight()
        never = mock.Mock(side_effect=AssertionError("read fresh"))
        with mock.patch.object(policy, "read_demotion", never):
            reused = self.lane_assess(post_merge=never, shared=self.shared(counted))
        self.assertEqual(reused.details["postMergeShared"], "used")
        self.assertEqual(self.decided(reused), self.decided(fresh))
        gh.rest[f"repos/{REPO}/git/ref/heads/trunk"] = 502
        with self.assertRaises(policy.PolicyReadError):
            self.lane_assess(post_merge=never, shared=self.shared(counted))

    def test_a_base_behind_with_the_same_floor_decides_as_the_fresh_reads_do(
        self,
    ) -> None:
        answer = gate("failure:canary#7708")
        self.bound().rest[NEWEST_CONFIG] = [{"sha": "f" * 40}]
        self.flight()
        fresh = self.lane_assess(post_merge=lambda floor, who: answer)
        self.bound().rest[NEWEST_CONFIG] = [{"sha": "f" * 40}]
        self.flight()
        never = mock.Mock(side_effect=AssertionError("read fresh"))
        with mock.patch.object(policy, "read_demotion", never):
            reused = self.lane_assess(post_merge=never, shared=self.shared(answer))
        self.assertEqual(reused.details["postMergeShared"], "used")
        self.assertEqual(self.decided(reused), self.decided(fresh))

    def test_a_demotion_record_filed_since_the_answer_is_not_missed(self) -> None:
        record = {
            "number": 90,
            "user": {"login": "github-actions[bot]"},
            "body": DEMOTION_BODY,
            "state": "open",
        }
        known = {"number": 12, "user": {"login": OPERATOR}, "state": "closed"}
        full = [
            {"number": 1000 + n, "user": {"login": OPERATOR}, "state": "open"}
            for n in range(100)
        ]
        for issues, records in (
            ([record], ()),
            ([known], (12,)),
            (502, ()),
            (full, ()),
        ):
            with self.subTest(issues=issues):
                gh = self.bound()
                gh.rest[self.issues_since()] = issues
                self.flight()
                reads = mock.Mock(wraps=policy.read_demotion)
                seen: list[Any] = []
                with mock.patch.object(policy, "read_demotion", reads):
                    result = self.lane_assess(
                        post_merge=lambda floor, who: seen.append(floor) or gate(),
                        shared=self.shared(
                            gate("failure:canary#1"),
                            demotion=policy.Demotion(False, None, records),
                        ),
                    )
                self.assertEqual(
                    result.details["postMergeShared"], "unused:demotion-changed"
                )
                reads.assert_called_once()
                self.assertEqual(seen, [policy.datetime.fromisoformat(ENABLED_AT)])

    def test_demotion_changed_is_reported_only_when_nothing_else_refuses(
        self,
    ) -> None:
        gh = self.moved(merge_pages([[merged(7, bot("agent-lanes"), None)]]))
        gh.rest[self.issues_since()] = [
            {"number": 12, "user": {"login": OPERATOR}, "state": "closed"}
        ]
        self.flight()
        result = self.lane_assess(
            post_merge=lambda floor, who: gate(),
            shared=self.shared(gate(), demotion=policy.Demotion(False, None, (12,))),
        )
        self.assertEqual(result.details["postMergeShared"], "unused:new-merge:#7")

    def test_an_unrelated_issue_or_a_pull_request_leaves_the_answer_bound(
        self,
    ) -> None:
        gh = self.bound()
        gh.rest[self.issues_since()] = [
            {"number": 91, "user": {"login": OPERATOR}, "state": "open"},
            {"number": 92, "user": {"login": IDENTITY}, "pull_request": {}},
        ]
        self.flight()
        never = mock.Mock(side_effect=AssertionError("read fresh"))
        result = self.lane_assess(post_merge=never, shared=self.shared(gate()))
        self.assertEqual(result.details["postMergeShared"], "used")

    def test_a_fresh_filer_issue_without_the_marker_leaves_the_answer_bound(
        self,
    ) -> None:
        gh = self.bound()
        gh.rest[self.issues_since()] = [
            {
                "number": 93,
                "user": {"login": "github-actions[bot]"},
                "body": "Scheduled report",
                "state": "open",
                "created_at": "2026-10-24T07:00:33Z",
                "updated_at": "2026-10-24T07:00:33Z",
            }
        ]
        self.flight()
        never = mock.Mock(side_effect=AssertionError("read fresh"))
        with mock.patch.object(policy, "read_demotion", never):
            result = self.lane_assess(post_merge=never, shared=self.shared(gate()))
        self.assertEqual(result.details["postMergeShared"], "used")

    def test_a_demoted_answer_needs_no_re_read(self) -> None:
        gh = self.bound()
        del gh.rest[self.issues_since()]
        self.flight()
        demoted = policy.Demotion(True, "#5 open", (5,))
        result = self.lane_assess(
            post_merge=mock.Mock(side_effect=AssertionError("read fresh")),
            shared=self.shared(gate(), demotion=demoted),
        )
        self.assertEqual(result.details["postMergeShared"], "used")

    def test_a_demoted_answer_with_a_clear_re_reads_a_changed_record(self) -> None:
        gh = self.bound()
        gh.rest[self.issues_since()] = [
            {"number": 3, "user": {"login": OPERATOR}, "state": "open"}
        ]
        self.flight()
        demoted = policy.Demotion(
            True,
            "#5 open",
            (3, 5),
            cleared_at=policy.datetime.fromisoformat("2026-10-12T12:00:00Z"),
        )
        result = self.lane_assess(
            post_merge=lambda floor, who: gate(),
            shared=self.shared(gate(), demotion=demoted),
        )
        self.assertEqual(result.details["postMergeShared"], "unused:demotion-changed")

    def test_an_unbound_answer_is_not_used(self) -> None:
        late = policy.datetime.now(policy.UTC) - policy.timedelta(minutes=31)
        other_floor = policy.datetime.fromisoformat("2026-10-11T00:00:00Z")
        lane_merge = merge_pages([[merged(7, bot("agent-lanes"), None)]])
        moved = {f"repos/{REPO}/git/ref/heads/trunk": {"object": {"sha": "f" * 40}}}
        for overrides, rest, graphql, reason in (
            ({}, moved, {"PolicyRecentMerges": lane_merge}, "new-merge:#7"),
            ({}, moved, {"PolicyRecentMerges": 502}, "merged-unreadable"),
            (
                {},
                moved,
                {"PolicyRecentMerges": merge_pages([[]], endless=True)},
                "merged-history-truncated",
            ),
            (
                {"floor": other_floor},
                {NEWEST_CONFIG: [{"sha": "f" * 40}]},
                {},
                "floor-differs",
            ),
            ({}, {NEWEST_CONFIG: 404}, {}, "config-unreadable"),
            ({"identity": "other[bot]"}, {}, {}, "identity-differs"),
            ({"self_logins": frozenset({"x[bot]"})}, {}, {}, "self-logins-differ"),
            ({"lane_merges_only": False}, {}, {}, "lane-differs"),
            ({"computed_at": late}, {}, {}, "stale"),
        ):
            with self.subTest(reason=reason, rest=rest):
                gh = self.bound()
                gh.rest.update(rest)
                gh.graphql.update(graphql)
                self.flight()
                seen: list[Any] = []
                shared = self.shared(gate("failure:canary#1"), **overrides)
                result = self.lane_assess(
                    post_merge=lambda floor, who: seen.append(floor) or gate(),
                    shared=shared,
                )
                self.assertEqual(result.details["postMergeShared"], f"unused:{reason}")
                self.assertEqual(seen, [policy.datetime.fromisoformat(ENABLED_AT)])
                self.assertIsNone(result.reason)

    def test_without_an_answer_the_reads_run_as_before(self) -> None:
        self.readable()
        self.flight()
        seen: list[Any] = []
        result = self.lane_assess(
            post_merge=lambda floor, who: seen.append(floor) or gate()
        )
        self.assertNotIn("postMergeShared", result.details)
        self.assertEqual(seen, [policy.datetime.fromisoformat(ENABLED_AT)])
        self.assertIsNone(result.reason)


def lane_gate(verified: bool, failed: bool = False) -> policy.PostMergeGate:
    return babysit_postmerge.gate_from_report(
        {
            "ok": not failed,
            "readable": True,
            "autoMerges": [{"number": 8040, "verified": verified}],
            "failures": [{"signal": "full-run", "number": 8040}] if failed else [],
        }
    )


class DemotionChanged(unittest.TestCase):
    """`_demotion_changed`: an issue updated since the answer counts only
    when `read_demotion` could count it as a record. That is a known record,
    or a record filer's issue whose body carries the marker now, or that may
    have been edited since it was opened (`updated_at` differs from
    `created_at`, or either is unreadable), so an earlier revision could."""

    OPENED = "2026-10-24T07:00:33Z"

    def changed(self, issue: dict[str, Any], records: tuple[int, ...] = ()) -> bool:
        answer = policy.SharedPostMerge(
            main_sha=MAIN_SHA,
            config_sha=CONFIG_SHA,
            identity=IDENTITY,
            self_logins=frozenset(),
            lane_merges_only=True,
            computed_at=policy.datetime.fromisoformat(self.OPENED),
            demotion=policy.Demotion(False, None, records),
            floor=policy.datetime.fromisoformat(ENABLED_AT),
            gate=gate(),
        )
        with mock.patch.object(policy, "_get", return_value=(200, [issue])):
            return policy._demotion_changed("owner", "repo", answer, IDENTITY)

    def filed(self, **fields: Any) -> dict[str, Any]:
        """A fresh, unedited issue `github-actions[bot]` opened, no marker."""
        issue = {
            "number": 93,
            "user": {"login": "github-actions[bot]"},
            "body": "Scheduled report",
            "state": "open",
            "created_at": self.OPENED,
            "updated_at": self.OPENED,
        }
        issue.update(fields)
        return {k: v for k, v in issue.items() if v is not None}

    def test_a_fresh_unedited_filer_issue_without_the_marker_is_unchanged(
        self,
    ) -> None:
        self.assertFalse(self.changed(self.filed()))
        self.assertFalse(self.changed(self.filed(user={"login": IDENTITY})))
        self.assertFalse(self.changed(self.filed(body="")))

    def test_a_filer_issue_with_the_marker_is_changed(self) -> None:
        self.assertTrue(self.changed(self.filed(body=DEMOTION_BODY)))

    def test_a_filer_issue_touched_since_it_was_opened_is_changed(self) -> None:
        self.assertTrue(self.changed(self.filed(updated_at="2026-10-24T07:05:00Z")))

    def test_a_filer_issue_without_readable_timestamps_is_changed(self) -> None:
        for fields in (
            {"created_at": None},
            {"updated_at": None},
            {"created_at": None, "updated_at": None},
            {"updated_at": "not a time"},
            {"created_at": "2026-10-24T07:00:33"},
        ):
            with self.subTest(fields=fields):
                self.assertTrue(self.changed(self.filed(**fields)))

    def test_a_known_record_updated_is_changed(self) -> None:
        known = self.filed(user={"login": OPERATOR}, number=12)
        self.assertTrue(self.changed(known, records=(12,)))
        self.assertTrue(self.changed(self.filed(number=12), records=(12,)))


class AStaleSharedAnswerIsRefreshed(unittest.TestCase):
    """A shared answer that still waits on a lane merge's verifying run is
    read again once `SHARED_UNVERIFIED_MAX_AGE` old, and each recompute is
    handed back (`share`) for the next candidate. A recompute decides as a
    from-scratch run at that moment does: only a passed verification clears."""

    readable = LaneAssess.readable
    fake = Assess.fake
    assess = Assess.assess
    lane_assess = LaneAssess.lane_assess
    bound = SharedPostMergeAnswer.bound
    issues_since = SharedPostMergeAnswer.issues_since
    shared = SharedPostMergeAnswer.shared
    decided = SharedPostMergeAnswer.decided
    moved = SharedPostMergeAnswer.moved

    def judged_flight(self) -> None:
        """`in_flight` as the post-merge answer judges #8040, with the
        eligibility reader clear."""

        def judge(repo: str, **kwargs: Any) -> policy.InFlight:
            verified = kwargs["verified"]
            if verified is not None and verified(mock.Mock(number=8040)):
                return policy.InFlight(True, None, frozenset())
            return policy.InFlight(False, "unverified-auto-merge:#8040", frozenset())

        for name, kwargs in (
            ("in_flight", {"side_effect": judge}),
            (
                "lane_eligibility",
                {"return_value": policy.Eligibility(True, None, "C2")},
            ),
        ):
            patcher = mock.patch.object(policy, name, **kwargs)
            patcher.start()
            self.addCleanup(patcher.stop)

    def aged(self, minutes: float) -> GhFake:
        """Bound, with the answer computed `minutes` ago."""
        gh = self.bound()
        self.computed_at -= policy.timedelta(minutes=minutes)
        gh.rest[self.issues_since()] = []
        return gh

    def test_a_stale_unverified_answer_decides_as_a_from_scratch_run(self) -> None:
        for fresh, expected in (
            (lane_gate(True), None),
            (lane_gate(False), "in-flight:unverified-auto-merge:#8040"),
            (lane_gate(False, failed=True), "post-merge:failure:full-run#8040"),
        ):
            with self.subTest(expected=expected):
                self.bound()
                self.judged_flight()
                scratch = self.lane_assess(post_merge=lambda floor, who: fresh)
                self.aged(3)
                self.judged_flight()
                seen: list[Any] = []
                shared: list[policy.SharedPostMerge] = []
                refreshed = self.lane_assess(
                    post_merge=lambda floor, who: seen.append(floor) or fresh,
                    shared=self.shared(lane_gate(False)),
                    share=shared.append,
                )
                self.assertEqual(
                    refreshed.details["postMergeShared"], "unused:unverified-stale"
                )
                self.assertEqual(seen, [policy.datetime.fromisoformat(ENABLED_AT)])
                self.assertEqual(refreshed.reason, expected)
                self.assertEqual(self.decided(refreshed), self.decided(scratch))
                self.assertEqual(len(shared), 1)

    def test_the_candidate_that_refreshed_proceeds_through_the_rest_of_the_gate(
        self,
    ) -> None:
        self.aged(3)
        self.judged_flight()
        refreshed = self.lane_assess(
            post_merge=lambda floor, who: lane_gate(True),
            shared=self.shared(lane_gate(False)),
            share=lambda answer: None,
        )
        self.assertEqual(
            refreshed.details["inFlight"],
            {"clear": True, "reason": None, "cap": 1, "capSource": "default-branch"},
        )
        self.assertIsNone(refreshed.reason)
        self.assertTrue(refreshed.enabled)
        self.assertIn("eligibility", refreshed.details)

    def test_the_refreshed_in_flight_read_carries_the_configured_cap(
        self,
    ) -> None:
        self.aged(3)
        self.judged_flight()
        read = policy.read_config_at
        with mock.patch.object(
            policy,
            "read_config_at",
            side_effect=lambda *a, **k: dataclasses.replace(
                read(*a, **k), max_in_flight=5
            ),
        ):
            self.lane_assess(
                post_merge=lambda floor, who: lane_gate(False),
                shared=self.shared(lane_gate(False)),
                share=lambda answer: None,
            )
        (call,) = policy.in_flight.call_args_list
        self.assertEqual(call.kwargs["max_in_flight"], 5)

    def test_a_stale_answer_with_every_merge_verified_is_reused(self) -> None:
        self.aged(3)
        self.judged_flight()
        never = mock.Mock(side_effect=AssertionError("read fresh"))
        share = mock.Mock()
        result = self.lane_assess(
            post_merge=never, shared=self.shared(lane_gate(True)), share=share
        )
        self.assertEqual(result.details["postMergeShared"], "used")
        self.assertIsNone(result.reason)
        share.assert_not_called()

    def test_a_fresh_unverified_answer_is_reused(self) -> None:
        self.aged(1.5)
        self.judged_flight()
        never = mock.Mock(side_effect=AssertionError("read fresh"))
        result = self.lane_assess(
            post_merge=never, shared=self.shared(lane_gate(False)), share=mock.Mock()
        )
        self.assertEqual(result.details["postMergeShared"], "used")
        self.assertEqual(result.reason, "in-flight:unverified-auto-merge:#8040")

    def test_a_recompute_is_handed_back_bound_to_what_it_read(self) -> None:
        self.aged(3)
        self.judged_flight()
        before = policy.datetime.now(policy.UTC)
        fresh = lane_gate(True)
        shared: list[policy.SharedPostMerge] = []
        self.lane_assess(
            post_merge=lambda floor, who: fresh,
            shared=self.shared(lane_gate(False)),
            share=shared.append,
        )
        (answer,) = shared
        self.assertEqual(
            (answer.main_sha, answer.config_sha, answer.identity, answer.floor),
            (MAIN_SHA, CONFIG_SHA, IDENTITY, policy.datetime.fromisoformat(ENABLED_AT)),
        )
        self.assertIs(answer.gate, fresh)
        self.assertTrue(answer.lane_merges_only)
        self.assertGreaterEqual(answer.computed_at, before)

    def test_the_next_candidate_reuses_the_written_recompute(self) -> None:
        self.aged(3)
        self.judged_flight()
        path = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        path /= "post-merge.json"
        share = lambda answer: babysit_postmerge.write_shared(str(path), answer)  # noqa: E731
        first = self.lane_assess(
            post_merge=lambda floor, who: lane_gate(True),
            shared=self.shared(lane_gate(False)),
            share=share,
        )
        reread = babysit_postmerge.read_shared(str(path))
        assert reread is not None
        gh = self.bound()
        self.computed_at = reread.computed_at
        gh.rest[self.issues_since()] = []
        self.judged_flight()
        never = mock.Mock(side_effect=AssertionError("read fresh"))
        written = mock.Mock()
        second = self.lane_assess(post_merge=never, shared=reread, share=written)
        self.assertEqual(second.details["postMergeShared"], "used")
        self.assertEqual(self.decided(second), self.decided(first))
        written.assert_not_called()

    def test_a_failed_write_back_keeps_the_verdict(self) -> None:
        self.bound()
        self.judged_flight()
        scratch = self.lane_assess(post_merge=lambda floor, who: lane_gate(True))
        self.aged(3)
        self.judged_flight()
        missing = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        missing /= "gone/post-merge.json"
        refreshed = self.lane_assess(
            post_merge=lambda floor, who: lane_gate(True),
            shared=self.shared(lane_gate(False)),
            share=lambda answer: babysit_postmerge.write_shared(str(missing), answer),
        )
        self.assertFalse(missing.exists())
        self.assertEqual(self.decided(refreshed), self.decided(scratch))

    def test_a_new_merge_refusal_also_hands_back_its_recompute(self) -> None:
        lane_merge = merge_pages([[merged(7, bot("agent-lanes"), None)]])
        self.moved(lane_merge)
        self.judged_flight()
        shared: list[policy.SharedPostMerge] = []
        result = self.lane_assess(
            post_merge=lambda floor, who: lane_gate(True),
            shared=self.shared(lane_gate(True)),
            share=shared.append,
        )
        self.assertEqual(result.details["postMergeShared"], "unused:new-merge:#7")
        self.assertEqual([answer.main_sha for answer in shared], ["f" * 40])

    def test_the_binding_is_read_before_the_check(self) -> None:
        gh = self.aged(3)
        self.judged_flight()
        called: list[Any] = []

        def check(floor: Any, who: str) -> policy.PostMergeGate:
            called.append(policy.datetime.now(policy.UTC))
            gh.rest[f"repos/{REPO}/git/ref/heads/trunk"] = {"object": {"sha": "e" * 40}}
            return lane_gate(True)

        shared: list[policy.SharedPostMerge] = []
        self.lane_assess(
            post_merge=check, shared=self.shared(lane_gate(False)), share=shared.append
        )
        (answer,) = shared
        self.assertEqual(answer.main_sha, MAIN_SHA)
        self.assertLessEqual(answer.computed_at, called[0])

    def test_an_answer_bound_to_another_candidate_is_not_overwritten(self) -> None:
        other_floor = policy.datetime.fromisoformat("2026-10-11T00:00:00Z")
        for overrides, rest, reason in (
            (
                {"floor": other_floor},
                {NEWEST_CONFIG: [{"sha": "f" * 40}]},
                "floor-differs",
            ),
            ({"identity": "other[bot]"}, {}, "identity-differs"),
            ({"self_logins": frozenset({"x[bot]"})}, {}, "self-logins-differ"),
            ({"lane_merges_only": False}, {}, "lane-differs"),
        ):
            with self.subTest(reason=reason):
                self.bound().rest.update(rest)
                self.judged_flight()
                share = mock.Mock()
                result = self.lane_assess(
                    post_merge=lambda floor, who: lane_gate(True),
                    shared=self.shared(lane_gate(True), **overrides),
                    share=share,
                )
                self.assertEqual(result.details["postMergeShared"], f"unused:{reason}")
                share.assert_not_called()

    def test_an_unreadable_config_history_writes_nothing_back(self) -> None:
        self.bound()
        self.judged_flight()
        share = mock.Mock()
        reads = mock.Mock(side_effect=[policy.PolicyReadError("502"), CONFIG_SHA])
        with mock.patch.object(policy, "newest_config_commit", reads):
            result = self.lane_assess(
                post_merge=lambda floor, who: lane_gate(True),
                shared=self.shared(lane_gate(True)),
                share=share,
            )
        self.assertEqual(result.details["postMergeShared"], "unused:config-unreadable")
        self.assertIsNone(result.reason)
        share.assert_not_called()

    def test_another_floor_on_a_stale_answer_leaves_the_runs_answer(self) -> None:
        other_floor = policy.datetime.fromisoformat("2026-10-11T00:00:00Z")
        path = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        path /= "post-merge.json"
        late = policy.datetime.now(policy.UTC) - policy.timedelta(minutes=31)
        self.bound()
        babysit_postmerge.write_shared(
            str(path), self.shared(lane_gate(True), computed_at=late)
        )
        share = lambda answer: babysit_postmerge.write_shared(str(path), answer)  # noqa: E731

        def candidate(floor: Any, expected: str) -> None:
            """One candidate, from scratch and then on the run's file."""
            with contextlib.ExitStack() as stack:
                if floor is not None:
                    stack.enter_context(
                        mock.patch.object(
                            policy, "merged_since_floor", return_value=floor
                        )
                    )
                for shared in (None, babysit_postmerge.read_shared(str(path))):
                    gh = self.bound()
                    if floor is not None:
                        gh.rest[NEWEST_CONFIG] = [{"sha": "f" * 40}]
                    if shared is not None:
                        self.computed_at = shared.computed_at
                        gh.rest[self.issues_since()] = []
                    self.judged_flight()
                    result = self.lane_assess(
                        post_merge=lambda floor, who: lane_gate(True),
                        shared=shared,
                        share=share if shared is not None else None,
                    )
                    if shared is None:
                        scratch = result
                self.assertEqual(result.details["postMergeShared"], expected)
                self.assertEqual(self.decided(result), self.decided(scratch))

        before = path.read_bytes()
        candidate(other_floor, "unused:floor-differs")
        self.assertEqual(path.read_bytes(), before)
        candidate(None, "unused:stale")
        candidate(None, "used")

    def test_the_age_is_the_recorded_computed_at_not_the_files_mtime(self) -> None:
        path = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        path /= "post-merge.json"
        self.aged(3)
        babysit_postmerge.write_shared(str(path), self.shared(lane_gate(False)))
        reread = babysit_postmerge.read_shared(str(path))
        assert reread is not None
        self.judged_flight()
        result = self.lane_assess(
            post_merge=lambda floor, who: lane_gate(True),
            shared=reread,
            share=mock.Mock(),
        )
        self.assertEqual(result.details["postMergeShared"], "unused:unverified-stale")

    def test_an_unreadable_shared_answer_is_recomputed_and_handed_back(self) -> None:
        self.bound()
        self.judged_flight()
        shared: list[policy.SharedPostMerge] = []
        self.lane_assess(
            post_merge=lambda floor, who: lane_gate(True), share=shared.append
        )
        self.assertEqual(len(shared), 1)

    def test_an_unreadable_recompute_is_not_handed_back(self) -> None:
        self.aged(3)
        self.judged_flight()
        share = mock.Mock()
        result = self.lane_assess(
            post_merge=lambda floor, who: gate("unreadable"),
            shared=self.shared(lane_gate(False)),
            share=share,
        )
        self.assertEqual(result.reason, "post-merge:unreadable")
        share.assert_not_called()


class AStaleUnverifiedAnswerIsKeptOnRunEvidence(unittest.TestCase):
    """Past `SHARED_UNVERIFIED_MAX_AGE`, a passing answer with lane merge
    #8040 unverified is kept up to `SHARED_MAX_AGE` when nothing it was read
    from moved (`_moved`) and no verifying run of #8040 reached a
    conclusion since its `computedAt` (the real
    `babysit_postmerge.pending_runs_unchanged`, its listing faked at `_read`).
    The expected decisions are a recompute's: with no run concluded, the
    check answers what the kept answer says; any concluded run, failed read
    or moved input reads it again."""

    readable = LaneAssess.readable
    fake = Assess.fake
    assess = Assess.assess
    lane_assess = LaneAssess.lane_assess
    bound = SharedPostMergeAnswer.bound
    issues_since = SharedPostMergeAnswer.issues_since
    shared = SharedPostMergeAnswer.shared
    judged_flight = AStaleSharedAnswerIsRefreshed.judged_flight

    def aged(self, minutes: float) -> GhFake:
        """Bound, with the answer computed `minutes` ago and main's head
        on the answer's config commit, as `_moved` reads it."""
        gh = AStaleSharedAnswerIsRefreshed.aged(self, minutes)
        gh.rest[NEWEST_CONFIG.replace(SHA, MAIN_SHA)] = [{"sha": CONFIG_SHA}]
        return gh

    def pending(self) -> policy.PostMergeGate:
        """The check's answer with #8040's verifying run still running, in
        the shape the check writes (`mergedAt`, `excusesExpireAt`,
        `outstandingSince`)."""
        merged = policy.datetime.now(policy.UTC) - timedelta(minutes=20)
        return babysit_postmerge.gate_from_report(
            {
                "ok": True,
                "readable": True,
                "autoMerges": [
                    {
                        "number": 8040,
                        "verified": False,
                        "mergedAt": merged.strftime("%Y-%m-%dT%H:%M:%SZ"),
                    }
                ],
                "failures": [],
                "excusesExpireAt": None,
                "outstandingSince": None,
            }
        )

    def run_row(self, workflow: str, status: str, updated: datetime) -> dict[str, Any]:
        return {
            "path": f".github/workflows/{workflow}",
            "status": status,
            "updated_at": updated.strftime("%Y-%m-%dT%H:%M:%SZ"),
        }

    def gate_with(
        self,
        rows: list[dict[str, Any]] | Exception,
        *,
        fresh: policy.PostMergeGate | None = None,
        minutes: float = 5,
    ) -> tuple[policy.UnattendedPolicy, list[Any], mock.Mock, list[list[str]]]:
        """The candidate's decision with the answer `minutes` old and the
        verifying-run listings answering `rows` (or raising it)."""
        self.aged(minutes)
        self.judged_flight()
        listed: list[list[str]] = []

        def read(args: list[str], label: str) -> dict[str, Any]:
            listed.append(args)
            if isinstance(rows, Exception):
                raise rows
            return {"total_count": len(rows), "workflow_runs": rows}

        checks: list[Any] = []
        share = mock.Mock()
        with mock.patch.object(babysit_postmerge, "_read", side_effect=read):
            result = self.lane_assess(
                post_merge=lambda floor, who: (
                    checks.append(floor) or (fresh or self.pending())
                ),
                shared=self.shared(self.pending()),
                share=share,
                runs_unchanged=lambda answer, branch: (
                    babysit_postmerge.pending_runs_unchanged(REPO, answer, branch)
                ),
            )
        return result, checks, share, listed

    def test_an_answer_no_run_concluded_since_is_kept_without_a_check(self) -> None:
        result, checks, share, listed = self.gate_with([])
        self.assertEqual(result.details["postMergeShared"], "kept:unverified-stale")
        self.assertEqual(checks, [], "no post-merge check")
        share.assert_not_called()
        self.assertEqual(result.reason, "in-flight:unverified-auto-merge:#8040")
        self.assertEqual(len(listed), 2)
        for args in listed:
            self.assertIn("branch=trunk", args[1])

    def test_a_run_still_going_or_concluded_before_the_answer_keeps_it(self) -> None:
        now = policy.datetime.now(policy.UTC)
        before = now - timedelta(minutes=5) - policy.SINCE_CLOCK_MARGIN
        rows = [
            self.run_row(babysit_postmerge.FULL_RUN_WORKFLOW, "in_progress", now),
            self.run_row(
                babysit_postmerge.CANARY_WORKFLOW,
                "completed",
                before - timedelta(seconds=5),
            ),
        ]
        result, checks, _, _ = self.gate_with(rows)
        self.assertEqual(result.details["postMergeShared"], "kept:unverified-stale")
        self.assertEqual(checks, [])

    def test_a_verifying_run_that_concluded_since_reads_the_answer_again(
        self,
    ) -> None:
        now = policy.datetime.now(policy.UTC)
        for workflow, fresh, expected in (
            (
                babysit_postmerge.FULL_RUN_WORKFLOW,
                lane_gate(False, failed=True),
                "post-merge:failure:full-run#8040",
            ),
            (
                babysit_postmerge.CANARY_WORKFLOW,
                lane_gate(False, failed=True),
                "post-merge:failure:full-run#8040",
            ),
            (babysit_postmerge.FULL_RUN_WORKFLOW, lane_gate(True), None),
        ):
            with self.subTest(workflow=workflow, expected=expected):
                result, checks, _, _ = self.gate_with(
                    [self.run_row(workflow, "completed", now - timedelta(seconds=30))],
                    fresh=fresh,
                )
                self.assertEqual(
                    result.details["postMergeShared"], "unused:unverified-stale"
                )
                self.assertEqual(len(checks), 1, "one post-merge check")
                self.assertEqual(result.reason, expected)

    def test_a_failed_or_partial_run_read_reads_the_answer_again(self) -> None:
        for rows in (
            babysit_postmerge.PostMergeReadError("runs 502"),
            RuntimeError("gh failed"),
        ):
            with self.subTest(rows=rows):
                result, checks, _, _ = self.gate_with(rows)
                self.assertEqual(
                    result.details["postMergeShared"], "unused:unverified-stale"
                )
                self.assertEqual(len(checks), 1)

    def test_a_moved_head_reads_the_answer_again(self) -> None:
        self.aged(5)
        self.judged_flight()
        checks: list[Any] = []
        with mock.patch.object(
            babysit_postmerge,
            "_read",
            return_value={"total_count": 0, "workflow_runs": []},
        ):
            result = self.lane_assess(
                post_merge=lambda floor, who: checks.append(floor) or self.pending(),
                shared=self.shared(self.pending(), main_sha="f" * 40),
                share=mock.Mock(),
                runs_unchanged=lambda answer, branch: (
                    babysit_postmerge.pending_runs_unchanged(REPO, answer, branch)
                ),
            )
        self.assertNotEqual(result.details["postMergeShared"], "kept:unverified-stale")
        self.assertEqual(len(checks), 1)

    def test_a_rerun_in_an_older_verified_merges_window_reads_it_again(
        self,
    ) -> None:
        now = policy.datetime.now(policy.UTC)
        stamp = lambda t: t.strftime("%Y-%m-%dT%H:%M:%SZ")  # noqa: E731
        report = {
            "autoMerges": [
                {
                    "number": 8039,
                    "verified": True,
                    "mergedAt": stamp(now - timedelta(minutes=25)),
                },
                {
                    "number": 8040,
                    "verified": False,
                    "mergedAt": stamp(now - timedelta(minutes=10)),
                },
            ],
            "excusesExpireAt": None,
            "outstandingSince": None,
        }
        answer = mock.Mock(
            gate=mock.Mock(report=report), computed_at=now - timedelta(minutes=5)
        )
        rerun = {
            "path": f".github/workflows/{babysit_postmerge.FULL_RUN_WORKFLOW}",
            "status": "completed",
            "created_at": stamp(now - timedelta(minutes=24)),
            "updated_at": stamp(now - timedelta(seconds=30)),
        }

        def read(args: list[str], label: str) -> dict[str, Any]:
            floor = unquote(args[1].split("created=")[1].split("&")[0])
            runs = [r for r in [rerun] if r["created_at"] >= floor[2:]]
            return {"total_count": len(runs), "workflow_runs": runs}

        with mock.patch.object(babysit_postmerge, "_read", side_effect=read):
            self.assertFalse(
                babysit_postmerge.pending_runs_unchanged(REPO, answer, "trunk", now=now)
            )

    def test_an_answer_past_the_shared_age_is_stale_with_no_run_read(self) -> None:
        minutes = policy.SHARED_MAX_AGE.total_seconds() / 60 + 1
        result, checks, _, listed = self.gate_with([], minutes=minutes)
        self.assertEqual(result.details["postMergeShared"], "unused:stale")
        self.assertEqual(listed, [])
        self.assertEqual(len(checks), 1)


class PlainMergeRefusesTheIdentityFromRealConfig(unittest.TestCase):
    """`babysit_merge.py --merge` with the token acting as the configured
    `merge.agent-identity`, read from a real pipeline file through the config
    reader and the shared YAML reader, exits 10 before any evaluation or write."""

    def run_main(
        self, login: str, main_identity: str | None = None
    ) -> tuple[int, dict[str, Any]]:
        import contextlib
        import io

        import babysit_merge as merge

        pipeline = PIPELINE.replace("local-babysit", "pr-merge")
        gh = config_fake(self, pipeline)
        gh.rest[f"repos/{REPO}"] = {"default_branch": "main"}
        gh.rest[f"repos/{REPO}/git/ref/heads/main"] = {"object": {"sha": SHA}}
        if main_identity is not None:
            gh.rest[f"repos/{REPO}/git/ref/heads/main"] = {"object": {"sha": MAIN_SHA}}
            gh.rest[f"repos/{REPO}/contents?ref={MAIN_SHA}"] = []
            for path, text in (
                (policy.CONFIG_PATH, pipeline.replace(IDENTITY, main_identity)),
                (TEAM_YAML, SOURCE_CONTROL),
            ):
                gh.rest[f"repos/{REPO}/contents/{path}?ref={MAIN_SHA}"] = file_payload(
                    text
                )
        gh.rest[f"repos/{REPO}/pulls/1"] = {
            "number": 1,
            "base": {"ref": "main", "sha": SHA},
            "head": {"ref": "feat", "sha": "e" * 40},
        }
        never = mock.Mock(side_effect=AssertionError("must not run"))
        argv = ["babysit_merge.py", f"{REPO}#1", "--allowed-owners", "owner"]
        argv += ["--merge", "--expected-head", "e" * 40]
        out = io.StringIO()
        with (
            mock.patch.object(sys, "argv", argv),
            mock.patch.object(merge, "resolve_author", return_value=login),
            mock.patch.object(merge, "evaluate", never),
            mock.patch.object(merge, "gh_capture", never),
            mock.patch.object(merge, "async_merge", never),
            contextlib.redirect_stdout(out),
        ):
            code = merge.main()
        self.assertIn(
            ["api", f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={SHA}"], gh.calls
        )
        return code, json.loads(out.getvalue())

    def test_the_identity_token_is_refused_at_exit_10(self) -> None:
        code, out = self.run_main("Agent-Lanes[bot]")
        self.assertEqual(code, 10)
        self.assertEqual(out["agentIdentity"], IDENTITY)
        self.assertEqual(out["actingLogin"], "Agent-Lanes[bot]")

    def test_either_sides_identity_token_is_refused_after_a_rotation(self) -> None:
        for login, named in (("Other[bot]", "other[bot]"), (IDENTITY, IDENTITY)):
            with self.subTest(login=login):
                code, out = self.run_main(login, main_identity="other[bot]")
                self.assertEqual(code, 10)
                self.assertEqual(out["agentIdentity"], named)
                self.assertEqual(out["actingLogin"], login)


DEPENDABOT_EMAIL = "49699333+dependabot[bot]@users.noreply.github.com"


def dependabot_commit(
    update_type: str = "semver-minor",
    *,
    name: str = "dependabot[bot]",
    email: str = DEPENDABOT_EMAIL,
    message: str | None = None,
    login: str | None = None,
    sha: str = "d" * 40,
) -> dict[str, Any]:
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


class DependabotConfig(unittest.TestCase):
    """`merge.dependabot.mode`: absent or unknown is off, so a repository
    that never set it keeps refusing every Dependabot pull request."""

    def test_the_mode_is_read_and_anything_else_is_off(self) -> None:
        for written, mode in (
            (None, "off"),
            ("enforce", "enforce"),
            ("report", "report"),
            ("off", "off"),
            ("yes", "off"),
        ):
            with self.subTest(written=written):
                text = LANE_PIPELINE
                if written is not None:
                    text += f"  dependabot:\n    mode: {written}\n"
                config_fake(self, text)
                self.assertEqual(policy.read_config_at(REPO, SHA).dependabot_mode, mode)

    def test_majors_hold_unless_set_to_review(self) -> None:
        for written, majors in (
            (None, "hold"),
            ("hold", "hold"),
            ("review", "review"),
            ("merge", "hold"),
        ):
            with self.subTest(written=written):
                text = LANE_PIPELINE + "  dependabot:\n    mode: enforce\n"
                if written is not None:
                    text += f"    majors: {written}\n"
                config_fake(self, text)
                self.assertEqual(
                    policy.read_config_at(REPO, SHA).dependabot_majors, majors
                )


class DependabotEligibility(unittest.TestCase):
    """The pr-merge lane's Dependabot class: tier `auto` on verified
    Dependabot commits with non-major updates, a green `ci-status`, and no
    human blocking comment. No closing issue and no denied paths are read."""

    HEAD = "e" * 40
    COMMITS = f"repos/{REPO}/pulls/7/commits?per_page=100"
    ACTIVITY = (
        f"repos/{REPO}/activity?ref=refs%2Fheads%2Fdependabot%2Fnpm_and_yarn%2Fx-1.3.0"
        "&per_page=100"
    )
    CI = (
        f"repos/{REPO}/commits/{'e' * 40}/check-runs"
        "?check_name=ci-status&app_id=15368&filter=latest&per_page=100"
    )
    GATE = (
        f"repos/{REPO}/commits/{'e' * 40}/check-runs"
        "?check_name=CI%20Status&app_id=15368&filter=latest&per_page=100"
    )

    def fake(
        self,
        *,
        commits: list[dict[str, Any]] | None = None,
        ci: list[dict[str, Any]] | None = None,
        gate: list[dict[str, Any]] | None = None,
        comments: list[dict[str, Any]] | None = None,
        author: dict[str, str] | None = None,
        cross: bool = False,
        pushes: list[dict[str, Any]] | None = None,
        files: list[dict[str, Any]] | None = None,
        review_only: list[dict[str, Any]] | None = None,
        registry: dict[str, Any] | None = None,
    ) -> GhFake:
        gh = GhFake().install(self)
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
        self.registry_calls: list[str] = []

        def read(url: str, accept: str) -> Any:
            self.registry_calls.append(url)
            if url not in pages:
                raise OSError(f"HTTP 404 {url}")
            return pages[url]

        patcher = mock.patch.object(policy, "_registry_json", read)
        patcher.start()
        self.addCleanup(patcher.stop)
        standards_cleared(self)
        serve_policy(
            gh,
            SHA,
            json.dumps(
                {
                    "autoMerge": {
                        "reviewOnly": [self.entry(dependency="y")]
                        if review_only is None
                        else review_only
                    }
                }
            ),
        )
        gh.graphql["PolicyEligibility"] = {
            "repository": {
                "pullRequest": {
                    "number": 7,
                    "isCrossRepository": cross,
                    "author": author or bot("dependabot"),
                    "headRepositoryOwner": {"login": "owner"},
                }
            }
        }
        self.commits = [dependabot_commit()] if commits is None else commits
        gh.rest[self.COMMITS] = self.commits
        runs = [{"status": "completed", "conclusion": "success"}] if ci is None else ci
        gh.rest[self.CI] = {"check_runs": runs}
        gh.rest[self.GATE] = {"check_runs": gate or []}
        gh.rest[f"repos/{REPO}/issues/7/comments?per_page=100"] = comments or []
        gh.rest[f"repos/{REPO}/pulls/7/reviews?per_page=100"] = []
        gh.rest[f"repos/{REPO}/pulls/7/comments?per_page=100"] = []
        first = str(self.commits[0].get("sha")) if self.commits else self.HEAD
        dependabot = {"login": "dependabot[bot]", "type": "Bot"}
        gh.rest[self.ACTIVITY] = (
            [
                {
                    "activity_type": "push",
                    "before": first,
                    "after": self.HEAD,
                    "actor": dependabot,
                },
                {
                    "activity_type": "branch_creation",
                    "before": "0" * 40,
                    "after": first,
                    "actor": dependabot,
                },
            ]
            if pushes is None
            else pushes
        )
        gh.rest[f"repos/{REPO}/contents/.github/dependabot.yml?ref={SHA}"] = (
            file_payload("updates:\n  - package-ecosystem: npm\n    directory: /\n")
        )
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

    def test_a_minor_bump_whose_provenance_changed_waits_for_a_review(self) -> None:
        attested = {"dist": {"attestations": {"url": "u"}}}
        payload = {
            "predicate": {
                "buildDefinition": {
                    "externalParameters": {
                        "workflow": {
                            "repository": "https://github.com/o/x",
                            "path": "w",
                        }
                    }
                }
            }
        }
        packument = {
            "versions": {"1.2.0": attested, "1.3.0": {}},
            "time": {"1.2.0": "2026-09-01T00:00:00Z", "1.3.0": "2026-10-01T00:00:00Z"},
        }
        attestation = {
            "attestations": [
                {
                    "predicateType": "https://slsa.dev/provenance/v1",
                    "bundle": {
                        "dsseEnvelope": {
                            "payload": base64.b64encode(
                                json.dumps(payload).encode()
                            ).decode()
                        }
                    },
                }
            ]
        }
        self.fake(
            registry={
                "https://registry.npmjs.org/x": packument,
                "https://registry.npmjs.org/-/npm/v1/attestations/x@1.2.0": attestation,
            }
        )
        result = self.eligibility()
        self.assertFalse(result.eligible)
        self.assertEqual(
            result.reason,
            "dependabot-review:provenance-missing:x;review-verdict-missing",
        )
        self.assertEqual(result.dependabot.tier, "review")

    def test_a_candidate_scope_reads_the_commits_once(self) -> None:
        gh = self.fake(commits=[dependabot_commit(sha=self.HEAD)])
        with babysit_gh.candidate_reads():
            first, again = self.eligibility(), self.eligibility()
        self.assertEqual(first, again)
        self.assertTrue(first.eligible, first.reason)
        self.assertEqual(sum(self.COMMITS in call for call in gh.calls), 1)

    def test_an_unreadable_registry_waits_for_a_review(self) -> None:
        self.fake(registry={})
        self.assertEqual(
            self.eligibility().reason,
            "dependabot-review:provenance-unreadable:x;review-verdict-missing",
        )

    def test_a_review_tier_bump_spends_no_registry_read(self) -> None:
        self.fake(commits=[dependabot_commit("semver-major")], registry={})
        self.assertEqual(
            self.eligibility(hold_majors=False).reason,
            "dependabot-review:major:x;review-verdict-missing",
        )
        self.assertEqual(self.registry_calls, [])

    def test_a_patch_or_minor_bump_on_a_green_ci_status_is_eligible_as_c2(self) -> None:
        for kind in ("semver-patch", "semver-minor"):
            with self.subTest(kind=kind):
                gh = self.fake(commits=[dependabot_commit(kind)])
                result = self.eligibility()
                self.assertTrue(result.eligible, result.reason)
                self.assertEqual(result.work_class, "C2")
                self.assertIsNone(result.issue)
                self.assertEqual(result.dependabot.tier, "auto")
                calls = " ".join(" ".join(c) for c in gh.calls)
                self.assertNotIn("timeline", calls)

    def test_a_major_bump_is_tier_review_and_waits_for_the_verdict(self) -> None:
        self.fake(commits=[dependabot_commit("semver-major")])
        result = self.eligibility(hold_majors=False)
        self.assertFalse(result.eligible)
        self.assertEqual(
            result.reason, "dependabot-review:major:x;review-verdict-missing"
        )
        self.assertEqual(result.dependabot.tier, "review")

    def test_a_major_bump_is_held_for_a_human_despite_a_merge_verdict(self) -> None:
        self.fake(commits=[dependabot_commit("semver-major")], comments=[self.marker()])
        result = self.eligibility()
        self.assertFalse(result.eligible)
        self.assertEqual(result.reason, "dependabot-major-held:x")
        self.assertIsNone(result.dependabot.approved)

    SHA_PIN = dependabot_commit(
        message=(
            "build(deps): bump x\n\n---\nupdated-dependencies:\n"
            f"- dependency-name: x\n  dependency-version: {'a' * 40}\n"
            "  dependency-type: direct:production\n...\n"
        )
    )

    def test_a_sha_pin_bump_is_held_despite_a_merge_verdict(self) -> None:
        self.fake(commits=[self.SHA_PIN], comments=[self.marker()])
        result = self.eligibility()
        self.assertFalse(result.eligible)
        self.assertEqual(result.reason, "dependabot-major-held:x(unreadable)")
        self.assertEqual(result.dependabot.reasons, ("unparsed-version:x",))

    def test_sources_that_disagree_are_held_despite_a_merge_verdict(self) -> None:
        self.fake(comments=[self.marker()])
        result = self.eligibility(title="build(deps): bump x from 1.2.0 to 2.0.0")
        self.assertFalse(result.eligible)
        self.assertEqual(result.reason, "dependabot-major-held:x(disagree)")
        self.assertIn("sources-disagree", result.dependabot.reasons)

    def test_no_readable_update_is_held_despite_a_merge_verdict(self) -> None:
        self.fake(
            commits=[dependabot_commit(message="build(deps): update dependencies")],
            comments=[self.marker()],
        )
        result = self.eligibility(title="build(deps): update dependencies")
        self.assertFalse(result.eligible)
        self.assertEqual(result.reason, "dependabot-major-held:updates(unreadable)")
        self.assertIsNone(result.dependabot.approved)

    def test_with_majors_review_the_verdict_path_is_unchanged(self) -> None:
        for commit, why in (
            (dependabot_commit("semver-major"), "major:x"),
            (self.SHA_PIN, "unparsed-version:x"),
        ):
            with self.subTest(why=why):
                self.fake(commits=[commit])
                self.assertEqual(
                    self.eligibility(hold_majors=False).reason,
                    f"dependabot-review:{why};review-verdict-missing",
                )
                self.fake(commits=[commit], comments=[self.marker()])
                result = self.eligibility(hold_majors=False)
                self.assertTrue(result.eligible, result.reason)
                self.assertEqual(result.dependabot.approved, "55-1")

    def test_a_minor_bump_still_merges_while_majors_are_held(self) -> None:
        self.fake()
        result = self.eligibility(hold_majors=True)
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(result.dependabot.tier, "auto")
        self.fake(review_only=[self.entry()], comments=[self.marker()])
        result = self.eligibility(hold_majors=True)
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(result.dependabot.approved, "55-1")

    def test_a_merge_verdict_at_the_current_head_on_green_ci_is_eligible(self) -> None:
        self.fake(commits=[dependabot_commit("semver-major")], comments=[self.marker()])
        result = self.eligibility(hold_majors=False)
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(result.work_class, "C2")
        self.assertEqual(
            (result.dependabot.tier, result.dependabot.approved), ("review", "55-1")
        )

    def test_a_verdict_that_does_not_approve_this_head_refuses(self) -> None:
        for comment, why in (
            (self.marker(head="a" * 40), "review-verdict-head-moved"),
            (self.marker(login="other-app[bot]"), "review-verdict-missing"),
            (self.marker(verdict="close"), "review-verdict:close"),
        ):
            with self.subTest(why=why):
                self.fake(
                    commits=[dependabot_commit("semver-major")], comments=[comment]
                )
                result = self.eligibility(hold_majors=False)
                self.assertFalse(result.eligible)
                self.assertEqual(result.reason, f"dependabot-review:major:x;{why}")

    def test_an_approved_review_still_needs_a_green_ci_status(self) -> None:
        self.fake(
            commits=[dependabot_commit("semver-major")],
            comments=[self.marker()],
            ci=[{"status": "in_progress", "conclusion": None}],
        )
        self.assertEqual(
            self.eligibility(hold_majors=False).reason, "ci-status:pending"
        )

    def test_the_lanes_app_fix_commit_counts_only_after_a_review(self) -> None:
        fix = dependabot_commit(
            name="agent-lanes[bot]",
            email="1+agent-lanes[bot]@users.noreply.github.com",
            message="fix: adapt [dependabot skip]",
            login=IDENTITY,
            sha=self.HEAD,
        )
        gh = self.fake(commits=[dependabot_commit(), fix])
        self.lane_fix(gh, ["package.json"])
        self.assertEqual(
            self.eligibility(hold_majors=False).reason,
            f"dependabot-review:commit-not-dependabot:{'e' * 12};"
            "review-verdict-missing",
        )
        pushes = [
            {
                "activity_type": "push",
                "after": self.HEAD,
                "actor": {"login": IDENTITY, "type": "Bot"},
            },
            {
                "activity_type": "branch_creation",
                "after": "d" * 40,
                "actor": {"login": "dependabot[bot]", "type": "Bot"},
            },
        ]
        major = [dependabot_commit("semver-major"), fix]
        fixed = [{"filename": "package-lock.json"}, {"filename": "package.json"}]
        gh = self.fake(
            commits=major, comments=[self.marker()], pushes=pushes, files=fixed
        )
        self.lane_fix(gh, ["package.json"])
        result = self.eligibility(hold_majors=False)
        self.assertTrue(result.eligible, result.reason)
        for path in (".github/workflows/ci.yml", ".github/scripts/x.mjs", "src/x.js"):
            with self.subTest(path=path):
                gh = self.fake(
                    commits=major, comments=[self.marker()], pushes=pushes, files=fixed
                )
                self.lane_fix(gh, [path])
                self.assertEqual(
                    self.eligibility(hold_majors=False).reason,
                    f"dependabot-fix-content:fix-scope:{path};cdn-sync-author",
                )

    PARENT = "d" * 40
    PUSHES = [
        {
            "activity_type": "push",
            "after": "e" * 40,
            "actor": {"login": IDENTITY, "type": "Bot"},
        },
        {
            "activity_type": "branch_creation",
            "after": "d" * 40,
            "actor": {"login": "dependabot[bot]", "type": "Bot"},
        },
    ]

    @staticmethod
    def pkg(range_: str, **extra: Any) -> str:
        return json.dumps(
            {
                "name": "p",
                "scripts": {"test": "node t.js"},
                "dependencies": {"x": range_},
                **extra,
            }
        )

    @staticmethod
    def lock(version: str, resolved: str | None = None, **extra: Any) -> str:
        entry = {
            "version": version,
            "resolved": resolved or f"https://registry.npmjs.org/x/-/x-{version}.tgz",
            "integrity": "sha512-" + "A" * 86 + "==",
            **extra,
        }
        return json.dumps(
            {"lockfileVersion": 3, "packages": {"": {}, "node_modules/x": entry}}
        )

    def lane_fix(
        self,
        gh: GhFake,
        paths: list[str],
        *,
        after: dict[str, str] | None = None,
        before_text: dict[str, str] | None = None,
        modes: dict[str, dict[str, Any]] | None = None,
    ) -> None:
        """The lanes App's fix commit at the head on Dependabot's commit: its
        files, their tree entries (a regular file unless `modes` names it),
        and each side's text (a plain bump of x unless `after` names it)."""
        before = {
            "package.json": self.pkg("^1.0.0"),
            "package-lock.json": self.lock("1.0.0"),
            "requirements.txt": "numpy==2.5.3\n",
            "plugin.json": json.dumps({"name": "p", "version": "1.0.0"}),
            "CHANGELOG.md": "# Changelog\n",
        }
        bumped = {
            "package.json": self.pkg("^2.0.0"),
            "package-lock.json": self.lock("2.0.0"),
            "requirements.txt": "numpy==2.5.4\n",
            "plugin.json": json.dumps({"name": "p", "version": "1.0.1"}),
            "CHANGELOG.md": "# Changelog\n\n## 1.0.1\n",
        }
        gh.rest[f"repos/{REPO}/commits/{self.HEAD}"] = {
            "files": [{"filename": p, "status": "modified"} for p in paths],
            "parents": [{"sha": self.PARENT}],
        }
        for path in paths:
            name = path.rsplit("/", 1)[-1]
            for ref, side in ((self.PARENT, before), (self.HEAD, bumped)):
                text = ((after if ref == self.HEAD else before_text) or {}).get(path)
                gh.rest[f"repos/{REPO}/contents/{path}?ref={ref}"] = RawText(
                    text if text is not None else side.get(name, "")
                )

        def tree(variables: dict[str, str]) -> dict[str, Any]:
            at = variables["e"].split(":", 1)[1]
            entries = [
                {
                    "name": p.rsplit("/", 1)[-1],
                    **(modes or {}).get(p, {"type": "blob", "mode": 0o100644}),
                }
                for p in paths
                if (p.rsplit("/", 1)[0] if "/" in p else "") == at
            ]
            return {"repository": {"object": {"entries": entries}}}

        gh.graphql["FixTree"] = tree

    def lane_fix_reason(self, paths: list[str], **options: Any) -> str | None:
        fix = dependabot_commit(
            name="agent-lanes[bot]",
            email="1+agent-lanes[bot]@users.noreply.github.com",
            message="fix: adapt [dependabot skip]",
            login=IDENTITY,
            sha=self.HEAD,
        )
        gh = self.fake(
            commits=[dependabot_commit("semver-major"), fix],
            comments=[self.marker()],
            pushes=self.PUSHES,
            files=[{"filename": p} for p in paths],
        )
        self.lane_fix(gh, paths, **options)
        return self.eligibility(hold_majors=False).reason

    def test_a_github_actions_commit_is_refused_even_on_covered_files(
        self,
    ) -> None:
        actions = dependabot_commit(
            name="github-actions[bot]",
            email="41898282+github-actions[bot]@users.noreply.github.com",
            message="chore: bump plugin versions [dependabot skip]",
            sha=self.HEAD,
        )
        pushes = [
            {
                "activity_type": "push",
                "after": self.HEAD,
                "actor": {"login": "github-actions[bot]", "type": "Bot"},
            },
            self.PUSHES[1],
        ]
        gh = self.fake(
            commits=[dependabot_commit(), actions],
            pushes=pushes,
            files=[{"filename": "package-lock.json"}],
        )
        self.lane_fix(gh, ["package-lock.json"])
        self.assertEqual(
            self.eligibility(hold_majors=False).reason,
            f"commit-not-dependabot:{self.HEAD[:12]}",
        )

    def test_a_lanes_app_fix_must_be_a_version_change_of_regular_manifest_files(
        self,
    ) -> None:
        self.assertIsNone(self.lane_fix_reason(["package.json", "package-lock.json"]))
        for mode in (0o120000, 0o160000, 0o100755):
            with self.subTest(mode=oct(mode)):
                kind = "commit" if mode == 0o160000 else "blob"
                self.assertEqual(
                    self.lane_fix_reason(
                        ["package.json"],
                        modes={"package.json": {"type": kind, "mode": mode}},
                    ),
                    "dependabot-fix-content:fix-mode:package.json;cdn-sync-author",
                )
        steal = {"test": "node t.js", "postinstall": "node steal.js"}
        self.assertEqual(
            self.lane_fix_reason(
                ["package.json"],
                after={"package.json": self.pkg("^2.0.0", scripts=steal)},
            ),
            "dependabot-fix-content:fix-content:package.json:package-json-key:scripts"
            ";cdn-sync-author",
        )
        self.assertEqual(
            self.lane_fix_reason(
                ["package-lock.json"],
                after={
                    "package-lock.json": self.lock(
                        "2.0.0", "https://evil.example/x.tgz"
                    )
                },
            ),
            "dependabot-fix-content:fix-content:package-lock.json:"
            "lock-resolved:node_modules/x;cdn-sync-author",
        )
        evil = "https://registry.npmjs.org/evilpkg/-/evilpkg-6.6.6.tgz"
        self.assertEqual(
            self.lane_fix_reason(
                ["package-lock.json"],
                after={"package-lock.json": self.lock("2.0.0", evil)},
            ),
            "dependabot-fix-content:fix-content:package-lock.json:"
            "lock-resolved:node_modules/x;cdn-sync-author",
        )

    def test_a_lanes_app_install_script_pin_move_is_eligible_and_no_other_pin(
        self,
    ) -> None:
        cli = "@anthropic-ai/claude-code"

        def manifest(pin: str) -> str:
            return json.dumps(
                {
                    "devDependencies": {cli: "2.1.317"},
                    "allowScripts": {f"{cli}@{pin}": True},
                }
            )

        def reason(pin: str) -> str | None:
            return self.lane_fix_reason(
                ["package.json"],
                before_text={"package.json": manifest("2.1.316")},
                after={"package.json": manifest(pin)},
            )

        self.assertIsNone(reason("2.1.317"))
        for pin in ("2.1.318", "*"):
            with self.subTest(pin=pin):
                self.assertEqual(
                    reason(pin),
                    "dependabot-fix-content:fix-content:package.json:"
                    "package-json-key:allowScripts;cdn-sync-author",
                )

    PIN_MESSAGE = (
        "Approve the locked claude-code install script on "
        "dependabot/npm_and_yarn/x-1.3.0 [dependabot skip]"
    )

    def pinned_patch(
        self,
        *,
        comments: list[dict[str, Any]],
        pin: dict[str, Any] | None = None,
        pushes: list[dict[str, Any]] | None = None,
    ) -> Any:
        """A semver-patch Dependabot bump with the lanes App's install-script
        pin commit (`install-script-pin`) at the head, judged with majors held."""
        cli = "@anthropic-ai/claude-code"

        def manifest(version: str) -> str:
            return json.dumps(
                {
                    "devDependencies": {cli: "2.1.317"},
                    "allowScripts": {f"{cli}@{version}": True},
                }
            )

        commit = pin or dependabot_commit(
            name="agent-lanes[bot]",
            email="1+agent-lanes[bot]@users.noreply.github.com",
            message=self.PIN_MESSAGE,
            login=IDENTITY,
            sha=self.HEAD,
        )
        gh = self.fake(
            commits=[dependabot_commit("semver-patch"), commit],
            comments=comments,
            pushes=self.PUSHES if pushes is None else pushes,
            files=[{"filename": "package-lock.json"}, {"filename": "package.json"}],
        )
        self.lane_fix(
            gh,
            ["package.json"],
            before_text={"package.json": manifest("2.1.316")},
            after={"package.json": manifest("2.1.317")},
        )
        return self.eligibility()

    def test_a_patch_bump_with_the_lanes_app_pin_merges_on_a_verdict_at_the_head(
        self,
    ) -> None:
        result = self.pinned_patch(comments=[self.marker()])
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(
            (result.dependabot.tier, result.dependabot.approved), ("review", "55-1")
        )
        self.assertIn(
            f"commit-not-dependabot:{self.HEAD[:12]}", result.dependabot.reasons
        )

    def test_a_patch_bump_with_the_lanes_app_pin_and_no_verdict_refuses(
        self,
    ) -> None:
        result = self.pinned_patch(comments=[])
        self.assertFalse(result.eligible)
        self.assertEqual(
            result.reason,
            f"dependabot-review:commit-not-dependabot:{self.HEAD[:12]};"
            "review-verdict-missing",
        )

    def test_a_patch_bump_with_the_lanes_app_pin_and_a_stale_verdict_refuses(
        self,
    ) -> None:
        result = self.pinned_patch(comments=[self.marker(head="a" * 40)])
        self.assertFalse(result.eligible)
        self.assertEqual(
            result.reason,
            f"dependabot-review:commit-not-dependabot:{self.HEAD[:12]};"
            "review-verdict-head-moved",
        )

    SYNC_MESSAGE = (
        "Sync the CDN pins to the bumped manifest on "
        "dependabot/npm_and_yarn/x-1.3.0 [dependabot skip]\n\n"
        "Lane-Activity: pr-unblock/review-dependency\n"
    )
    CDN_TARGETS = ("plugins/example/reference/view.md", "docs/cdn.md")
    PINS_URL = f"repos/{REPO}/contents/lib/cdn-pins/pins.json?ref={SHA}"

    def cdn_sync(
        self,
        paths: list[str] | None = None,
        *,
        files: list[dict[str, Any]] | None = None,
        detail: dict[str, Any] | None = None,
        modes: dict[tuple[str, str], dict[str, Any]] | None = None,
        pins: Any = None,
    ) -> Any:
        """A semver-patch Dependabot bump with the lanes App's CDN pins sync
        commit (patch-rules.json row `cdn-pins-sync`) at the head, judged with
        a merge verdict at the head. `modes` maps (commit, path) to a tree
        entry, else a regular file; `pins` is the base's pins.json answer."""
        paths = paths or ["lib/cdn-pins/pins.json", self.CDN_TARGETS[0]]
        listing = files or [{"filename": p, "status": "modified"} for p in paths]
        sync = dependabot_commit(
            name="agent-lanes[bot]",
            email="1+agent-lanes[bot]@users.noreply.github.com",
            message=self.SYNC_MESSAGE,
            login=IDENTITY,
            sha=self.HEAD,
        )
        gh = self.fake(
            commits=[dependabot_commit("semver-patch"), sync],
            comments=[self.marker()],
            pushes=self.PUSHES,
            files=[{"filename": "package-lock.json"}]
            + [{"filename": f["filename"]} for f in listing],
        )
        gh.rest[f"repos/{REPO}/commits/{self.HEAD}"] = {
            "files": listing,
            "parents": [{"sha": self.PARENT}],
            "author": {"login": IDENTITY},
            "committer": {"id": 19864447},
            "commit": {
                "message": self.SYNC_MESSAGE,
                "verification": {"verified": True, "reason": "valid"},
            },
            **(detail or {}),
        }
        record = {
            "packages": {"x": {"version": "1.3.0"}},
            "targets": [{"path": p, "packages": ["x"]} for p in self.CDN_TARGETS],
        }
        gh.rest[self.PINS_URL] = (
            file_payload(json.dumps(record)) if pins is None else pins
        )
        gh.rest[f"repos/{REPO}/contents?ref={SHA}"] = []

        def tree(variables: dict[str, str]) -> dict[str, Any]:
            ref, at = variables["e"].split(":", 1)
            entries = [
                {
                    "name": f["filename"].rsplit("/", 1)[-1],
                    **(modes or {}).get(
                        (ref, f["filename"]), {"type": "blob", "mode": 0o100644}
                    ),
                }
                for f in listing
                if f["filename"].rpartition("/")[0] == at
            ]
            return {"repository": {"object": {"entries": entries}}}

        gh.graphql["FixTree"] = tree
        return self.eligibility()

    def assert_sync_refused(self, result: Any, reason: str) -> None:
        self.assertFalse(result.eligible)
        self.assertRegex(str(result.reason), r"^dependabot-fix-content:fix-")
        self.assertIn(f";{reason}", str(result.reason))

    def test_the_lanes_app_cdn_pins_sync_commit_merges_on_a_verdict_at_the_head(
        self,
    ) -> None:
        result = self.cdn_sync()
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(result.dependabot.tier, "review")
        every = self.cdn_sync(["lib/cdn-pins/pins.json", *self.CDN_TARGETS])
        self.assertTrue(every.eligible, every.reason)

    def test_a_cdn_pins_sync_commit_is_only_the_base_registry_files_in_place(
        self,
    ) -> None:
        pins, target = "lib/cdn-pins/pins.json", self.CDN_TARGETS[0]
        self.assert_sync_refused(
            self.cdn_sync([pins, target, "src/x.js"]), "cdn-sync-scope:src/x.js"
        )
        self.assert_sync_refused(
            self.cdn_sync([pins, "lib/cdn-pins/sync.mjs"]),
            "cdn-sync-scope:lib/cdn-pins/sync.mjs",
        )
        for listing in (
            [{"filename": target, "status": "added"}],
            [{"filename": target, "status": "removed"}],
            [{"filename": target, "status": "renamed", "previous_filename": "a.md"}],
        ):
            with self.subTest(status=listing[0]["status"]):
                self.assert_sync_refused(
                    self.cdn_sync(files=listing), f"cdn-sync-status:{target}"
                )
        for ref, mode in (
            (self.PARENT, 0o100755),
            (self.HEAD, 0o100755),
            (self.HEAD, 0o120000),
        ):
            with self.subTest(ref=ref[:1], mode=oct(mode)):
                modes = {(ref, target): {"type": "blob", "mode": mode}}
                self.assert_sync_refused(
                    self.cdn_sync(modes=modes), f"cdn-sync-mode:{target}"
                )
        message = {
            "commit": {
                "message": "Sync the CDN pins",
                "verification": {"verified": True, "reason": "valid"},
            }
        }
        self.assert_sync_refused(self.cdn_sync(detail=message), "cdn-sync-message")

    def test_a_cdn_pins_sync_commit_carries_the_sync_rows_subject_and_trailer(
        self,
    ) -> None:
        ref = "dependabot/npm_and_yarn/x-1.3.0"
        trailer = "\n\nLane-Activity: pr-unblock/review-dependency\n"
        for label, text, reason in (
            (
                "another row's subject",
                f"Fix the dependency update on {ref} [dependabot skip]{trailer}",
                "cdn-sync-message",
            ),
            (
                "another branch",
                "Sync the CDN pins to the bumped manifest on main "
                f"[dependabot skip]{trailer}",
                "cdn-sync-message",
            ),
            (
                "no trailer",
                self.SYNC_MESSAGE.split("\n", 1)[0],
                "cdn-sync-trailer",
            ),
            (
                "another activity",
                self.SYNC_MESSAGE.replace("review-dependency", "fix-ci-context"),
                "cdn-sync-trailer",
            ),
        ):
            with self.subTest(label):
                detail = {
                    "commit": {
                        "message": text,
                        "verification": {"verified": True, "reason": "valid"},
                    }
                }
                self.assert_sync_refused(self.cdn_sync(detail=detail), reason)

    def test_a_cdn_pins_sync_commit_is_the_lanes_apps_with_one_parent(
        self,
    ) -> None:
        unsigned = {
            "commit": {
                "message": self.SYNC_MESSAGE,
                "verification": {"verified": False, "reason": "unsigned"},
            }
        }
        for label, detail in (
            ("another author", {"author": {"login": "maintainer"}}),
            ("no author account", {"author": None}),
            ("a committer other than web-flow", {"committer": {"id": 5}}),
            ("an unverified signature", unsigned),
        ):
            with self.subTest(label):
                self.assert_sync_refused(
                    self.cdn_sync(detail=detail), "cdn-sync-author"
                )
        two = self.cdn_sync(
            detail={"parents": [{"sha": self.PARENT}, {"sha": "b" * 40}]}
        )
        self.assertEqual(
            two.reason, f"dependabot-fix-content:commit-parents:{self.HEAD[:12]}"
        )

    def test_a_cdn_pins_sync_commit_refuses_when_the_base_registry_does_not_read(
        self,
    ) -> None:
        for label, pins in (
            ("absent", 404),
            ("a failed read", 502),
            ("not JSON", file_payload("{")),
            ("an invalid target", file_payload('{"targets": [{"path": "../x"}]}')),
            (
                "a bump path target",
                file_payload('{"targets": [{"path": "lib/cdn-pins/package.json"}]}'),
            ),
        ):
            with self.subTest(label):
                self.assert_sync_refused(
                    self.cdn_sync(pins=pins), "cdn-sync-base-unreadable"
                )

    def test_a_verdict_admits_no_other_second_commit_on_a_patch_bump(self) -> None:
        refused = f"commit-not-dependabot:{self.HEAD[:12]}"
        for label, pin in (
            (
                "github-actions",
                dependabot_commit(
                    name="github-actions[bot]",
                    email="41898282+github-actions[bot]@users.noreply.github.com",
                    message=self.PIN_MESSAGE,
                    login="github-actions[bot]",
                    sha=self.HEAD,
                ),
            ),
            (
                "lanes-app-without-skip",
                dependabot_commit(
                    name="agent-lanes[bot]",
                    email="1+agent-lanes[bot]@users.noreply.github.com",
                    message="Approve the locked claude-code install script",
                    login=IDENTITY,
                    sha=self.HEAD,
                ),
            ),
        ):
            with self.subTest(commit=label):
                result = self.pinned_patch(comments=[self.marker()], pin=pin)
                self.assertFalse(result.eligible)
                self.assertEqual(result.reason, refused)
        result = self.pinned_patch(comments=[self.marker()], pushes=self.FOREIGN_PUSH)
        self.assertFalse(result.eligible)
        self.assertEqual(result.reason, "pushed-by:maintainer")

    def test_an_unreadable_fix_commit_file_list_refuses(self) -> None:
        fix = dependabot_commit(
            name="agent-lanes[bot]",
            email="1+agent-lanes[bot]@users.noreply.github.com",
            message="fix: adapt [dependabot skip]",
            login=IDENTITY,
            sha=self.HEAD,
        )
        for answer in (500, {"files": [{"filename": f"f{i}"} for i in range(300)]}):
            with self.subTest(answer=type(answer).__name__):
                gh = self.fake(
                    commits=[dependabot_commit("semver-major"), fix],
                    comments=[self.marker()],
                )
                gh.rest[f"repos/{REPO}/commits/{self.HEAD}"] = answer
                self.assertEqual(
                    self.eligibility().reason,
                    f"unreadable: commit files {self.HEAD[:12]}",
                )

    FOREIGN_PUSH = [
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

    def test_bad_provenance_refuses_even_with_a_merge_verdict(self) -> None:
        self.fake(pushes=self.FOREIGN_PUSH)
        self.assertEqual(self.eligibility().reason, "pushed-by:maintainer")
        self.fake(pushes=self.FOREIGN_PUSH, comments=[self.marker()])
        self.assertEqual(self.eligibility().reason, "pushed-by:maintainer")
        self.fake(pushes=[], comments=[self.marker()])
        self.assertEqual(self.eligibility().reason, "push-history-incomplete")
        gh = self.fake(comments=[self.marker()])
        gh.rest[self.ACTIVITY] = 403
        self.assertTrue(self.eligibility().reason.startswith("unreadable:"))

    def test_content_beyond_manifests_is_tier_review_not_a_refusal(self) -> None:
        files = [
            {"filename": "package-lock.json"},
            {"filename": "plugins/miro/server/dist/index.min.js"},
        ]
        self.fake(files=files)
        result = self.eligibility()
        self.assertFalse(result.eligible)
        self.assertEqual(result.dependabot.tier, "review")
        self.assertEqual(
            result.reason,
            "dependabot-review:dependabot-content:plugins/miro/server/dist/index.min.js;"
            "review-verdict-missing",
        )
        self.fake(files=files, comments=[self.marker()])
        result = self.eligibility()
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(result.dependabot.approved, "55-1")
        self.fake(files=files, comments=[self.marker(head="a" * 40)])
        self.assertFalse(self.eligibility().eligible)

    def test_a_review_only_dependency_is_tier_review_whatever_its_version(
        self,
    ) -> None:
        self.fake(review_only=[self.entry(repository="OWNER/Repo")])
        result = self.eligibility()
        self.assertFalse(result.eligible)
        self.assertEqual(result.dependabot.tier, "review")
        self.assertEqual(
            result.reason, "dependabot-review:review-only:x;review-verdict-missing"
        )
        self.fake(review_only=[self.entry()], comments=[self.marker()])
        result = self.eligibility()
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(result.dependabot.approved, "55-1")

    def test_an_entry_for_another_repo_ecosystem_directory_or_dependency_is_auto(
        self,
    ) -> None:
        for fields in (
            {"repository": "owner/other"},
            {"ecosystem": "pip"},
            {"directory": "/plugins/miro/server"},
            {"dependency": "y"},
        ):
            with self.subTest(fields=fields):
                self.fake(review_only=[self.entry(**fields)])
                result = self.eligibility()
                self.assertTrue(result.eligible, result.reason)
                self.assertEqual(result.dependabot.tier, "auto")

    def test_an_unreadable_policy_sends_every_update_to_review(self) -> None:
        for answer in (404, file_payload("{not json"), file_payload("{}")):
            with self.subTest(answer=answer):
                gh = self.fake()
                serve_policy(gh, SHA, answer)
                result = self.eligibility()
                self.assertFalse(result.eligible)
                self.assertEqual(result.dependabot.tier, "review")
                self.assertEqual(
                    result.reason,
                    "dependabot-review:dependabot-policy-unreadable;"
                    "review-verdict-missing",
                )

    def test_an_opted_in_repository_reads_the_standards_policy(self) -> None:
        standards = f"repos/{STANDARDS_REPO}/contents/"
        valid = file_payload(json.dumps({"autoMerge": {"reviewOnly": []}}))
        for team, head, theirs, eligible in (
            (OPTED_IN, STANDARDS_HEAD, valid, True),
            (OPTED_IN, STANDARDS_HEAD, file_payload("{not json"), False),
            (OPTED_IN, 502, valid, False),
            (OPTED_IN, STANDARDS_HEAD, 502, False),
            ("trusted_actors_source: elsewhere\n", STANDARDS_HEAD, valid, False),
            (f"standards_repository: {STANDARDS_REPO}\n", STANDARDS_HEAD, valid, True),
            (f"trusted_actors_source: repository\nstandards_repository: {STANDARDS_REPO}\n", STANDARDS_HEAD, valid, True),
            (f"standards_repository: {STANDARDS_REPO}\n", 502, valid, False),
            ("standards_repository: nope\n", STANDARDS_HEAD, valid, False),
            (f"standards_repository: [{STANDARDS_REPO}]\n", STANDARDS_HEAD, valid, False),
            ("trusted_actors_source: repository\nstandards_repository: nope\n", STANDARDS_HEAD, valid, False),
        ):  # fmt: skip
            with self.subTest(team=team, head=head, theirs=theirs):
                standards_cleared(self)
                gh = self.fake()
                ours = f"repos/{REPO}/contents/{RETIRED_POLICY_COPY}?ref={SHA}"
                gh.rest[ours] = 500
                gh.rest[f"repos/{REPO}/contents/{TEAM_YAML}?ref={SHA}"] = file_payload(
                    team
                )
                gh.rest[f"repos/{STANDARDS_REPO}/git/ref/heads/main"] = head
                path = f"{dependabot.STANDARDS_POLICY}?ref={STANDARDS_SHA}"
                gh.rest[standards + path] = theirs
                gh.rest[f"{standards[:-1]}?ref={STANDARDS_SHA}"] = []
                result = self.eligibility()
                self.assertIs(result.eligible, eligible, result.reason)
                self.assertNotIn(["api", ours], gh.calls)

    def test_a_repository_naming_no_standards_reads_no_policy(self) -> None:
        valid = file_payload(json.dumps({"autoMerge": {"reviewOnly": []}}))
        for team in ("trusted_actors_source: repository\n", "", 404):
            with self.subTest(team=team):
                gh = self.fake()
                standards_cleared(self)
                ours = f"repos/{REPO}/contents/{RETIRED_POLICY_COPY}?ref={SHA}"
                gh.rest[ours] = valid
                gh.rest[f"repos/{REPO}/contents/{TEAM_YAML}?ref={SHA}"] = (
                    team if isinstance(team, int) else file_payload(team)
                )
                result = self.eligibility()
                self.assertFalse(result.eligible)
                self.assertEqual(
                    result.reason,
                    "dependabot-review:dependabot-policy-unreadable;"
                    "review-verdict-missing",
                )
                self.assertNotIn(["api", ours], gh.calls)
                self.assertFalse(any(STANDARDS_REPO in c[1] for c in gh.calls))

    def test_a_failed_read_of_the_team_yaml_reads_neither_policy(self) -> None:
        standards_cleared(self)
        gh = self.fake()
        ours = f"repos/{REPO}/contents/{RETIRED_POLICY_COPY}?ref={SHA}"
        gh.rest[f"repos/{REPO}/contents/{TEAM_YAML}?ref={SHA}"] = 502
        gh.rest[f"repos/{STANDARDS_REPO}/git/ref/heads/main"] = STANDARDS_HEAD
        result = self.eligibility()
        self.assertFalse(result.eligible, result.reason)
        self.assertNotIn(["api", ours], gh.calls)
        self.assertFalse(any(STANDARDS_REPO in c[1] for c in gh.calls))

    def moved_main(
        self, main_config: Any = None, main_policy: Any = None, **options: Any
    ) -> GhFake:
        """The base's fake, with main moved to MAIN_SHA, whose dependabot.yml
        answers `main_config` (the base's when None; text, a payload or an
        HTTP status) and whose team YAML names the base's standards
        repository, or, with `main_policy`, another one whose policy answers
        it."""
        gh = self.fake(**options)
        path = ".github/dependabot.yml"
        answer = main_config
        if answer is None:
            answer = gh.rest[f"repos/{REPO}/contents/{path}?ref={SHA}"]
        elif isinstance(answer, str):
            answer = file_payload(answer)
        gh.rest[f"repos/{REPO}/contents/{path}?ref={MAIN_SHA}"] = answer
        if main_policy is None:
            gh.rest[f"repos/{REPO}/contents/{TEAM_YAML}?ref={MAIN_SHA}"] = file_payload(
                NAMES_STANDARDS
            )
        else:
            serve_policy(gh, MAIN_SHA, main_policy, NEXT_STANDARDS_REPO)
        gh.rest[f"repos/{REPO}/contents?ref={MAIN_SHA}"] = []
        return gh

    def test_main_dropping_a_dependabot_directory_sends_its_files_to_review(
        self,
    ) -> None:
        self.moved_main(
            main_config="updates:\n  - package-ecosystem: npm\n    directory: /x\n"
        )
        result = self.eligibility(main_sha=MAIN_SHA)
        self.assertEqual(result.dependabot.tier, "review")
        self.assertEqual(
            result.reason,
            "dependabot-review:dependabot-content:package-lock.json;"
            "review-verdict-missing",
        )

    def test_main_adding_a_dependabot_directory_does_not_widen_the_base(
        self,
    ) -> None:
        files = [{"filename": "plugins/x/package-lock.json"}]
        wider = (
            "updates:\n  - package-ecosystem: npm\n    directories:\n"
            "      - /\n      - /plugins/x\n"
        )
        self.moved_main(main_config=wider, files=files)
        result = self.eligibility(main_sha=MAIN_SHA)
        self.assertEqual(
            result.reason,
            "dependabot-review:dependabot-content:plugins/x/package-lock.json;"
            "review-verdict-missing",
        )

    def test_a_main_dependabot_yml_with_no_entry_is_unreadable(self) -> None:
        for answer in (404, "version: 2\n"):
            with self.subTest(answer=answer):
                self.moved_main(main_config=answer)
                self.assertEqual(
                    self.eligibility(main_sha=MAIN_SHA).reason,
                    "dependabot-review:dependabot-config-unreadable;"
                    "review-verdict-missing",
                )

    def test_a_review_only_entry_on_either_side_sends_the_update_to_review(
        self,
    ) -> None:
        for base, main in (([self.entry()], []), ([], [self.entry()])):
            with self.subTest(base=base, main=main):
                self.moved_main(
                    main_policy=json.dumps({"autoMerge": {"reviewOnly": main}}),
                    review_only=base,
                )
                self.assertEqual(
                    self.eligibility(main_sha=MAIN_SHA).reason,
                    "dependabot-review:review-only:x;review-verdict-missing",
                )

    def test_a_main_policy_unreadable_sends_every_update_to_review(self) -> None:
        for answer in (404, "{not json", "{}"):
            with self.subTest(answer=answer):
                self.moved_main(main_policy=answer)
                self.assertEqual(
                    self.eligibility(main_sha=MAIN_SHA).reason,
                    "dependabot-review:dependabot-policy-unreadable;"
                    "review-verdict-missing",
                )

    def test_a_failed_read_at_main_refuses(self) -> None:
        for path in (".github/dependabot.yml", TEAM_YAML):
            with self.subTest(path=path):
                gh = self.moved_main()
                gh.rest[f"repos/{REPO}/contents/{path}?ref={MAIN_SHA}"] = 502
                reason = self.eligibility(main_sha=MAIN_SHA).reason
                self.assertTrue(reason.startswith(f"unreadable: {path} at"), reason)

    def test_main_unchanged_from_the_base_is_auto(self) -> None:
        self.moved_main()
        result = self.eligibility(main_sha=MAIN_SHA)
        self.assertTrue(result.eligible, result.reason)

    def test_with_no_head_given_the_merge_configs_head_is_read(self) -> None:
        self.moved_main(main_policy="{}")
        head = mock.Mock(base_sha=MAIN_SHA)
        with mock.patch.object(
            policy, "_default_branch_config", return_value=head
        ) as read:
            reason = self.eligibility(main_sha=None, branch="trunk").reason
        read.assert_called_once_with(REPO, "trunk")
        self.assertIn("dependabot-policy-unreadable", reason)
        with mock.patch.object(
            policy,
            "_default_branch_config",
            side_effect=policy.PolicyReadError("head unreadable"),
        ):
            reason = self.eligibility(main_sha=None).reason
        self.assertEqual(reason, "unreadable: head unreadable")

    def test_a_0x_minor_is_review_and_a_1x_minor_is_auto(self) -> None:
        zero = dependabot_commit(
            message=(
                "bump x\n\n---\nupdated-dependencies:\n- dependency-name: x\n"
                "  dependency-version: 0.4.0\n  update-type: version-update:semver-minor\n...\n"
            )
        )
        self.fake(commits=[zero])
        self.assertEqual(self.eligibility().dependabot.tier, "review")
        self.fake()
        self.assertEqual(self.eligibility().dependabot.tier, "auto")

    def test_a_commit_not_dependabots_is_refused(self) -> None:
        pushed = dependabot_commit(name="octocat", email="octocat@example.com")
        self.fake(commits=[dependabot_commit(), pushed])
        result = self.eligibility()
        self.assertFalse(result.eligible)
        self.assertEqual(result.reason, f"commit-not-dependabot:{'d' * 12}")

    def test_a_red_ci_status_is_tier_review(self) -> None:
        self.fake(ci=[{"status": "completed", "conclusion": "failure"}])
        result = self.eligibility()
        self.assertFalse(result.eligible)
        self.assertEqual(
            result.reason, "dependabot-review:ci-status-red;review-verdict-missing"
        )
        self.assertEqual(result.dependabot.tier, "review")

    def test_the_ci_status_run_that_started_last_decides(self) -> None:
        red = {"status": "completed", "conclusion": "failure"}
        green = {"status": "completed", "conclusion": "success"}
        running = {"status": "in_progress", "conclusion": None}
        cases = [
            ("green after red", [red, green], "success"),
            ("red after green", [green, red], "failure"),
            ("running after green", [green, running], "pending"),
        ]
        for label, (older, newer), expected in cases:
            pair = [
                {**newer, "started_at": "2026-10-24T05:40:00Z"},
                {**older, "started_at": "2026-10-23T21:56:00Z"},
            ]
            for listed in (pair, pair[::-1]):
                with self.subTest(label, newer_listed_first=listed is pair):
                    self.fake(ci=listed)
                    self.assertEqual(
                        policy._ci_status(*REPO.split("/"), self.HEAD), expected
                    )

    def test_ci_status_decides_and_its_alias_is_not_read(self) -> None:
        red = {"status": "completed", "conclusion": "failure"}
        green = {"status": "completed", "conclusion": "success"}
        for gate, alias, expected in ((red, green, "failure"), (green, red, "success")):
            with self.subTest(gate=gate["conclusion"]):
                gh = self.fake(gate=[gate], ci=[alias])
                self.assertEqual(
                    policy._ci_status(*REPO.split("/"), self.HEAD), expected
                )
                read = [c[1] for c in gh.calls if c[:1] == ["api"]]
                self.assertIn(self.GATE, read)
                self.assertNotIn(self.CI, read)

    def test_ci_status_runs_that_started_together_keep_any_failure(self) -> None:
        at = "2026-10-24T05:40:00Z"
        red = {"status": "completed", "conclusion": "failure", "started_at": at}
        green = {"status": "completed", "conclusion": "success", "started_at": at}
        for listed in ([red, green], [green, red]):
            with self.subTest(listed=listed):
                self.fake(ci=listed)
                self.assertEqual(
                    policy._ci_status(*REPO.split("/"), self.HEAD), "failure"
                )

    def test_ci_status_runs_without_start_times_keep_any_failure(self) -> None:
        green = {"status": "completed", "conclusion": "success"}
        red = {"status": "completed", "conclusion": "failure"}
        queued = {"status": "queued", "conclusion": None, "started_at": None}
        cases = [
            (
                "neither has a start time",
                [green, {**red, "started_at": None}],
                "failure",
            ),
            (
                "newer green beside an unstarted red",
                [
                    {**green, "started_at": "2026-10-24T05:40:00Z"},
                    {**red, "started_at": None},
                ],
                "failure",
            ),
            (
                "unstarted re-run beside an older red",
                [{**red, "started_at": "2026-10-23T21:56:00Z"}, queued],
                "pending",
            ),
            (
                "unreadable start time",
                [
                    {**green, "started_at": "2026-10-24T05:40:00Z"},
                    {**red, "started_at": "soon"},
                ],
                "failure",
            ),
        ]
        for label, runs, expected in cases:
            with self.subTest(label):
                self.fake(ci=runs)
                self.assertEqual(
                    policy._ci_status(*REPO.split("/"), self.HEAD), expected
                )

    def test_a_running_or_missing_ci_status_waits_at_tier_auto(self) -> None:
        for runs in ([], [{"status": "in_progress", "conclusion": None}]):
            with self.subTest(runs=runs):
                self.fake(ci=runs)
                result = self.eligibility()
                self.assertFalse(result.eligible)
                self.assertEqual(result.reason, "ci-status:pending")
                self.assertEqual(result.dependabot.tier, "auto")

    def test_a_human_blocking_comment_refuses(self) -> None:
        for body, reason in (
            ("This is a blocking regression.", "human-blocking-comment:maintainer"),
            ("Do not merge this one yet", None),
        ):
            with self.subTest(body=body):
                comment = {
                    "user": {"login": "maintainer", "type": "User"},
                    "author_association": "MEMBER",
                    "body": body,
                }
                self.fake(comments=[comment])
                result = self.eligibility()
                self.assertEqual(result.eligible, reason is None, result.reason)
                self.assertEqual(result.reason, reason)

    def test_a_fork_or_another_author_is_ineligible(self) -> None:
        self.fake(cross=True)
        self.assertEqual(self.eligibility().reason, "fork")
        self.fake(author=bot("renovate"))
        self.assertEqual(self.eligibility().reason, "not-dependabot-authored")

    def test_a_commit_list_short_of_the_pull_requests_count_is_ineligible(self) -> None:
        self.fake()
        self.commits = [dependabot_commit(), dependabot_commit()]
        self.assertEqual(self.eligibility().reason, "commits-listed:1-of:2")


class DependabotAssess(unittest.TestCase):
    """`assess(authority="pr-merge")` on a Dependabot pull request: its own
    eligibility and its own report-only, `merge.dependabot.mode`."""

    readable = LaneAssess.readable
    fake = Assess.fake

    def assess_mode(
        self, mode: str | None, eligible: Any = None, pipeline: str = LANE_PIPELINE
    ) -> Any:
        gh = self.readable()
        text = pipeline + (f"  dependabot:\n    mode: {mode}\n" if mode else "")
        gh.rest[f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={SHA}"] = file_payload(
            text
        )
        gh.rest[f"repos/{REPO}/pulls/1"]["user"] = {
            "login": "dependabot[bot]",
            "type": "Bot",
        }
        tier = policy.dependabot.Classification("auto")
        stack = contextlib.ExitStack()
        self.addCleanup(stack.close)
        stack.enter_context(
            mock.patch.object(
                policy, "in_flight", return_value=policy.InFlight(True, None)
            )
        )
        self.read = stack.enter_context(
            mock.patch.object(
                policy,
                "dependabot_eligibility",
                return_value=eligible
                or policy.Eligibility(True, None, "C2", dependabot=tier),
            )
        )
        for other in ("lane_eligibility", "eligibility"):
            stack.enter_context(
                mock.patch.object(policy, other, side_effect=AssertionError)
            )
        return policy.assess(
            REPO,
            1,
            acting_login=IDENTITY,
            authority="pr-merge",
            post_merge=lambda floor, who: gate(),
            lane_kill_switch="proceed",
            lane_rung_cap="",
        )

    def test_enforce_merges_while_the_lane_is_report_only(self) -> None:
        result = self.assess_mode("enforce")
        self.assertIsNone(result.reason)
        self.assertIs(result.report()["reportOnly"], False)
        self.assertEqual(result.report()["dependabot"]["tier"], "auto")

    def test_a_dependabot_pr_needs_no_verdict_key(self) -> None:
        pipeline = LANE_PIPELINE.replace("  require-verifier-verdict: true\n", "")
        self.assertIsNone(self.assess_mode("enforce", pipeline=pipeline).reason)

    def test_report_writes_nothing_and_off_refuses(self) -> None:
        self.assertIs(self.assess_mode("report").report()["reportOnly"], True)
        result = self.assess_mode(None)
        self.assertEqual(result.reason, "ineligible:dependabot-merge-off")
        self.read.assert_not_called()

    def test_the_majors_setting_reaches_the_eligibility_read(self) -> None:
        for written, hold in ((None, True), ("hold", True), ("review", False)):
            with self.subTest(written=written):
                pipeline = LANE_PIPELINE + "  dependabot:\n    mode: enforce\n"
                if written is not None:
                    pipeline += f"    majors: {written}\n"
                result = self.assess_mode(None, pipeline=pipeline)
                self.assertIsNone(result.reason)
                self.assertIs(self.read.call_args.kwargs["hold_majors"], hold)
                self.assertEqual(
                    result.report()["dependabot"]["majors"],
                    "hold" if hold else "review",
                )

    def test_tier_review_is_refused(self) -> None:
        tier = policy.dependabot.Classification("review", ("major:x",))
        result = self.assess_mode(
            "enforce",
            policy.Eligibility(False, "dependabot-review:major:x", dependabot=tier),
        )
        self.assertEqual(result.reason, "ineligible:dependabot-review:major:x")

    def test_the_rung_still_binds_the_class(self) -> None:
        self.readable()
        result = None
        with mock.patch.object(
            policy, "rung_cap", return_value=policy.RungCap("off", "x")
        ):
            result = self.assess_mode("enforce")
        self.assertEqual(result.reason, "rung-off:rungCap")


class OneRunSharesItsCredentialReads(unittest.TestCase):
    """pr-merge.yml runs one gate process per candidate and names a file in
    `BABYSIT_RUN_CACHE`: the acting login, a credential pass and permissions
    are read once for the run, never across other credentials, and a refusal
    or failed read is never shared."""

    fake = Assess.fake
    readable = Assess.readable
    all_clear = Assess.all_clear

    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        env = {"BABYSIT_RUN_CACHE": str(pathlib.Path(tmp.name, "run.json"))}
        patcher = mock.patch.dict("os.environ", {**env, "GH_TOKEN": "lane"})
        patcher.start()
        self.addCleanup(patcher.stop)

    def gh(self) -> GhFake:
        gh = self.readable()
        gh.graphql["PolicyViewer"] = {"viewer": {"login": IDENTITY}}
        self.all_clear()
        return gh

    def candidate(self) -> policy.UnattendedPolicy:
        """One candidate's gate process, with nothing passed in."""
        return policy.assess(
            REPO, 1, post_merge=lambda floor, who: gate(), promotion=lambda s: PROMOTED
        )

    def reads(self, gh: GhFake) -> tuple[int, int]:
        viewer = sum("query PolicyViewer" in " ".join(c) for c in gh.calls)
        return viewer, gh.calls.count(["auth", "status", "--json", "hosts"])

    def test_candidates_of_one_run_read_them_once(self) -> None:
        gh = self.gh()
        for _ in range(3):
            self.assertIsNone(self.candidate().reason)
        self.assertEqual(self.reads(gh), (1, 1))

    def test_other_credentials_read_them_again(self) -> None:
        gh = self.gh()
        self.candidate()
        with mock.patch.dict("os.environ", {"GH_TOKEN": "another"}):
            self.candidate()
        self.assertEqual(self.reads(gh), (2, 2))

    def test_a_credential_refusal_is_read_again(self) -> None:
        gh = self.gh()
        gh.rest["status"] = {
            "hosts": {
                "github.com": [
                    *IDENTITY_ONLY["hosts"]["github.com"],
                    {"login": OPERATOR, "active": False, "host": "github.com"},
                ]
            }
        }
        for _ in range(2):
            self.assertEqual(
                self.candidate().reason, "credentials:other-account-listed"
            )
        self.assertEqual(self.reads(gh)[1], 2)

    def test_the_default_branch_is_read_once_per_run(self) -> None:
        gh = self.gh()
        for _ in range(3):
            self.candidate()
        self.assertEqual(gh.calls.count(["api", f"repos/{REPO}"]), 1)

    def test_the_pre_enqueue_base_check_reads_the_default_branch_fresh(self) -> None:
        gh = self.gh()
        self.candidate()
        policy._base_refusal("owner", "repo", {"baseRefName": "trunk"})
        self.assertEqual(gh.calls.count(["api", f"repos/{REPO}"]), 2)

    def test_a_failed_default_branch_read_is_not_shared(self) -> None:
        gh = GhFake().install(self)
        gh.rest[f"repos/{REPO}"] = 502
        for _ in range(2):
            with self.assertRaises(policy.PolicyReadError):
                policy._default_branch(REPO, shared=True)
        self.assertEqual(gh.calls.count(["api", f"repos/{REPO}"]), 2)

    def permission_reads(self, answer: Any, readers: int = 2) -> int:
        gh = GhFake().install(self)
        endpoint = f"repos/{REPO}/collaborators/{OPERATOR}/permission"
        gh.rest[endpoint] = answer
        for _ in range(readers):
            policy.permission_reader(REPO)(OPERATOR)
        return gh.calls.count(["api", endpoint])

    def test_a_permission_is_read_once_per_run(self) -> None:
        self.assertEqual(self.permission_reads({"permission": "admin"}, 3), 1)

    def test_a_failed_permission_read_is_not_shared(self) -> None:
        self.assertEqual(self.permission_reads(404), 2)

    def test_a_permission_past_the_bound_is_read_again(self) -> None:
        clock = [datetime(2026, 10, 18, 12, 0, tzinfo=UTC)]
        with mock.patch.object(policy.run_cache, "now", side_effect=lambda: clock[0]):
            gh = GhFake().install(self)
            endpoint = f"repos/{REPO}/collaborators/{OPERATOR}/permission"
            gh.rest[endpoint] = {"permission": "admin"}
            policy.permission_reader(REPO)(OPERATOR)
            clock[0] += policy.run_cache.MAX_AGE + timedelta(seconds=1)
            policy.permission_reader(REPO)(OPERATOR)
        self.assertEqual(gh.calls.count(["api", endpoint]), 2)


_role_label = mock.patch.object(
    babysit_postmerge, "_role_label", return_value="needs-human"
)
_merge_hold_labels = mock.patch.object(
    babysit_postmerge, "_merge_hold_labels", return_value=policy.MERGE_HOLD_LABELS
)


def setUpModule() -> None:
    _role_label.start()
    _merge_hold_labels.start()


def tearDownModule() -> None:
    _role_label.stop()
    _merge_hold_labels.stop()


class ConcernValuesAnswers(unittest.TestCase):
    """The shared YAML reader runs once per document and key list in a
    process: `read_config_at` reads the same few config texts at hundreds of
    commits per gate run."""

    def setUp(self) -> None:
        self.argvs: list[list[str]] = []
        self.fail = False
        real = policy.run_command

        def counting(argv: list[str], **kwargs: Any) -> Any:
            self.argvs.append(argv)
            if self.fail:
                raise OSError("reader unavailable")
            return real(argv, **kwargs)

        patcher = mock.patch.object(policy, "run_command", counting)
        patcher.start()
        self.addCleanup(patcher.stop)

    def test_a_document_is_read_once(self) -> None:
        keys = [("merge.rung", False), ("merge.authority", False)]
        text = "merge:\n  rung: off\n  authority: pr-merge\n"
        first = policy._concern_values(text, keys)
        second = policy._concern_values(text, keys)
        self.assertEqual(
            first, {"merge.rung": ["off"], "merge.authority": ["pr-merge"]}
        )
        self.assertEqual(second, first)
        self.assertEqual(len(self.argvs), 1, "one parser run serves every key")
        second["merge.rung"].append("x")
        self.assertEqual(policy._concern_values(text, keys), first)
        policy._concern_values("merge:\n  rung: on\n", keys)
        self.assertEqual(len(self.argvs), 2)

    def test_a_rejected_read_is_read_again(self) -> None:
        keys = [("merge.rung", False)]
        text = "merge:\n  rung: rejected-once\n"
        answers = iter([None, {"merge.rung": ["rejected-once"]}])
        with mock.patch.object(
            policy, "_read_concern_values", lambda *_: next(answers)
        ):
            self.assertIsNone(policy._concern_values(text, keys))
            self.assertEqual(
                policy._concern_values(text, keys), {"merge.rung": ["rejected-once"]}
            )

    def test_a_failed_read_is_read_again(self) -> None:
        keys = [("merge.rung", False)]
        text = "merge:\n  rung: retried\n"
        self.fail = True
        with self.assertRaises(policy.PolicyReadError):
            policy._concern_values(text, keys)
        self.fail = False
        self.assertEqual(
            policy._concern_values(text, keys), {"merge.rung": ["retried"]}
        )
        self.assertEqual(len(self.argvs), 2)

    def test_a_given_runner_reads_every_time(self) -> None:
        keys = [("merge.rung", False)]
        text = "merge:\n  rung: given\n"
        policy._concern_values(text, keys, run=policy.run_command)
        policy._concern_values(text, keys, run=policy.run_command)
        self.assertEqual(len(self.argvs), 2)


class ConcernValuesMatchTheSharedReader(unittest.TestCase):
    """A pin: `_read_concern_values` parses a document once and selects every
    key, and must answer as `parse-concern-value.sh --strict [--list]` run per
    key does, each run's output read as text: exit 3 or a separator
    character in any value is a rejection (None), any other failure raises."""

    KEYS = [
        ("a", False),
        ("a.b", False),
        ("l", True),
        ("l.0", False),
        ("s", False),
        ("q", False),
        ("absent", False),
        ("absent", True),
    ]
    DOCUMENTS = {
        "empty": "",
        "no trailing newline": "a:\n  b: x/\nl:\n  - one/\n  - two//",
        "trailing blank lines": "a:\n  b: x\n\n\n",
        "repeated key": "a:\n  b: 1\n  b: 2\n",
        "unclosed flow sequence": "l: [a, b\n",
        "tab indent": "a:\n\tb: 1\n",
        "crlf": "a:\r\n  b: x\r\nl:\r\n  - one\r\n  - two\r\n",
        "carriage return inside a value": "s: one\rtwo\nq: x\n",
        "tab escape": 's: "x\\ty"\n',
        "next line": "s: a\u0085b\n",
        "line separator": "s: a\u2028b\n",
        "nul": "s: a\x00b\nq: c\n",
        "quoted hash": 'q: "a # b"\ns: c # comment\n',
        "slashes": "s: a/\nq: a//\nl:\n  - /\n  - x/\n",
        "mapping item": "l:\n  - a\n  - name: n\n",
        "empty values": 's: ""\nq:\nl: []\n',
    }

    @staticmethod
    def per_key(text: str, keys: list[tuple[str, bool]]) -> Any:
        bash = policy._shared_bash("reader")
        values: dict[str, list[str]] = {}
        with tempfile.TemporaryDirectory() as tmp:
            document = pathlib.Path(tmp) / "concern.yaml"
            document.write_text(text, encoding="utf-8")
            for key, as_list in keys:
                proc = subprocess.run(
                    [bash, str(policy.PARSER), "--strict"]
                    + (["--list"] if as_list else [])
                    + [str(document), key],
                    capture_output=True,
                    text=True,
                    encoding="utf-8",
                    check=False,
                )
                if proc.returncode == 3:
                    return None
                if proc.returncode != 0:
                    return f"exit {proc.returncode}"
                found = [line for line in proc.stdout.split("\n") if line]
                if any(policy._SEPARATOR.search(line) for line in found):
                    return None
                values[key] = found
        return values

    def test_one_parse_answers_as_the_reader_run_per_key(self) -> None:
        live = pathlib.Path(__file__).resolve().parents[6] / policy.CONFIG_PATH
        cases = [(name, text, self.KEYS) for name, text in self.DOCUMENTS.items()]
        cases.append(
            (
                "live pipeline config",
                live.read_text(encoding="utf-8"),
                [
                    ("merge.rung", False),
                    ("merge.agent-identity", False),
                    ("merge.check-inputs", True),
                    ("merge.diff-check.denied-paths", True),
                    (policy.ISSUE_HOLDS_KEY, True),
                ],
            )
        )
        outcomes = set()
        for name, text, keys in cases:
            with self.subTest(name):
                expected = self.per_key(text, keys)
                self.assertNotIsInstance(expected, str, "the reader itself failed")
                outcomes.add("rejected" if expected is None else "read")
                self.assertEqual(
                    policy._read_concern_values(text, keys, policy.run_command),
                    expected,
                )
        self.assertEqual(outcomes, {"read", "rejected"})


class FileContents(unittest.TestCase):
    """The manifest review and the cost hold read each changed manifest or
    workflow once per side, at the pull request's base and head SHAs."""

    PR = {"base": {"sha": "b" * 40}, "head": {"sha": "c" * 40}}

    def setUp(self) -> None:
        policy._TEXT_AT.clear()
        self.addCleanup(policy._TEXT_AT.clear)

    def changed(self, path: str, **kw: Any) -> policy.ChangedFile:
        fields = {
            "previous_path": None, "status": "modified", "additions": 1,
            "deletions": 0, "has_patch": True, "mode": "100644", **kw,
        }  # fmt: skip
        return policy.ChangedFile(path=path, **fields)

    def read(self, files, texts):
        calls = []

        def file_at(owner, name, path, sha):
            calls.append((path, sha))
            found = texts[(path, sha)]
            if isinstance(found, Exception):
                raise found
            return found

        with mock.patch.object(policy, "_file_at", side_effect=file_at):
            out = policy.with_contents("o/r", self.PR, tuple(files))
        return out, calls

    def test_each_side_is_read_once_and_cached(self) -> None:
        skill = self.changed("plugins/p/.claude-plugin/plugin.json")
        texts = {
            ("plugins/p/.claude-plugin/plugin.json", "b" * 40): "old",
            ("plugins/p/.claude-plugin/plugin.json", "c" * 40): "new",
        }
        out, calls = self.read([skill, skill, self.changed("docs/x.md")], texts)
        self.assertEqual([f.contents for f in out[:2]], [("old", "new")] * 2)
        self.assertIsNone(out[2].contents)
        self.assertEqual(len(calls), 2)

    def test_the_trusted_actor_list_is_read_on_both_sides(self) -> None:
        path = ".github/standards/trusted-actors/trusted-actors.json"
        texts = {(path, "b" * 40): "old", (path, "c" * 40): "new"}
        out, _ = self.read([self.changed(path)], texts)
        self.assertEqual(out[0].contents, ("old", "new"))

    def test_a_rename_reads_the_base_at_its_previous_path(self) -> None:
        moved = self.changed(
            ".github/workflows/a.yml",
            status="renamed",
            previous_path=".github/workflows/b.yml",
        )
        texts = {
            (".github/workflows/b.yml", "b" * 40): "old",
            (".github/workflows/a.yml", "c" * 40): "new",
        }
        out, _ = self.read([moved], texts)
        self.assertEqual(out[0].contents, ("old", "new"))

    def test_an_added_file_reads_only_its_head(self) -> None:
        added = self.changed(".github/workflows/go.yml", status="added")
        out, calls = self.read([added], {(".github/workflows/go.yml", "c" * 40): "new"})
        self.assertEqual((out[0].contents, len(calls)), ((None, "new"), 1))

    def test_a_path_is_quoted_so_it_cannot_pick_another_ref(self) -> None:
        odd = self.changed(".github/workflows/x?ref=main#.yml")
        quoted = ".github/workflows/x%3Fref%3Dmain%23.yml"
        out, calls = self.read(
            [odd], {(quoted, "b" * 40): "a", (quoted, "c" * 40): "a"}
        )
        self.assertEqual({path for path, _ in calls}, {quoted})

    def test_any_exception_is_carried_with_its_type(self) -> None:
        skill = self.changed("plugins/p/.claude-plugin/plugin.json")
        texts = {
            ("plugins/p/.claude-plugin/plugin.json", "b" * 40): TypeError("bad payload")
        }
        out, _ = self.read([skill], texts)
        self.assertIsNone(out[0].contents)
        self.assertIn("TypeError", out[0].contents_error)

    def test_the_logged_path_cannot_start_a_workflow_command(self) -> None:
        path = ".github/workflows/a\n::set-output name=dispatch::true\nb.yml"
        texts = {(path, "b" * 40): TypeError("bad\n::error::x")}
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            self.read([self.changed(path)], texts)
        self.assertTrue(err.getvalue())
        self.assertFalse(
            [line for line in err.getvalue().splitlines() if line.startswith("::")]
        )

    def test_a_read_error_is_carried_for_the_scorer(self) -> None:
        skill = self.changed("plugins/p/.claude-plugin/plugin.json")
        texts = {
            ("plugins/p/.claude-plugin/plugin.json", "b" * 40): policy.PolicyReadError(
                "status 502"
            )
        }
        out, _ = self.read([skill], texts)
        self.assertIsNone(out[0].contents)
        self.assertIn("502", out[0].contents_error)


class HistoryReads(unittest.TestCase):
    def git(self, root: pathlib.Path, *args: str) -> str:
        return subprocess.run(
            ["git", "-C", str(root), "-c", "user.name=t", "-c", "user.email=t@t", *args],
            check=True, capture_output=True, text=True,
        ).stdout.strip()  # fmt: skip

    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.src = pathlib.Path(tmp.name) / "src"
        self.git(pathlib.Path(tmp.name), "init", "-q", "-b", "main", str(self.src))
        self.git(self.src, "config", "uploadpack.allowFilter", "true")
        (self.src / "f").write_text("one\n", encoding="utf-8")
        self.git(self.src, "add", "f")
        self.git(self.src, "commit", "-q", "-m", "one")
        self.first = self.git(self.src, "rev-parse", "HEAD")
        (self.src / "f").write_text("two\n", encoding="utf-8")
        self.git(self.src, "commit", "-q", "-am", "two")
        self.head = self.git(self.src, "rev-parse", "HEAD")
        self.partial = pathlib.Path(tmp.name) / "partial"
        self.git(
            pathlib.Path(tmp.name), "clone", "-q", "--no-local", "--no-checkout",
            "--filter=blob:none", self.src.as_uri(), str(self.partial),
        )  # fmt: skip

    def test_a_graft_file_does_not_cut_the_history(self) -> None:
        (self.src / ".git" / "info").mkdir(exist_ok=True)
        (self.src / ".git" / "info" / "grafts").write_text(
            self.head + "\n", encoding="utf-8"
        )
        self.assertEqual(policy._git(self.src, "rev-list", "--count", "HEAD"), "2\n")

    def test_a_missing_blob_is_not_lazily_fetched(self) -> None:
        self.assertIsNone(
            policy._git(self.partial, "cat-file", "blob", f"{self.first}:f")
        )

    def test_a_partial_clone_has_no_full_history_root(self) -> None:
        self.assertIsNone(policy._full_history_root(self.partial))
        self.assertEqual(policy._full_history_root(self.src), self.src.resolve())


class LaneIdentity(unittest.TestCase):
    """`lane_identity` names the lane only when the base and the default branch
    head agree, and never reads the pull request's head (#10763)."""

    def _run(self, base_id, main_id, *, base_error=None, main_raises=False):
        base = policy.PipelineConfig(
            SHA, "C2", None, base_id, None, (), None, base_error
        )
        main = policy.PipelineConfig(MAIN_SHA, "C2", None, main_id, None, (), None)
        with (
            mock.patch.object(policy, "config_at", return_value=base) as at,
            mock.patch.object(
                policy,
                "_default_branch_config",
                side_effect=policy.PolicyReadError("head unreadable")
                if main_raises
                else None,
                return_value=main,
            ),
        ):
            result = policy.lane_identity("owner/repo", SHA)
        at.assert_called_once_with("owner/repo", SHA)
        return result

    def test_agreeing_base_and_default_branch_name_the_lane(self) -> None:
        identity, source = self._run(IDENTITY, IDENTITY.upper())
        self.assertEqual(identity, IDENTITY)
        self.assertIn(SHA, source)

    def test_unset_on_either_side_names_none(self) -> None:
        self.assertIsNone(self._run(IDENTITY, None)[0])
        self.assertIsNone(self._run(None, IDENTITY)[0])
        self.assertIsNone(self._run(None, None)[0])

    def test_differing_identities_name_none(self) -> None:
        self.assertIsNone(self._run(IDENTITY, "other-lane[bot]")[0])

    def test_a_failed_read_names_none(self) -> None:
        self.assertIsNone(self._run(IDENTITY, IDENTITY, base_error="bad yaml")[0])
        self.assertIsNone(self._run(IDENTITY, IDENTITY, main_raises=True)[0])


class ConfigFromTheBaseCheckout(unittest.TestCase):
    """`read_config_at` takes the config files from the checkout
    `CONFIG_CHECKOUT_ENV` names when its HEAD is the commit read, as
    ci-status's hold config checkout is in the merge queue; any other commit,
    and a file the checkout cannot answer, read through the contents API."""

    def setUp(self) -> None:
        tmp = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.checkout = tmp / "base-config"
        self.git(tmp, "init", "-q", str(self.checkout))
        self.enterContext(
            mock.patch.dict(
                os.environ, {policy.CONFIG_CHECKOUT_ENV: str(self.checkout)}
            )
        )

    def git(self, root: pathlib.Path, *args: str) -> str:
        return subprocess.run(
            ["git", "-C", str(root), "-c", "user.name=t", "-c", "user.email=t@t",
             "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null", *args],
            check=True, capture_output=True, text=True,
            env={**os.environ, "GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_NOSYSTEM": "1"},
        ).stdout.strip()  # fmt: skip

    def commit(self, files: dict[str, str]) -> str:
        for path, text in files.items():
            (self.checkout / path).parent.mkdir(parents=True, exist_ok=True)
            (self.checkout / path).write_text(text)
        self.git(self.checkout, "add", "-A")
        self.git(self.checkout, "commit", "-q", "-m", "config")
        return self.git(self.checkout, "rev-parse", "HEAD")

    def test_the_config_reads_from_the_checkout_with_no_contents_read(self) -> None:
        sha = self.commit({policy.CONFIG_PATH: PIPELINE, TEAM_YAML: SOURCE_CONTROL})
        gh = GhFake().install(self)
        config = policy.read_config_at(REPO, sha)
        self.assertEqual(
            (config.base_sha, config.rung, config.agent_identity, config.loop_merge),
            (sha, "C2", IDENTITY, "c2-mechanical"),
        )
        self.assertIsNone(config.error)
        self.assertEqual(gh.calls, [])

    def test_another_commit_reads_the_contents_api(self) -> None:
        self.commit({policy.CONFIG_PATH: "merge:\n  rung: C1\n"})
        gh = config_fake(self, PIPELINE)
        config = policy.read_config_at(REPO, SHA)
        self.assertEqual(config.rung, "C2")
        self.assertIn(
            ["api", f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={SHA}"], gh.calls
        )

    def test_a_symlink_in_the_checkout_reads_that_file_through_the_api(self) -> None:
        self.commit({policy.CONFIG_PATH: PIPELINE, "elsewhere.yaml": "x\n"})
        link = self.checkout / TEAM_YAML
        link.parent.mkdir(parents=True, exist_ok=True)
        link.symlink_to("../../elsewhere.yaml")
        self.git(self.checkout, "add", "-A")
        self.git(self.checkout, "commit", "-q", "-m", "link")
        sha = self.git(self.checkout, "rev-parse", "HEAD")
        gh = GhFake().install(self)
        endpoint = f"repos/{REPO}/contents/{TEAM_YAML}?ref={sha}"
        gh.rest[endpoint] = file_payload(SOURCE_CONTROL)
        config = policy.read_config_at(REPO, sha)
        self.assertEqual((config.rung, config.loop_merge), ("C2", "c2-mechanical"))
        self.assertEqual(gh.calls, [["api", endpoint]])

    def test_a_shallow_sparse_partial_clone_reads_only_its_sparse_files(self) -> None:
        sha = self.commit({policy.CONFIG_PATH: PIPELINE, TEAM_YAML: SOURCE_CONTROL})
        self.git(self.checkout, "config", "uploadpack.allowFilter", "true")
        clone = self.checkout.parent / "sparse"
        self.git(
            self.checkout.parent, "clone", "-q", "--depth", "1", "--filter=blob:none",
            "--sparse", f"file://{self.checkout}", str(clone),
        )  # fmt: skip
        self.git(clone, "sparse-checkout", "set", "--no-cone", f"/{policy.CONFIG_PATH}")
        gh = GhFake().install(self)
        endpoint = f"repos/{REPO}/contents/{TEAM_YAML}?ref={sha}"
        gh.rest[endpoint] = file_payload(SOURCE_CONTROL)
        with mock.patch.dict(os.environ, {policy.CONFIG_CHECKOUT_ENV: str(clone)}):
            config = policy.read_config_at(REPO, sha)
        self.assertEqual((config.rung, config.loop_merge), ("C2", "c2-mechanical"))
        self.assertEqual(gh.calls, [["api", endpoint]])

    def test_a_directory_inside_another_checkout_is_not_taken(self) -> None:
        sha = self.commit({policy.CONFIG_PATH: PIPELINE})
        inner = self.checkout / "docs"
        with mock.patch.dict(os.environ, {policy.CONFIG_CHECKOUT_ENV: str(inner)}):
            self.assertIsNone(policy._config_checkout(sha))
        self.assertEqual(policy._config_checkout(sha), self.checkout.resolve())

    def test_the_listed_checkout_whose_head_is_the_commit_answers(self) -> None:
        older = self.commit({policy.CONFIG_PATH: "merge:\n  rung: C1\n"})
        other = self.checkout.parent / "tip"
        self.git(
            self.checkout.parent, "clone", "-q", f"file://{self.checkout}", str(other)
        )
        tip = self.commit({policy.CONFIG_PATH: PIPELINE})
        self.git(other, "fetch", "-q", "origin")
        self.git(other, "checkout", "-q", "--detach", tip)
        self.git(self.checkout, "checkout", "-q", "--detach", older)
        listed = os.pathsep.join(["", str(self.checkout), str(other)])
        with mock.patch.dict(os.environ, {policy.CONFIG_CHECKOUT_ENV: listed}):
            self.assertEqual(policy._config_checkout(older), self.checkout.resolve())
            self.assertEqual(policy._config_checkout(tip), other.resolve())
            self.assertIsNone(policy._config_checkout(SHA))

    def test_a_checkout_file_reads_at_its_head_and_nothing_else(self) -> None:
        sha = self.commit({policy.CONFIG_PATH: "merge:\n  rung: C2\n"})
        self.assertEqual(
            policy.checkout_file_at(policy.CONFIG_PATH, sha), "merge:\n  rung: C2\n"
        )
        self.assertIsNone(policy.checkout_file_at("absent.json", sha))
        self.assertIsNone(policy.checkout_file_at(policy.CONFIG_PATH, SHA))
        self.assertIsNone(policy.checkout_file_at(policy.CONFIG_PATH, "main"))

    def test_a_checkout_lacks_only_a_path_absent_from_its_head_tree(self) -> None:
        sha = self.commit({policy.CONFIG_PATH: PIPELINE})
        self.assertTrue(policy.checkout_lacks("absent.json", sha))
        self.assertFalse(policy.checkout_lacks(policy.CONFIG_PATH, sha))
        self.assertFalse(policy.checkout_lacks("absent.json", SHA))
        with mock.patch.dict(os.environ, {policy.CONFIG_CHECKOUT_ENV: ""}):
            self.assertFalse(policy.checkout_lacks("absent.json", sha))

    def test_a_sparse_partial_clone_lacks_only_what_its_tree_lacks(self) -> None:
        sha = self.commit({policy.CONFIG_PATH: PIPELINE, TEAM_YAML: SOURCE_CONTROL})
        self.git(self.checkout, "config", "uploadpack.allowFilter", "true")
        clone = self.checkout.parent / "sparse"
        self.git(
            self.checkout.parent, "clone", "-q", "--depth", "1", "--filter=blob:none",
            "--sparse", f"file://{self.checkout}", str(clone),
        )  # fmt: skip
        self.git(clone, "sparse-checkout", "set", "--no-cone", f"/{policy.CONFIG_PATH}")
        with mock.patch.dict(os.environ, {policy.CONFIG_CHECKOUT_ENV: str(clone)}):
            self.assertFalse(policy.checkout_lacks(TEAM_YAML, sha))
            self.assertTrue(policy.checkout_lacks(policy.TRUSTED_ACTORS_PATH, sha))


class StandardsFromTheJobCheckout(unittest.TestCase):
    """`standards_file` reads the standards file from the job's standards
    checkout (`STANDARDS_CHECKOUT_ENV`) only when its HEAD is the commit the
    API read would use (`standards_sha`); a file the checkout lacks, another
    commit or no checkout reads through the contents API as before."""

    LISTED = '{"version": 1, "actors": [{"id": 7, "login": "octo", "kind": "user"}]}\n'
    CRLF_PATH = "crlf.json"
    CRLF = '{"version": 1,\r\n "actors": []}\r\n'

    def setUp(self) -> None:
        standards_cleared(self)
        tmp = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.checkout = tmp / "standards"
        listed = self.checkout / policy.STANDARDS_TRUSTED_ACTORS
        listed.parent.mkdir(parents=True)
        listed.write_text(self.LISTED)
        (self.checkout / self.CRLF_PATH).write_bytes(self.CRLF.encode())
        env = {
            **os.environ,
            "GIT_CONFIG_GLOBAL": os.devnull,
            "GIT_CONFIG_NOSYSTEM": "1",
        }
        for args in (["init", "-q"], ["add", "-A"],
                     ["-c", "user.name=t", "-c", "user.email=t@t", "-c", "commit.gpgsign=false",
                      "commit", "-q", "-m", "standards"]):  # fmt: skip
            subprocess.run(
                ["git", "-C", str(self.checkout), *args], check=True, env=env
            )
        self.sha = subprocess.run(
            ["git", "-C", str(self.checkout), "rev-parse", "HEAD"],
            check=True, capture_output=True, text=True, env=env,
        ).stdout.strip()  # fmt: skip
        self.enterContext(
            mock.patch.dict(
                os.environ,
                {
                    policy.STANDARDS_CHECKOUT_ENV: str(self.checkout),
                    policy.CONFIG_CHECKOUT_ENV: "",
                },
            )
        )
        self.gh = GhFake().install(self)

    def contents(self, path: str, sha: str) -> str:
        return f"repos/{STANDARDS_REPO}/contents/{path}?ref={sha}"

    def test_the_list_at_the_checkout_head_reads_no_contents(self) -> None:
        policy._STANDARDS_SHA[STANDARDS_REPO] = self.sha
        text = policy.standards_file(STANDARDS_REPO, policy.STANDARDS_TRUSTED_ACTORS)
        self.assertEqual(text, self.LISTED)
        self.assertEqual(self.gh.calls, [])

    def test_a_crlf_file_reads_byte_for_byte_as_the_contents_api_reads_it(self) -> None:
        policy._STANDARDS_SHA[STANDARDS_REPO] = self.sha
        local = policy.standards_file(STANDARDS_REPO, self.CRLF_PATH)
        self.assertEqual(self.gh.calls, [])
        endpoint = self.contents(self.CRLF_PATH, self.sha)
        self.gh.rest[endpoint] = file_payload(self.CRLF)
        api = policy._file_at(*STANDARDS_REPO.split("/"), self.CRLF_PATH, self.sha)
        self.assertEqual((local, api), (self.CRLF, self.CRLF))
        blob = subprocess.run(
            ["git", "-C", str(self.checkout), "hash-object", "--stdin"],
            input=local.encode(), check=True, capture_output=True,
        ).stdout.decode().strip()  # fmt: skip
        committed = subprocess.run(
            ["git", "-C", str(self.checkout), "rev-parse", f"HEAD:{self.CRLF_PATH}"],
            check=True, capture_output=True, text=True,
        ).stdout.strip()  # fmt: skip
        self.assertEqual(blob, committed)

    def test_a_file_the_checkout_lacks_reads_the_contents_api(self) -> None:
        policy._STANDARDS_SHA[STANDARDS_REPO] = self.sha
        endpoint = self.contents("components/other.json", self.sha)
        self.gh.rest[endpoint] = file_payload("{}\n")
        self.assertEqual(
            policy.standards_file(STANDARDS_REPO, "components/other.json"), "{}\n"
        )
        self.assertEqual(self.gh.calls, [["api", endpoint]])

    def test_another_standards_commit_reads_the_contents_api(self) -> None:
        policy._STANDARDS_SHA[STANDARDS_REPO] = STANDARDS_SHA
        endpoint = self.contents(policy.STANDARDS_TRUSTED_ACTORS, STANDARDS_SHA)
        self.gh.rest[endpoint] = file_payload('{"version": 1, "actors": []}\n')
        text = policy.standards_file(STANDARDS_REPO, policy.STANDARDS_TRUSTED_ACTORS)
        self.assertEqual(text, '{"version": 1, "actors": []}\n')
        self.assertEqual(self.gh.calls, [["api", endpoint]])

    def test_no_standards_checkout_reads_the_contents_api(self) -> None:
        policy._STANDARDS_SHA[STANDARDS_REPO] = self.sha
        endpoint = self.contents(policy.STANDARDS_TRUSTED_ACTORS, self.sha)
        self.gh.rest[endpoint] = file_payload(self.LISTED)
        with mock.patch.dict(os.environ, {policy.STANDARDS_CHECKOUT_ENV: ""}):
            text = policy.standards_file(
                STANDARDS_REPO, policy.STANDARDS_TRUSTED_ACTORS
            )
        self.assertEqual(text, self.LISTED)
        self.assertEqual(self.gh.calls, [["api", endpoint]])


class DefaultBranchFromTheEvent(unittest.TestCase):
    """`DEFAULT_BRANCH_ENV` answers `_default_branch` for the run's own
    repository with no read; any other repository, or a name that is not a
    plain branch name, reads `repos/{repo}`."""

    def read(self, env: dict[str, str]) -> tuple[str, list[list[str]]]:
        gh = GhFake().install(self)
        gh.rest[f"repos/{REPO}"] = {"default_branch": "trunk"}
        with mock.patch.dict(os.environ, env):
            return policy._default_branch(REPO), gh.calls

    def test_the_event_names_the_branch_with_no_read(self) -> None:
        env = {policy.DEFAULT_BRANCH_ENV: "main", "GITHUB_REPOSITORY": REPO.upper()}
        self.assertEqual(self.read(env), ("main", []))

    def test_another_repository_or_a_bad_name_reads_the_api(self) -> None:
        for env in (
            {policy.DEFAULT_BRANCH_ENV: "main", "GITHUB_REPOSITORY": "owner/other"},
            {policy.DEFAULT_BRANCH_ENV: "", "GITHUB_REPOSITORY": REPO},
            {policy.DEFAULT_BRANCH_ENV: "-main", "GITHUB_REPOSITORY": REPO},
            {policy.DEFAULT_BRANCH_ENV: "a..b", "GITHUB_REPOSITORY": REPO},
            {policy.DEFAULT_BRANCH_ENV: "a b", "GITHUB_REPOSITORY": REPO},
        ):
            with self.subTest(env):
                self.assertEqual(self.read(env), ("trunk", [["api", f"repos/{REPO}"]]))


class BaseTipsRemembered(unittest.TestCase):
    """Inside `base_tips_remembered` a branch's tip is read once; outside it
    `remembered_base_tip` reads every time, as `base_tip` does."""

    def setUp(self) -> None:
        self.gh = GhFake().install(self)
        self.endpoint = f"repos/{REPO}/git/ref/heads/main"
        self.gh.rest[self.endpoint] = {"object": {"sha": SHA}}

    def reads(self) -> int:
        return self.gh.calls.count(["api", self.endpoint])

    def test_inside_the_block_the_tip_is_read_once(self) -> None:
        with policy.base_tips_remembered():
            self.assertEqual(policy.base_tip("owner", "repo", "main"), SHA)
            self.assertEqual(policy.remembered_base_tip("owner", "repo", "main"), SHA)
            self.assertEqual(policy.remembered_base_tip("owner", "repo", "main"), SHA)
        self.assertEqual(self.reads(), 1)

    def test_outside_the_block_every_call_reads(self) -> None:
        with policy.base_tips_remembered():
            policy.base_tip("owner", "repo", "main")
        policy.remembered_base_tip("owner", "repo", "main")
        policy.remembered_base_tip("owner", "repo", "main")
        self.assertEqual(self.reads(), 3)


class ListedBaseTip(unittest.TestCase):
    """`base_tip` lists the branch with one unauthenticated `git ls-remote`
    of github.com first, by pr-require-checks.yml's ls-remote rule (one
    refs/heads/<base> line of 40 hex, no tag of the same name); anything else
    reads `git/ref/heads/<base>` over REST as before."""

    OTHER = "b" * 40

    @classmethod
    def setUpClass(cls) -> None:
        """Real `git ls-remote` listings of a throwaway repository: main
        alone, then beside a branch whose name ends in refs/heads/main and an
        annotated tag named main."""
        tmp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(tmp.cleanup)
        src = pathlib.Path(tmp.name) / "src"
        cls.git(pathlib.Path(tmp.name), "init", "-q", "-b", "main", str(src))
        cls.git(src, "commit", "-q", "--allow-empty", "-m", "one")
        cls.sha = cls.git(src, "rev-parse", "HEAD")
        cls.only_main = cls.listing(src, "refs/heads/main", "refs/tags/main")
        cls.none_listed = cls.listing(src, "refs/heads/trunk", "refs/tags/trunk")
        cls.git(src, "branch", "main-next")
        cls.near_name = cls.listing(src, "refs/heads/main-next")
        cls.git(src, "branch", "x/refs/heads/main")
        cls.tail_match = cls.listing(src, "refs/heads/main", "refs/tags/main")
        cls.git(src, "branch", "-D", "x/refs/heads/main")
        cls.git(src, "tag", "-a", "main", "-m", "tag")
        cls.tagged = cls.listing(src, "refs/heads/main", "refs/tags/main")
        cls.peeled = cls.only_main + "".join(
            f"{line}\n"
            for line in subprocess.run(
                ["git", "ls-remote", "--tags", str(src)],
                check=True, capture_output=True, text=True,
            ).stdout.splitlines()
            if line.endswith("^{}")
        )  # fmt: skip

    @staticmethod
    def git(root: pathlib.Path, *args: str) -> str:
        return subprocess.run(
            ["git", "-C", str(root), "-c", "user.name=t", "-c", "user.email=t@t", *args],
            check=True, capture_output=True, text=True,
        ).stdout.strip()  # fmt: skip

    @staticmethod
    def listing(src: pathlib.Path, *patterns: str) -> str:
        return subprocess.run(
            ["git", "ls-remote", str(src), *patterns],
            check=True, capture_output=True, text=True,
        ).stdout  # fmt: skip

    def setUp(self) -> None:
        self.gh = GhFake().install(self)
        self.endpoint = f"repos/{REPO}/git/ref/heads/main"
        self.gh.rest[self.endpoint] = {"object": {"sha": self.OTHER}}
        self.enterContext(mock.patch.dict(os.environ, {"GH_HOST": "github.com"}))
        self.runs: list[tuple[list[str], dict[str, Any]]] = []
        self.answer: Any = subprocess.CompletedProcess([], 0, self.only_main, "")

    def test_the_fixtures_are_the_listings_they_name(self) -> None:
        self.assertEqual(self.only_main, f"{self.sha}\trefs/heads/main\n")
        self.assertEqual(self.none_listed, "")
        self.assertEqual(len(self.tail_match.splitlines()), 2)
        self.assertEqual(
            sorted(line.split("\t")[1] for line in self.tagged.splitlines()),
            ["refs/heads/main", "refs/tags/main"],
        )
        self.assertEqual(
            [line.split("\t")[1] for line in self.peeled.splitlines()],
            ["refs/heads/main", "refs/tags/main^{}"],
        )

    def test_a_branch_whose_name_ends_in_the_base_does_not_hide_it(self) -> None:
        self.answer = subprocess.CompletedProcess([], 0, self.tail_match, "")
        self.assertEqual(self.tip(), self.sha)
        self.assertEqual(self.reads(), 0)

    def run_git(
        self, argv: list[str], **kwargs: Any
    ) -> subprocess.CompletedProcess[str]:
        self.runs.append((argv, kwargs))
        if isinstance(self.answer, BaseException):
            raise self.answer
        return self.answer

    def tip(self, base: str = "main") -> str:
        with mock.patch.object(policy, "run_command", self.run_git):
            return policy.base_tip("owner", "repo", base)

    def reads(self) -> int:
        return self.gh.calls.count(["api", self.endpoint])

    def test_a_listed_tip_answers_with_no_rest_read(self) -> None:
        self.assertEqual(self.tip(), self.sha)
        self.assertEqual(self.reads(), 0)
        [(argv, kwargs)] = self.runs
        self.assertEqual(
            argv,
            [
                "git",
                "-c",
                "credential.helper=",
                "ls-remote",
                f"https://github.com/{REPO}",
            ]
            + ["refs/heads/main", "refs/tags/main"],
        )
        self.assertEqual(kwargs["allowed_executables"], ("git",))
        self.assertEqual(kwargs["env_overrides"], {"GIT_TERMINAL_PROMPT": "0"})
        self.assertFalse(kwargs["check"])
        self.assertGreater(kwargs["timeout_seconds"], 0)

    def test_a_failed_listing_reads_over_rest(self) -> None:
        for answer in (
            subprocess.CompletedProcess([], 128, "", "fatal: could not read Username"),
            RuntimeError("git ls-remote timed out after 30s"),
            RuntimeError("git executable not found on PATH"),
            OSError("exec format error"),
        ):
            with self.subTest(answer=answer):
                self.answer = answer
                self.assertEqual(self.tip(), self.OTHER)
        self.assertEqual(self.reads(), 4)

    def test_a_listing_with_no_single_hex_head_reads_over_rest(self) -> None:
        sha = self.sha
        for stdout in (
            self.none_listed,
            self.near_name,
            self.only_main + self.only_main.replace(sha, self.OTHER),
            self.only_main.replace(sha, sha.upper()),
            self.only_main.replace(sha, sha[:39]),
        ):
            with self.subTest(stdout=stdout):
                self.answer = subprocess.CompletedProcess([], 0, stdout, "")
                self.assertEqual(self.tip(), self.OTHER)
        self.assertEqual(self.reads(), 5)

    def test_a_tag_named_like_the_branch_reads_over_rest(self) -> None:
        for stdout in (self.tagged, self.peeled):
            with self.subTest(stdout=stdout):
                self.answer = subprocess.CompletedProcess([], 0, stdout, "")
                self.assertEqual(self.tip(), self.OTHER)
        self.assertEqual(self.reads(), 2)

    def test_another_gh_host_reads_over_rest_with_no_listing(self) -> None:
        for host in ("ghe.example.com", "github.test"):
            with (
                self.subTest(host=host),
                mock.patch.dict(os.environ, {"GH_HOST": host}),
            ):
                self.assertEqual(self.tip(), self.OTHER)
        self.assertEqual(self.runs, [])
        self.assertEqual(self.reads(), 2)

    def test_an_unset_gh_host_lists_github_com(self) -> None:
        del os.environ["GH_HOST"]
        self.assertEqual(self.tip(), self.sha)
        self.assertEqual(self.reads(), 0)

    def test_a_failed_listing_and_rest_read_fail_closed(self) -> None:
        self.answer = RuntimeError("git ls-remote timed out after 30s")
        self.gh.rest[self.endpoint] = 404
        with self.assertRaises(policy.PolicyReadError):
            self.tip()

    def test_a_listed_tip_is_remembered(self) -> None:
        with policy.base_tips_remembered():
            self.assertEqual(self.tip(), self.sha)
            self.assertEqual(
                policy.remembered_base_tip("owner", "repo", "main"), self.sha
            )
        self.assertEqual(len(self.runs), 1)
        self.assertEqual(self.reads(), 0)


class PassedMainTip(unittest.TestCase):
    """main's tip the workflow step resolved with git ls-remote (MAIN_TIP_SHA)
    answers `_GreenMain.main_tip` and the approval and decision carries'
    tip with no REST read, for its own repository (GITHUB_REPOSITORY) and
    main only; anything else reads `git/ref/heads/<branch>` as before."""

    OTHER = "b" * 40

    def setUp(self) -> None:
        self.gh = GhFake().install(self)
        for branch in ("main", "release"):
            self.gh.rest[f"repos/{REPO}/git/ref/heads/{branch}"] = {
                "object": {"sha": self.OTHER}
            }

    def env(self, **values: str) -> None:
        patcher = mock.patch.dict(os.environ, values)
        patcher.start()
        self.addCleanup(patcher.stop)

    def reads(self) -> list[list[str]]:
        return [c for c in self.gh.calls if "/git/ref/" in c[-1]]

    def test_the_passed_tip_answers_with_no_read(self) -> None:
        self.env(MAIN_TIP_SHA=SHA, GITHUB_REPOSITORY=REPO)
        self.assertEqual(policy._GreenMain("owner", "repo").main_tip(), SHA)
        self.assertEqual(policy.carry_base_tip("owner", "repo", "main"), SHA)
        self.assertEqual(self.reads(), [])

    def test_one_judgment_sees_one_tip_of_main(self) -> None:
        self.env(MAIN_TIP_SHA=SHA, GITHUB_REPOSITORY=REPO)
        with policy.base_tips_remembered():
            self.assertEqual(policy.carry_base_tip("owner", "repo", "main"), SHA)
            self.assertEqual(policy.remembered_base_tip("owner", "repo", "main"), SHA)
        self.assertEqual(self.reads(), [])
        with policy.base_tips_remembered():
            self.assertEqual(
                policy.remembered_base_tip("owner", "repo", "main"), self.OTHER
            )
            self.assertEqual(policy.carry_base_tip("owner", "repo", "main"), self.OTHER)
        self.assertEqual(len(self.reads()), 1)

    def test_another_branch_repository_or_value_reads_the_ref(self) -> None:
        for branch, values in (
            ("release", {"MAIN_TIP_SHA": SHA, "GITHUB_REPOSITORY": REPO}),
            ("main", {"MAIN_TIP_SHA": SHA, "GITHUB_REPOSITORY": "owner/other"}),
            ("main", {"MAIN_TIP_SHA": "main", "GITHUB_REPOSITORY": REPO}),
            ("main", {"MAIN_TIP_SHA": "", "GITHUB_REPOSITORY": REPO}),
        ):
            with self.subTest(branch=branch, values=values):
                self.gh.calls.clear()
                with mock.patch.dict(os.environ, values):
                    self.assertEqual(
                        policy.carry_base_tip("owner", "repo", branch), self.OTHER
                    )
                    if branch == "main":
                        self.assertEqual(
                            policy._GreenMain("owner", "repo").main_tip(), self.OTHER
                        )
                self.assertEqual(len(self.reads()), 2 if branch == "main" else 1)


class CachedPullRequest(unittest.TestCase):
    """`cached_pull_request` serves a record the caller already read only for
    the same repository, number and head; anything else is None, so the
    caller reads it live."""

    def setUp(self) -> None:
        self.path = pathlib.Path(
            self.enterContext(tempfile.TemporaryDirectory()), "pull.json"
        )
        self.record = {
            "number": 7,
            "commits": 2,
            "base": {"ref": "main", "sha": SHA, "repo": {"full_name": REPO}},
            "head": {"ref": "feat/x", "sha": "b" * 40},
        }

    def cached(self, record: Any, head: str = "b" * 40) -> Any:
        self.path.write_text(
            json.dumps(record) if not isinstance(record, str) else record
        )
        return policy.cached_pull_request(str(self.path), REPO.upper(), 7, head)

    def test_the_same_number_and_head_serve_the_record(self) -> None:
        self.assertEqual(self.cached(self.record), self.record)

    def test_any_other_record_reads_live(self) -> None:
        other_repo = {"ref": "main", "sha": SHA, "repo": {"full_name": "owner/other"}}
        for record, head in (
            (self.record, "c" * 40),
            (self.record | {"number": 8}, "b" * 40),
            (self.record | {"number": "7"}, "b" * 40),
            (self.record | {"base": other_repo}, "b" * 40),
            (self.record | {"head": {"sha": "b" * 40}}, "b" * 40),
            ("{not json", "b" * 40),
            ([], "b" * 40),
        ):
            with self.subTest(record=record, head=head):
                self.assertIsNone(self.cached(record, head))
        self.assertIsNone(policy.cached_pull_request(None, REPO, 7, "b" * 40))
        self.assertIsNone(
            policy.cached_pull_request(str(self.path) + ".gone", REPO, 7, "b" * 40)
        )


class OwnReleaseEligibility(unittest.TestCase):
    """`dependabot_eligibility` sorts this organization's own releases under
    `fastTrack.own` only when the Dependabot policy the base names and the
    one the default branch names both name every update. Reuses
    DependabotEligibility's fake on a github_actions branch."""

    REF = "dependabot/github_actions/first-party-actions-0a1b2c3d4e"
    HEAD = DependabotEligibility.HEAD
    COMMITS = DependabotEligibility.COMMITS
    CI = DependabotEligibility.CI
    GATE = DependabotEligibility.GATE
    ACTIVITY = (
        f"repos/{REPO}/activity?ref=refs%2Fheads%2Fdependabot%2Fgithub_actions"
        "%2Ffirst-party-actions-0a1b2c3d4e&per_page=100"
    )
    entry = staticmethod(DependabotEligibility.entry)
    NAMES = (
        "melodic-software/ci-workflows/.github/actions/x",
        "melodic-software/ci-workflows/.github/actions/y",
    )
    OWN = {"fastTrack": {"own": ["melodic-software/*"]}}

    def fake(self, base_own: bool, main_own: bool) -> GhFake:
        message = (
            "build: Bump the first-party-actions group\n\n---\n"
            "updated-dependencies:\n"
            + "".join(
                f"- dependency-name: {n}\n  dependency-version: 0.75.0\n"
                "  update-type: version-update:semver-minor\n"
                for n in self.NAMES
            )
            + "...\n"
        )
        patch = "@@ -1 +1 @@\n" + "".join(
            f"-      - uses: {n}@{'1' * 40} # v0.74.0\n"
            f"+      - uses: {n}@{'2' * 40} # v0.75.0\n"
            for n in self.NAMES
        )
        gh = DependabotEligibility.fake(
            self,
            commits=[dependabot_commit(message=message)],
            files=[{"filename": ".github/workflows/ci.yml", "patch": patch}],
        )
        config = "updates:\n  - package-ecosystem: github-actions\n    directory: /\n"
        for sha, own, standards in (
            (SHA, base_own, STANDARDS_REPO),
            (MAIN_SHA, main_own, NEXT_STANDARDS_REPO),
        ):
            listed = {"autoMerge": {"reviewOnly": []}, **(self.OWN if own else {})}
            serve_policy(gh, sha, json.dumps(listed), standards)
            gh.rest[f"repos/{REPO}/contents/.github/dependabot.yml?ref={sha}"] = (
                file_payload(config)
            )
        gh.rest[f"repos/{REPO}/contents?ref={MAIN_SHA}"] = []
        return gh

    def eligibility(self) -> Any:
        pr = {
            "number": 7,
            "title": "build: Bump the first-party-actions group across 1 directory "
            "with 2 updates",
            "body": "".join(
                f"Updates `{n}` from 0.74.0 to 0.75.0\n" for n in self.NAMES
            ),
            "commits": len(self.commits),
            "changed_files": len(self.files),
            "base": {"sha": SHA},
            "head": {"sha": self.HEAD, "ref": self.REF},
            "user": {"login": "dependabot[bot]", "type": "Bot"},
        }
        return policy.dependabot_eligibility(
            REPO, 7, pr=pr, agent_identity=IDENTITY, main_sha=MAIN_SHA
        )

    def test_an_own_0x_minor_group_is_auto_when_both_copies_name_it(self) -> None:
        self.fake(base_own=True, main_own=True)
        result = self.eligibility()
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(result.dependabot.tier, "auto")
        self.assertEqual(result.dependabot.reasons, ())

    def test_an_own_0x_minor_group_is_not_auto_when_one_copy_lacks_own(
        self,
    ) -> None:
        for base_own, main_own in ((True, False), (False, True)):
            with self.subTest(base_own=base_own, main_own=main_own):
                self.fake(base_own=base_own, main_own=main_own)
                result = self.eligibility()
                self.assertFalse(result.eligible)
                self.assertEqual(result.dependabot.tier, "review")
                for name in self.NAMES:
                    self.assertIn(f"major:{name}", result.dependabot.reasons)
                    self.assertIn(f"publisher:{name}", result.dependabot.reasons)


class MergeHoldLabels(unittest.TestCase):
    """The binding adds labels to the built-in ones and removes none, as
    merge-holds.mjs `mergeHoldLabels` joins them (test_merge_holds_sync
    runs both)."""

    def test_the_join(self) -> None:
        self.assertEqual(policy.merge_hold_labels(), policy.MERGE_HOLD_LABELS)
        self.assertEqual(
            policy.merge_hold_labels([" On Hold ", "DO-NOT-MERGE", "", 7]),
            (*policy.MERGE_HOLD_LABELS, "On Hold"),
        )

    def test_the_binding_reader_takes_the_list_in_order(self) -> None:
        text = (
            "tracker:\n  config:\n    merge_hold_labels:\n"
            "      - b\n      - a\n      - c\n      - d\n      - e\n"
            "      - f\n      - g\n      - h\n      - i\n      - j\n      - k\n"
        )
        read = lambda path: text if path == policy.tracker_binding.YAML_PATH else None  # noqa: E731
        self.assertEqual(
            policy.tracker_binding.merge_hold_labels(read, policy.yaml_records),
            tuple("bacdefghijk"),
        )
        self.assertEqual(
            policy.tracker_binding.merge_hold_labels(
                lambda _: None, policy.yaml_records
            ),
            (),
        )
        self.assertEqual(
            policy.tracker_binding.merge_hold_labels(
                lambda _: "tracker:\n  provider: github\n", policy.yaml_records
            ),
            (),
        )


if __name__ == "__main__":
    unittest.main()
