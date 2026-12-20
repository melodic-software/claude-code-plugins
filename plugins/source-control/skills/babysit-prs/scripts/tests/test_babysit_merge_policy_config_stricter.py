# test-scope: plugins/source-control/lib/parse-concern-value.sh
"""Lane config, synced-copy, base-vs-main tightening, and checkout reader tests."""

from __future__ import annotations

import dataclasses
import pathlib
import sys
import tempfile
import unittest
from typing import Any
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
import babysit_merge_policy_dependabot as policy_dependabot  # noqa: E402
from babysit_merge_policy_fixtures import (  # noqa: E402
    IDENTITY,
    LANE_PIPELINE,
    MAIN_SHA,
    PIPELINE,
    REPO,
    SHA,
    SOURCE_CONTROL,
    TEAM_YAML,
    GhFake,
    config_fake,
    file_payload,
    gate,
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
        with mock.patch.object(
            policy_config, "_default_branch_config", return_value=on
        ):
            self.assertIs(policy.pin_holds(REPO), True)
        for error in (policy.PolicyReadError("x"), policy.StopReadError("y", "z")):
            with (
                self.subTest(type(error).__name__),
                mock.patch.object(
                    policy_config, "_default_branch_config", side_effect=error
                ),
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


class TheStricterOfBaseAndMainGoverns(fixtures.LaneAssessMixin, unittest.TestCase):
    """GitHub never moves a pull request's base SHA as the default branch
    advances, so the gate combines the merge config at the base with the one
    at the default branch head, taking the stricter value of each setting: a
    tightening on main reaches pull requests opened before it, and a pull
    request still cannot drop its own base's declaration. Expected values are
    the per-setting rules the owner decided."""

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
        result = self.lane_assess(post_merge=lambda _floor, _who: gate())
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
        result = self.lane_assess(post_merge=lambda _floor, _who: gate())
        self.assertIs(result.details["reportOnly"], True)

    def test_main_turning_the_rung_off_refuses(self) -> None:
        self.moved(LOOSE_PIPELINE, LOOSE_PIPELINE.replace("rung: C3", "rung: off"))
        self.lane_clear()
        result = self.lane_assess(post_merge=lambda _floor, _who: gate())
        self.assertEqual(result.reason, "rung-off:merge.rung")

    def test_main_dropping_the_pipeline_or_identity_stops_the_lane(self) -> None:
        for main in (
            None,
            LOOSE_PIPELINE.replace("  agent-identity: agent-lanes[bot]\n", ""),
        ):
            with self.subTest(main=main):
                self.moved(LOOSE_PIPELINE, main)
                self.lane_clear()
                result = self.lane_assess(post_merge=lambda _floor, _who: gate())
                self.assertEqual(result.reason, "authority-differs")
                self.assertEqual(result.inputs["identity"], IDENTITY)

    def test_an_implicit_and_an_explicit_pr_merge_authority_agree(self) -> None:
        implicit = LOOSE_PIPELINE.replace("  authority: pr-merge\n", "")
        for base, main in ((implicit, LOOSE_PIPELINE), (LOOSE_PIPELINE, implicit)):
            with self.subTest(base=base is implicit):
                self.moved(base, main)
                self.lane_clear()
                result = self.lane_assess(post_merge=lambda _floor, _who: gate())
                self.assertIs(result.enabled, True)

    def test_an_identity_differing_only_in_case_agrees(self) -> None:
        self.moved(
            LOOSE_PIPELINE,
            LOOSE_PIPELINE.replace("agent-lanes[bot]", "Agent-Lanes[bot]"),
        )
        self.lane_clear()
        result = self.lane_assess(post_merge=lambda _floor, _who: gate())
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
            policy_dependabot,
            "dependabot_eligibility",
            return_value=policy.Eligibility(True, None, "C2", dependabot=tier),
        ):
            result = self.lane_assess(post_merge=lambda _floor, _who: gate())
        self.assertIs(result.details["reportOnly"], True)
        self.assertEqual(result.details["dependabot"]["mode"], "report")

    def test_main_enabling_another_authority_disables_the_lane(self) -> None:
        self.moved(LOOSE_PIPELINE, LOOSE_PIPELINE.replace("pr-merge", "local-babysit"))
        self.lane_clear()
        result = self.lane_assess(post_merge=lambda _floor, _who: gate())
        self.assertEqual(result.reason, "authority-differs")
        self.assertIs(result.enabled, False)

    def test_an_unreadable_main_config_refuses(self) -> None:
        self.moved(LOOSE_PIPELINE, 502)
        self.lane_clear()
        with self.assertRaises(policy.PolicyReadError):
            self.lane_assess(post_merge=lambda _floor, _who: gate())

    def test_an_unparsable_main_config_stops(self) -> None:
        duplicate = LOOSE_PIPELINE.replace("merge:\n", "merge:\n  rung: C2\n")
        for main in ("merge: [unclosed\n", duplicate):
            with self.subTest(main=main):
                self.moved(LOOSE_PIPELINE, main)
                self.lane_clear()
                result = self.lane_assess(post_merge=lambda _floor, _who: gate())
                self.assertEqual(result.reason, "default-branch-unreadable")
                self.assertIs(result.enabled, False)
                self.assertEqual(result.inputs["identity"], IDENTITY)

    def test_an_unreadable_main_head_refuses(self) -> None:
        gh = self.moved(LOOSE_PIPELINE, LOOSE_PIPELINE)
        gh.rest[f"repos/{REPO}/git/ref/heads/trunk"] = 502
        self.lane_clear()
        with self.assertRaises(policy.PolicyReadError):
            self.lane_assess(post_merge=lambda _floor, _who: gate())

    def test_a_different_identity_on_main_stops(self) -> None:
        self.moved(
            LOOSE_PIPELINE, LOOSE_PIPELINE.replace("agent-lanes[bot]", "other[bot]")
        )
        self.lane_clear()
        result = self.lane_assess(post_merge=lambda _floor, _who: gate())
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
                self.lane_assess(post_merge=lambda _floor, _who: gate())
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
        with mock.patch.object(
            policy_config, "replace", wraps=dataclasses.replace
        ) as combine:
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


def setUpModule() -> None:
    fixtures.start_policy_module()


def tearDownModule() -> None:
    fixtures.stop_policy_module()
