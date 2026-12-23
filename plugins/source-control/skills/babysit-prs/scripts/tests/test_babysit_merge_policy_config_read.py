# test-scope: plugins/source-control/lib/parse-concern-value.sh
"""Merge policy config reader, defaults, and declaration coverage tests."""

from __future__ import annotations

import dataclasses
import json
import pathlib
import sys
import tempfile
import unittest
from datetime import UTC, datetime, timedelta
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
import babysit_merge_policy_config as policy_config  # noqa: E402
import babysit_merge_policy_config_read as config_read  # noqa: E402
import babysit_merge_policy_gh as policy_gh  # noqa: E402  # outside-limit: the import works only after the sys.path change above
import babysit_merge_policy_models as policy_models  # noqa: E402
import babysit_merge_policy_types as policy_types  # noqa: E402
from babysit_merge_policy_fixtures import (  # noqa: E402
    IDENTITY,
    MAIN_SHA,
    PIPELINE,
    REPO,
    SHA,
    SOURCE_CONTROL,
    TEAM_YAML,
    GhFake,
    config_fake,
    file_payload,
)

RETIRED_SOURCE_CONTROL = ".claude/source-control.md"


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

    def test_invalid_settings_are_noted_in_field_order(self) -> None:
        text = (
            "merge:\n"
            "  rung: C9\n"
            "  earlier-fail-supersede:\n"
            "  verify-cap-attempts: -1\n"
            "  max-verify-fails:\n"
            "  queue-ejection-infra-causes:\n"
            "    - unknown-cause\n"
            "  diff-check:\n"
            "    max-changed-files: few\n"
            "    max-changed-lines: many\n"
        )
        config_fake(self, text)
        config = policy.read_config_at(REPO, SHA)
        self.assertEqual(
            [note.split(" ")[0] for note in config.notes],
            [
                "merge.rung",
                "merge.diff-check.max-changed-lines",
                "merge.diff-check.max-changed-files",
                "merge.queue-ejection-infra-causes",
                "merge.max-verify-fails",
                "merge.verify-cap-attempts",
                "merge.earlier-fail-supersede",
            ],
        )
        self.assertEqual(config.rung, "off")
        self.assertIsNone(config.max_changed_lines)
        self.assertIsNone(config.max_changed_files)
        self.assertEqual(config.queue_ejection_infra_causes, ())
        self.assertEqual(config.max_verify_fails, 1)
        self.assertEqual(config.verify_cap_attempts, 0)
        self.assertEqual(config.earlier_fail_supersede, "same-change-carries")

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

    NOT_READ: ClassVar[dict[str, Any]] = {
        "base_sha",
        "error",
        "notes",
        "loop_merge",
        "head_check_inputs",
    }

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


class IssueStatusConfigRead(unittest.TestCase):
    def test_a_failed_read_of_the_document_is_read_again(self) -> None:
        text = (
            'models:\n  issue-status:\n    field-id: 1\n    options:\n      "2": ready\n'
            "    order:\n      - ready\n"
        )
        with mock.patch.object(policy_gh, "run_command", side_effect=OSError("no awk")):
            failed = policy._issue_status_config(text)
        assert failed is not None
        self.assertIn("no awk", failed.error or "")
        again = policy._issue_status_config(text)
        assert again is not None
        self.assertFalse(again.error)


def setUpModule() -> None:
    fixtures.start_policy_module()


def tearDownModule() -> None:
    fixtures.stop_policy_module()
