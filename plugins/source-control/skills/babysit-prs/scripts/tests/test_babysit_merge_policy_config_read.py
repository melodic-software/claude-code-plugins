# test-scope: plugins/source-control/lib/parse-concern-value.sh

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

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

import babysit_merge_policy as policy
import babysit_merge_policy_config as policy_config
import babysit_merge_policy_config_read as config_read
import babysit_merge_policy_fixtures as fixtures
import babysit_merge_policy_gh as policy_gh
import babysit_merge_policy_models as policy_models
import babysit_merge_policy_standards as policy_standards
import babysit_merge_policy_types as policy_types
import babysit_merge_policy_yaml as policy_yaml
from babysit_merge_policy_fixtures import (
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
from diff_risk import MAX_COUNT

RETIRED_SOURCE_CONTROL = ".claude/source-control.md"


def with_setting(key: str, value: Any) -> str:
    return PIPELINE.replace("merge:\n", f"merge:\n  {key}: {value}\n")


class ReadConfigAt(unittest.TestCase):
    def assert_reads(self, key: str, *cases: tuple[str, Any, bool]) -> None:
        for text, expected, noted in cases:
            with self.subTest(text=text):
                config_fake(self, text)
                config = policy.read_config_at(REPO, SHA)
                self.assertEqual(getattr(config, key.replace("-", "_")), expected)
                self.assertEqual(config.rung, "C2")
                self.assertEqual(any(key in n for n in config.notes), noted)

    def assert_parse_error(self, config: Any, reason: str) -> None:
        self.assertRegex(
            config.error or "",
            rf"^config-parse-error: {policy.CONFIG_PATH} .*\({reason}.*\)\. "
            rf"To fix it, write .* in {policy.CONFIG_PATH} on the default branch, "
            r"then update the pull request from that branch\. Not a fix: ",
        )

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
        config_fake(self, with_setting("max-in-flight", over))
        head = policy.read_config_at(REPO, SHA)
        self.assertEqual(
            policy._run_max_in_flight(REPO, "main", SHA, head, shared=False),
            (1, "default-branch"),
        )
        self.assertTrue(any(str(over) in note for note in head.notes))
        base = dataclasses.replace(head, max_in_flight=10, notes=())
        self.assertEqual(policy.stricter_config(base, head).max_in_flight, 1)

    def test_max_in_flight_defaults_to_one_and_reads_a_count(self) -> None:
        key, limit = "max-in-flight", policy.MAX_IN_FLIGHT_CEILING
        self.assert_reads(
            key,
            (PIPELINE, 1, False),
            (with_setting(key, 5), 5, False),
            (with_setting(key, 0), 1, True),
            (with_setting(key, limit), limit, False),
            (with_setting(key, limit + 1), 1, True),
            (with_setting(key, "two"), 1, True),
        )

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
        key = "max-queue-ejections"
        self.assert_reads(
            key,
            (PIPELINE, 2, False),
            (with_setting(key, "3"), 3, False),
            (with_setting(key, str(policy.MAX_QUEUE_EJECTIONS_LIMIT)), 20, False),
            (with_setting(key, "0"), 2, True),
            (with_setting(key, str(policy.MAX_QUEUE_EJECTIONS_LIMIT + 1)), 2, True),
            (with_setting(key, "two"), 2, True),
        )

    def test_queue_ejection_infra_causes_default_to_every_cause(self) -> None:
        key = "queue-ejection-infra-causes"
        every = policy.QUEUE_EJECTION_INFRA_CAUSES
        self.assert_reads(
            key,
            (PIPELINE, every, False),
            (
                with_setting(key, "[kill-switch, rate-limit]"),
                ("kill-switch", "rate-limit"),
                False,
            ),
            (with_setting(key, "[]"), (), False),
            (with_setting(key, "[rate-limit, flaky]"), ("rate-limit",), True),
        )

    def test_max_verify_fails_defaults_to_three_and_a_bad_value_is_one(
        self,
    ) -> None:
        key = "max-verify-fails"
        self.assert_reads(
            key,
            (PIPELINE, 3, False),
            (with_setting(key, "1"), 1, False),
            (with_setting(key, "5"), 5, False),
            (with_setting(key, "0"), 1, True),
            (with_setting(key, "-3"), 1, True),
            (with_setting(key, "three"), 1, True),
            (with_setting(key, "''"), 1, True),
            (with_setting(key, "[]"), 1, True),
            (with_setting(key, "[3]"), 1, True),
            (with_setting(key, ""), 1, True),
            (with_setting(key, "\n    a: 1"), 1, True),
            (with_setting(key, "\n    - 3"), 1, True),
            (
                PIPELINE.replace(
                    "diff-check:\n", "diff-check:\n    max-verify-fails:\n"
                ),
                3,
                False,
            ),
        )

    def test_earlier_fail_supersede_defaults_to_latest_pass_and_a_bad_value_carries(
        self,
    ) -> None:
        key = "earlier-fail-supersede"
        self.assert_reads(
            key,
            (PIPELINE, "latest-pass", False),
            (with_setting(key, "latest-pass"), "latest-pass", False),
            (with_setting(key, "same-change-carries"), "same-change-carries", False),
            (with_setting(key, "carry"), "same-change-carries", True),
            (with_setting(key, "[latest-pass]"), "same-change-carries", True),
        )

    def test_verify_cap_attempts_defaults_to_one_and_a_bad_value_is_zero(
        self,
    ) -> None:
        key = "verify-cap-attempts"
        self.assert_reads(
            key,
            (PIPELINE, 1, False),
            (with_setting(key, "0"), 0, False),
            (with_setting(key, "2"), 2, False),
            (with_setting(key, "-1"), 0, True),
            (with_setting(key, "one"), 0, True),
            (with_setting(key, "''"), 0, True),
            (with_setting(key, "[1]"), 0, True),
        )

    def test_a_flow_mapping_max_verify_fails_turns_the_lane_off(self) -> None:
        for value in ("{}", "{a: 1}"):
            with self.subTest(value=value):
                config_fake(self, with_setting("max-verify-fails", value))
                config = policy.read_config_at(REPO, SHA)
                self.assertEqual(config.rung, "off")
                self.assert_parse_error(config, r"line \d+: \S")

    def test_risk_escalation_minutes_defaults_to_sixty_and_reads_minutes(
        self,
    ) -> None:
        key = "risk-escalation-minutes"
        self.assert_reads(
            key,
            (PIPELINE, 60, False),
            (with_setting(key, "0"), 0, False),
            (with_setting(key, "90"), 90, False),
            (with_setting(key, "-5"), 60, True),
            (with_setting(key, "an hour"), 60, True),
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
        self.assert_parse_error(config, r"line 2: \S")
        self.assertIsNone(config.agent_identity)

    def test_a_standards_repository_that_is_not_a_pair_names_the_fix(self) -> None:
        with self.assertRaisesRegex(
            policy_types.PolicyReadError,
            "^standards_repository 'nope' is not an owner/repo pair\\. To fix it, "
            f"write .* in {TEAM_YAML} on the default branch\\. Not a fix: ",
        ):
            policy_standards.names_standards("standards_repository: nope\n")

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
                self.assertEqual(config.rung, "off")
                self.assert_parse_error(config, "merge.authority holds a control")

    def test_a_max_changed_lines_that_is_not_a_count_is_off(self) -> None:
        for value in ("lots", "²", "-5"):
            with self.subTest(value=value):
                text = f"merge:\n  rung: C2\n  diff-check:\n    max-changed-lines: {value}\n"
                config_fake(self, text)
                config = policy.read_config_at(REPO, SHA)
                self.assertEqual((config.rung, config.max_changed_lines), ("off", None))
                self.assertTrue(config.notes)

    def test_a_number_out_of_range_names_the_range_and_the_fix(self) -> None:
        for block, setting, allowed in (
            (
                "merge:\n  diff-check:\n",
                "merge.diff-check.max-changed-lines",
                f"from 1 to {MAX_COUNT}",
            ),
            (
                "merge:\n  diff-check:\n",
                "merge.diff-check.max-changed-files",
                f"from 1 to {MAX_COUNT}",
            ),
            (
                "merge:\n",
                "merge.max-in-flight",
                f"from 1 to {policy.MAX_IN_FLIGHT_CEILING}",
            ),
            (
                "merge:\n",
                "merge.max-queue-ejections",
                f"from 1 to {policy_models.MAX_QUEUE_EJECTIONS_LIMIT}",
            ),
            (
                "merge:\n",
                "merge.quarantine-days",
                f"from 1 to {policy_models.MAX_QUARANTINE_DAYS}",
            ),
            ("merge:\n", "merge.risk-escalation-minutes", "of 0 or more"),
            ("merge:\n", "merge.max-verify-fails", "of 1 or more"),
            ("merge:\n", "merge.verify-cap-attempts", "of 0 or more"),
            (
                "adoption:\n",
                "adoption.idle-hours",
                f"from 1 to {policy_types.MAX_ADOPTION_IDLE_HOURS}",
            ),
            (
                "red-main:\n",
                "red-main.confirm-wait-minutes",
                f"from 0 to {policy_models.MAX_CONFIRM_WAIT_MINUTES}",
            ),
        ):
            with self.subTest(setting=setting):
                indent = " " * 2 * setting.count(".")
                key = setting.rpartition(".")[2]
                config_fake(self, f"{block}{indent}{key}: lots\n")
                (note,) = policy.read_config_at(REPO, SHA).notes
                self.assertTrue(note.startswith(f"{setting} 'lots' "), note)
                self.assertIn(f"whole number {allowed}", note)
                self.assertIn(
                    ". To fix it, write such a number, in digits with no leading zero, "
                    f"for {setting} in {policy.CONFIG_PATH} ",
                    note,
                )
                self.assertIn("on the default branch", note)
                self.assertIn("Not a fix: ", note)
                config_fake(self, f"{block}{indent}{key}: 1\n")
                self.assertEqual(policy.read_config_at(REPO, SHA).notes, ())

    def test_a_changed_limit_out_of_range_is_kept_with_a_note(self) -> None:
        for name in ("lines", "files"):
            setting = f"merge.diff-check.max-changed-{name}"
            for value, noted in (
                (0, True),
                (1, False),
                (MAX_COUNT, False),
                (MAX_COUNT + 1, True),
            ):
                with self.subTest(setting=setting, value=value):
                    config_fake(
                        self,
                        "merge:\n  rung: C2\n  diff-check:\n"
                        f"    max-changed-{name}: {value}\n",
                    )
                    config = policy.read_config_at(REPO, SHA)
                    self.assertEqual(config.rung, "C2")
                    self.assertEqual(getattr(config, f"max_changed_{name}"), value)
                    start = f"{setting} '{value}' is not a whole number from 1 to "
                    self.assertEqual(
                        [note.startswith(start) for note in config.notes],
                        [True] * noted,
                    )

    def test_every_other_note_names_the_file_and_a_fix_that_clears_it(self) -> None:
        merge, diff = "merge:\n  ", "merge:\n  diff-check:\n    "
        dependabot = "merge:\n  dependabot:\n    "
        status = (
            "models:\n  issue-status:\n    field-id: 7\n"
            '    options:\n      "2": ready\n    order:\n      - '
        )
        for setting, bad, fix, good in (
            ("merge.rung", f"{merge}rung: C9", "write one", f"{merge}rung: merge"),
            (
                "merge.report-only",
                f"{merge}report-only: yes",
                "write one of those values",
                f"{merge}report-only: true",
            ),
            (
                "merge.pin-hold",
                f"{merge}pin-hold: maybe",
                "write one of those values",
                f"{merge}pin-hold: true",
            ),
            (
                "merge.dependabot.mode",
                f"{dependabot}mode: on",
                "write one of those values",
                f"{dependabot}mode: enforce",
            ),
            (
                "merge.earlier-fail-supersede",
                f"{merge}earlier-fail-supersede: carry",
                "write one of those values",
                f"{merge}earlier-fail-supersede: same-change-carries",
            ),
            (
                "merge.lane-prs",
                f"{merge}lane-prs: sometimes",
                "write one of those values",
                f"{merge}lane-prs: gate",
            ),
            (
                "merge.synced-copy.apps",
                f"{merge}synced-copy:\n    apps: [sync-app]",
                "list only account ids",
                f"{merge}synced-copy:\n    apps: [42]",
            ),
            (
                "merge.queue-ejection-infra-causes",
                f"{merge}queue-ejection-infra-causes: [flaky]",
                "keep only names from that list",
                f"{merge}queue-ejection-infra-causes: [rate-limit]",
            ),
            (
                "merge.diff-check.floor-paths",
                f"{diff}floor-paths:\n      - glob: a",
                "give each row only a glob, a class (enforcement, gate or trust) and, "
                "with class gate, author-lift (true or false),",
                f"{diff}floor-paths:\n      - glob: a\n        class: trust",
            ),
            (
                "models.issue-status",
                f"{status}later",
                "correct that part (options gives each option id its own state, ",
                f"{status}ready",
            ),
        ):
            with self.subTest(setting=setting):
                config_fake(self, f"{bad}\n")
                (note,) = policy.read_config_at(REPO, SHA).notes
                self.assertTrue(note.startswith(f"{setting} "), note)
                self.assertIn(f". To fix it, {fix}", note)
                self.assertIn(
                    f"{setting} in {policy.CONFIG_PATH} on the default branch", note
                )
                self.assertIn(" Not a fix: removing the setting, or ", note)
                config_fake(self, f"{good}\n")
                self.assertEqual(policy.read_config_at(REPO, SHA).notes, ())

    def test_the_issue_status_note_states_what_clears_each_error(self) -> None:
        valid = (
            "models:\n  issue-status:\n    field-id: 1\n    options:\n"
            '      "2": ready\n      "3": parked\n    order: [ready, parked]\n'
            "    hold-states: [parked]\n"
        )
        config_fake(self, valid)
        self.assertEqual(policy.read_config_at(REPO, SHA).notes, ())
        for right, wrong, rule in (
            ('"3": parked', '"3": ready', "options gives each option id its own state"),
            ("[ready, parked]", "[ready]", "order lists each of those states once"),
            ("[ready, parked]", "[ready, parked, ready]", "order lists each of those"),
            ("states: [parked]", "states: [stuck]", "hold-states and ready-state name"),
        ):
            with self.subTest(wrong=wrong):
                config_fake(self, valid.replace(right, wrong))
                (note,) = policy.read_config_at(REPO, SHA).notes
                self.assertIn(rule, note)
                self.assertTrue(
                    note.endswith(
                        " Not a fix: removing the setting, or dropping a hold state "
                        "that the project field still has, to pass one change."
                    ),
                    note,
                )

    def test_a_number_with_a_leading_zero_is_told_to_drop_it(self) -> None:
        for setting in ("max-in-flight", "max-verify-fails"):
            with self.subTest(setting=setting):
                config_fake(self, f"merge:\n  {setting}: 05\n")
                (note,) = policy.read_config_at(REPO, SHA).notes
                self.assertIn("'05' is not a whole number ", note)
                self.assertIn(", in digits with no leading zero, ", note)
                config_fake(self, f"merge:\n  {setting}: 5\n")
                self.assertEqual(policy.read_config_at(REPO, SHA).notes, ())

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
        rungs = "c2-mechanical, c3-autonomous, full-autonomy or human-only"
        write = f"To fix it, write {rungs} for babysit_loop_merge in "
        for team, noted, fix in (
            (
                "babysit_loop_merge: {a: b}\n",
                "not in the YAML subset that is read here (line 1: flow mapping ",
                "To fix it, write each key once, in block style, ",
            ),
            ("babysit_loop_merge:\n  - human-only\n", "not a single value", write),
            ("babysit_loop_merge: c3-this-run\n", "not a known value", write),
            (502, "could not be read", "clear that error and run the gate again"),
        ):
            with self.subTest(team=team):
                gh = config_fake(self, PIPELINE, team)
                self.serve_retired_file(gh, "## babysit_loop_merge\n\nc2-mechanical\n")
                config = policy.read_config_at(REPO, SHA)
                self.assertIsNone(config.loop_merge)
                (note,) = config.notes
                self.assertIn(noted, note)
                self.assertIn(fix, note)
                self.assertIn(f" in {policy.repo_config.YAML_CONFIG_PATH} ", note)
                self.assertIn(" Not a fix: removing ", note)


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

        def read(path: str) -> str | None:
            return text if path == policy.tracker_binding.YAML_PATH else None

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
        with mock.patch.object(
            policy_yaml, "_issue_status_config", return_value=failed
        ):
            (note,) = config_read.read_config_at(
                REPO,
                SHA,
                lambda path, _sha: text if path == policy.CONFIG_PATH else None,
            ).notes
        self.assertIn(f"models.issue-status in {policy.CONFIG_PATH} could not", note)
        self.assertIn("no awk", note)
        self.assertIn("run the gate again. Not a fix: ", note)
        again = policy._issue_status_config(text)
        assert again is not None
        self.assertFalse(again.error)


def setUpModule() -> None:
    fixtures.start_policy_module()


def tearDownModule() -> None:
    fixtures.stop_policy_module()
