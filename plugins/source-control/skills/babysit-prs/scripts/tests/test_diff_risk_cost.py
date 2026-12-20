from __future__ import annotations

import hashlib
import pathlib
import sys
import time
import unittest
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

import diff_risk
import diff_risk_reference as reference
from diff_risk import (
    AGENT_SURFACE_CODE,
    COST_CODE,
    COST_FINDING_CODE,
    PERMISSION_WIDENING_CODE,
    PRIVILEGED_TRIGGER_CODE,
    SECRET_EXPOSURE_CODE,
    Risk,
    RiskResult,
    holding,
    holds,
    person_reasons,
    score,
)
from test_diff_risk import _codes, _file, _input

WORKFLOW = ".github/workflows/nightly.yml"
PIPELINE = "conventions/pr-pipeline.yaml"
DECISION = "https://github.com/owner/repo/issues/40#issuecomment-1"


def _patch(*lines: str) -> str:
    return "@@ -1,1 +1,2 @@\n context\n" + "\n".join(lines)


def _cost(files, **kw):
    return score(_input(files=tuple(files), high_floor=False, **kw))


class _Finding(unittest.TestCase):
    def assert_reported(self, result):
        """Subscription or prepaid spend: reported, never a hold. This
        repository's own pr-pipeline.yaml is also a floor path, which holds on
        its own account."""
        codes = _codes(result)
        self.assertIn(COST_FINDING_CODE, codes)
        self.assertNotIn(COST_CODE, codes)
        held = [r.code for r in holding(result)]
        self.assertNotIn(COST_FINDING_CODE, held)
        self.assertEqual(
            [c for c in held if not c.startswith("high-path:")], [], result.reasons
        )

    def assert_not_cost(self, result):
        """No charge and no spend: nothing that can bill."""
        codes = _codes(result)
        self.assertNotIn(COST_CODE, codes)
        self.assertNotIn(COST_FINDING_CODE, codes)

    def assert_security_hold(self, result: RiskResult, code: str) -> None:
        """A credential or agent-surface change: a person's hold, never cost."""
        codes = _codes(result)
        self.assertIn(code, codes)
        self.assertNotIn(COST_CODE, codes)
        self.assertNotIn(COST_FINDING_CODE, codes)
        self.assertIn(code, [r.code for r in person_reasons(holding(result))])


class CostHold(_Finding):
    def test_infrastructure_as_code_holds_floor_or_not(self):
        for path in (
            "infra/Pulumi.yaml",
            "infra/Pulumi.yml",
            "infra/Pulumi.json",
            "infra/Pulumi.prod.yaml",
            "infra/Pulumi.prod.yml",
            "infra/Pulumi.prod.json",
            "infra/main.tf",
            "infra/main.tf.json",
            "infra/prod.tfvars",
            "infra/terraform.tfvars.json",
            "infra/prod.auto.tfvars.json",
            "infra/main.bicep",
            "infra/main.bicepparam",
            "deploy/azuredeploy.json",
            "deploy/azuredeploy.parameters.json",
            "deploy/azuredeploy.parameters.us.json",
            "deploy/prereq.azuredeploy.json",
            "deploy/prereqs/prereq.azuredeploy.parameters.json",
        ):
            with self.subTest(path=path):
                result = _cost([_file(path)])
                self.assertEqual(result.score, Risk.HIGH)
                self.assertIn(COST_CODE, _codes(result))

    def test_names_near_an_infrastructure_file_do_not_hold(self):
        for path in ("infra/main.json", "infra/tf.json", "deploy/azuredeploy.md"):
            with self.subTest(path=path):
                self.assertNotIn(COST_CODE, _codes(_cost([_file(path)])))

    def test_a_cited_owner_decision_clears_it(self):
        result = _cost([_file("infra/Pulumi.yaml")], cost_decision=DECISION)
        self.assertEqual(result.score, Risk.LOW)
        self.assertEqual(result.reasons, ())

    def test_a_non_cost_change_is_unchanged(self):
        self.assertEqual(score(_input()).reasons, ())
        docs = _file("docs/guide.md", patch=_patch("+runs-on: macos-26", "+cron: x"))
        self.assertNotIn(COST_CODE, _codes(_cost([docs])))

    def test_a_new_schedule_holds_unless_public(self):
        wf = _file(WORKFLOW, patch=_patch("+    - cron: '0 3 * * *'"))
        self.assert_not_cost(_cost([wf], public=True))
        for public in (False, None):
            with self.subTest(public=public):
                self.assertIn(COST_CODE, _codes(_cost([wf], public=public)))

    def test_a_larger_runner_holds_on_a_public_repository(self):
        for label in ("ubuntu-24.04-16-cores", "ubuntu-24.04-xlarge", "linux-gpu"):
            with self.subTest(label=label):
                wf = _file(WORKFLOW, patch=_patch(f"+    runs-on: {label}"))
                self.assertIn(COST_CODE, _codes(_cost([wf], public=True)))

    def test_standard_runners_are_free_on_a_public_repository(self):
        for label in ("ubuntu-24.04", "macos-26", "windows-2025"):
            with self.subTest(label=label):
                wf = _file(WORKFLOW, patch=_patch(f"+    runs-on: {label}"))
                self.assertNotIn(COST_CODE, _codes(_cost([wf], public=True)))

    def test_any_runner_or_macos_holds_unless_public(self):
        for public in (False, None):
            for line in ("+    runs-on: ubuntu-24.04", "+        os: [macos-26]"):
                with self.subTest(public=public, line=line):
                    wf = _file(WORKFLOW, patch=_patch(line))
                    self.assertIn(COST_CODE, _codes(_cost([wf], public=public)))

    def test_a_removed_line_does_not_hold(self):
        wf = _file(WORKFLOW, patch=_patch("-    - cron: '0 3 * * *'"))
        self.assertNotIn(COST_CODE, _codes(_cost([wf])))

    def test_a_workflow_with_no_patch_holds(self):
        wf = _file(WORKFLOW, has_patch=False)
        self.assertIn(COST_CODE, _codes(_cost([wf], public=True)))

    def test_model_spend_in_the_pipeline_config_is_reported(self):
        config = "docs/conventions/pr-pipeline.yaml"
        for line in (
            "+      model: opus",
            "+      effort: xhigh",
            "+    max-turns: 80",
        ):
            with self.subTest(line=line):
                reported = _file(config, patch=_patch(line))
                self.assert_reported(_cost([reported], public=True))


MODEL_WORKFLOW = (
    "permissions: {}\njobs:\n  judge:\n    steps:\n"
    "      - uses: melodic-software/ci-workflows/.github/actions/run-claude-cli@abc\n"
)


class ModelSpendDetections(_Finding):
    """S&C's four detections: credential reach, pipeline spend limits, a raised
    model-leg timeout, and a new model leg. Each reports only a line that
    moves spend, and holds only where it starts a real charge."""

    def test_an_added_model_credential_reference_holds_for_security(self):
        for name in (
            "AUTOMATIONS_CLAUDE_API_KEY",
            "LANES_CLAUDE_TOKEN",
            "CLAUDE_CODE_OAUTH_TOKEN",
            "OPENAI_API_KEY",
        ):
            with self.subTest(name=name):
                line = f"+          api-key: ${{{{ secrets.{name} }}}}"
                wf = _file(WORKFLOW, patch=_patch(line))
                self.assert_security_hold(
                    _cost([wf], public=True), SECRET_EXPOSURE_CODE
                )

    def test_a_moved_secret_does_not_hold(self):
        moved = _patch(
            "-          api-key: ${{ secrets.AUTOMATIONS_CLAUDE_API_KEY }}",
            "+        api-key: ${{ secrets.AUTOMATIONS_CLAUDE_API_KEY }}",
        )
        wf = _file(WORKFLOW, patch=moved)
        codes = _codes(_cost([wf], public=True))
        self.assertNotIn(COST_CODE, codes)
        self.assertNotIn(COST_FINDING_CODE, codes)
        self.assertNotIn(SECRET_EXPOSURE_CODE, codes)

    def test_a_changed_spend_limit_in_the_pipeline_config_is_reported(self):
        config = "docs/conventions/pr-pipeline.yaml"
        for line in (
            "+  review-rounds: 4",
            "-  turn-cap-restarts: 1",
            "+  restarts-per-run: 6",
            "+  fix-ci-restarts: 2",
            "+  admission-factor: 1.0",
            "+  admission-min-per-hour: 3",
            "+  wip-cap: 20",
            "+  min-cap: 20",
            "+  held-cap: 20",
            '+  pause-from: ""',
            "+    leg-timeout-minutes: 60",
            "+    credential: subscription",
        ):
            with self.subTest(line=line):
                reported = _file(config, patch=_patch(line))
                self.assert_reported(_cost([reported], public=True))

    def test_a_turn_share_line_as_in_10224_is_reported_not_held(self):
        config = "docs/conventions/pr-pipeline.yaml"
        patch = _patch(
            "+    tidy:",
            "+      entry: code-tidying:tidy-diff",
            "+      turn-share: 25",
            "+      cutoffs:",
            "+        max-files: 10",
        )
        result = _cost([_file(config, patch=patch)], public=True)
        self.assert_reported(result)
        self.assertIn(f"high-path:{config}", [r.code for r in holding(result)])
        self.assertEqual(person_reasons(holding(result)), [])
        consumer = _file("conventions/pr-pipeline.yaml", patch=patch)
        result = _cost([consumer], public=True)
        self.assert_reported(result)
        self.assertFalse(holds(result), result.reasons)

    def test_safe_pipeline_lines_do_not_hold(self):
        config = "docs/conventions/pr-pipeline.yaml"
        for patch in (
            _patch("+  # wip-cap: 9"),
            _patch("+"),
            _patch("+    description: Fixes prose."),
            _patch("-  review-rounds: 3 # old note", "+  review-rounds: 3 # new note"),
        ):
            with self.subTest(patch=patch):
                other = _file(config, patch=patch)
                codes = _codes(_cost([other], public=True))
                self.assertNotIn(COST_CODE, codes)
                self.assertNotIn(COST_FINDING_CODE, codes)

    def test_a_raised_timeout_on_a_model_workflow(self):
        for patch in (
            _patch("+    timeout-minutes: 45"),
            _patch("-    timeout-minutes: 30", "+    timeout-minutes: 45"),
            _patch(
                "-          leg-timeout-minutes: 10",
                "+          leg-timeout-minutes: 20",
            ),
        ):
            with self.subTest(patch=patch):
                wf = _file(WORKFLOW, patch=patch, contents=("", MODEL_WORKFLOW))
                self.assert_not_cost(_cost([wf], public=True))
                for public in (False, None):
                    self.assertIn(COST_CODE, _codes(_cost([wf], public=public)))

    def test_a_lowered_timeout_or_a_timeout_on_another_workflow_does_not_hold(self):
        lowered = _patch("-    timeout-minutes: 45", "+    timeout-minutes: 30")
        wf = _file(WORKFLOW, patch=lowered, contents=("", MODEL_WORKFLOW))
        self.assertNotIn(COST_CODE, _codes(_cost([wf], public=True)))
        raised = _patch("+    timeout-minutes: 45")
        plain = _file(WORKFLOW, patch=raised, contents=("", "jobs: {}\n"))
        self.assertNotIn(COST_CODE, _codes(_cost([plain], public=True)))

    def test_a_raised_timeout_on_an_unread_workflow(self):
        raised = _patch("+    timeout-minutes: 45")
        wf = _file(WORKFLOW, patch=raised, contents=None)
        result = _cost([wf], public=True)
        self.assert_not_cost(result)
        self.assertIn(
            PERMISSION_WIDENING_CODE, [r.code for r in person_reasons(holding(result))]
        )
        self.assertIn(COST_CODE, _codes(_cost([wf], public=None)))

    def test_a_raised_artifact_retention_holds_unless_public(self):
        for patch in (
            _patch("+          retention-days: 120"),
            _patch("-          retention-days: 5", "+          retention-days: 30"),
        ):
            with self.subTest(patch=patch):
                wf = _file(WORKFLOW, patch=patch, contents=("", "jobs: {}\n"))
                for public in (False, None):
                    self.assertIn(COST_CODE, _codes(_cost([wf], public=public)))
                self.assert_not_cost(_cost([wf], public=True))

    def test_an_added_retention_within_the_default_does_not_count(self):
        wf = _file(
            WORKFLOW,
            patch=_patch("+          retention-days: 7"),
            contents=("", "jobs: {}\n"),
        )
        for public in (True, False, None):
            codes = _codes(_cost([wf], public=public))
            self.assertNotIn(COST_CODE, codes)
            self.assertNotIn(COST_FINDING_CODE, codes)

    def test_a_lowered_artifact_retention_does_not_count(self):
        lowered = _patch(
            "-          retention-days: 30", "+          retention-days: 5"
        )
        wf = _file(WORKFLOW, patch=lowered, contents=("", "jobs: {}\n"))
        for public in (True, False):
            codes = _codes(_cost([wf], public=public))
            self.assertNotIn(COST_CODE, codes)
            self.assertNotIn(COST_FINDING_CODE, codes)

    def test_a_new_model_leg_holds_for_security(self):
        for action in (
            "melodic-software/ci-workflows/.github/actions/run-claude-cli@abc",
            "anthropics/claude-code-action@abc",
        ):
            with self.subTest(action=action):
                wf = _file(WORKFLOW, patch=_patch(f"+      - uses: {action}"))
                self.assert_security_hold(_cost([wf], public=True), AGENT_SURFACE_CODE)

    def test_a_repinned_model_leg_does_not_hold(self):
        bump = _patch(
            "-      - uses: anthropics/claude-code-action@aaa # v1",
            "+      - uses: anthropics/claude-code-action@bbb # v1.1",
        )
        wf = _file(WORKFLOW, patch=bump, contents=("", MODEL_WORKFLOW))
        codes = _codes(_cost([wf], public=True))
        self.assertNotIn(COST_CODE, codes)
        self.assertNotIn(AGENT_SURFACE_CODE, codes)


def _runner(value: str, public: bool | None = True) -> list[str]:
    head = f"jobs:\n  build:\n    runs-on: {value}\n    steps: []\n"
    wf = _file(WORKFLOW, patch=_patch(f"+    runs-on: {value}"), contents=("", head))
    return list(_codes(_cost([wf], public=public)))


class ReviewFindings(_Finding):
    """poteto's review of the first cut: each evasion it found now holds."""

    def test_adoption_does_not_exempt_a_cost_change(self):
        tf = _file("infra/main.tf")
        codes = _codes(_cost([tf], floor_exempt=frozenset({"infra/main.tf"})))
        self.assertIn(COST_CODE, codes)

    def test_a_file_renamed_into_a_workflow_or_pipeline_path_holds(self):
        for path in (WORKFLOW, "docs/conventions/pr-pipeline.yaml"):
            with self.subTest(path=path):
                moved = _file(
                    path,
                    status="renamed",
                    previous_path="docs/draft.yml",
                    patch=_patch("+  name: x"),
                )
                self.assertIn(COST_CODE, _codes(_cost([moved], public=True)))
        within = _file(
            WORKFLOW,
            status="renamed",
            previous_path=".github/workflows/old.yml",
            patch=_patch("+  name: x"),
            contents=("", "jobs: {}\n"),
        )
        self.assertNotIn(COST_CODE, _codes(_cost([within], public=True)))

    def test_a_flow_style_schedule_holds_unless_public(self):
        for line in (
            "+  schedule: [{cron: '0 3 * * *'}]",
            "+on: {schedule: [{cron: '0 3 * * *'}]}",
            '+  "cron": "0 3 * * *"',
        ):
            with self.subTest(line=line):
                wf = _file(WORKFLOW, patch=_patch(line))
                self.assert_not_cost(_cost([wf], public=True))
                self.assertIn(COST_CODE, _codes(_cost([wf], public=False)))

    def test_a_non_literal_or_unlisted_runner_holds_on_a_public_repository(self):
        for value in (
            "${{ vars.RUNNER }}",
            "${{ format('{0}-xl', 'ubuntu') }}",
            "big-runner",
            "ubuntu-24.04-16-cores",
            "[gpu-a100]",
        ):
            with self.subTest(value=value):
                self.assertIn(COST_CODE, _runner(value))

    def test_a_runner_group_or_labels_mapping_holds(self):
        head = (
            "jobs:\n  build:\n    runs-on:\n      group: larger-runners\n"
            "      labels: ubuntu-24.04\n    steps: []\n"
        )
        patch = _patch(
            "+    runs-on:",
            "+      group: larger-runners",
            "+      labels: ubuntu-24.04",
        )
        wf = _file(WORKFLOW, patch=patch, contents=("", head))
        self.assertIn(COST_CODE, _codes(_cost([wf], public=True)))

    _RUNNER_FORMS = (
        '  build:\n    "runs-on": {}\n    steps: []\n',
        "  build:\n    'runs-on': {}\n    steps: []\n",
        "  build: {{runs-on: {}, steps: []}}\n",
        '  build: {{"runs-on": {}, "steps": []}}\n',
        "  build: {{steps: [], runs-on: {}}}\n",
        "  build: {{steps: [],\n    runs-on: {}}}\n",
    )

    def _form(self, form: str, value: str, public: bool, read: bool = True):
        body = form.format(value)
        added = _patch(*(f"+{line}" for line in body.splitlines()))
        contents = ("", f"jobs:\n{body}") if read else None
        wf = _file(WORKFLOW, patch=added, contents=contents)
        return _codes(_cost([wf], public=public))

    def test_a_runner_holds_however_its_key_is_written(self):
        for form in self._RUNNER_FORMS:
            for value in ("big-runner", "[gpu-a100]", "{group: larger-runners}"):
                for read in (True, False):
                    with self.subTest(form=form, value=value, read=read):
                        self.assertIn(COST_CODE, self._form(form, value, True, read))
            with self.subTest(form=form, public=False):
                self.assertIn(COST_CODE, self._form(form, "ubuntu-24.04", False))

    def test_a_free_runner_under_a_quoted_or_flow_key_does_not_hold(self):
        for form in self._RUNNER_FORMS[:-1]:
            for value in ("ubuntu-24.04", "[self-hosted, gpu-a100]"):
                with self.subTest(form=form, value=value):
                    self.assertNotIn(COST_CODE, self._form(form, value, True))

    def test_a_flow_runner_in_a_comment_does_not_hold(self):
        line = "# build: {runs-on: big-runner}"
        wf = _file(WORKFLOW, patch=_patch(f"+{line}"), contents=("", f"{line}\n"))
        self.assertNotIn(COST_CODE, _codes(_cost([wf], public=True)))

    def test_a_block_runner_under_a_quoted_key_holds(self):
        lines = ('    "runs-on":', "      group: larger-runners")
        head = "jobs:\n  build:\n" + "\n".join(lines) + "\n    steps: []\n"
        added = _patch(*(f"+{line}" for line in lines))
        for contents in (("", head), None):
            with self.subTest(contents=contents):
                wf = _file(WORKFLOW, patch=added, contents=contents)
                self.assertIn(COST_CODE, _codes(_cost([wf], public=True)))

    def test_a_model_action_holds_however_its_key_is_written(self):
        name = "anthropics/claude-code-action@v1"
        for line in (
            f'+      - "uses": {name}',
            f"+      - 'uses': {name}",
            f"+      - {{uses: {name}}}",
            f'+      - {{"uses": "{name}"}}',
        ):
            with self.subTest(line=line):
                wf = _file(WORKFLOW, patch=_patch(line), contents=("", "jobs: {}\n"))
                self.assert_security_hold(_cost([wf], public=True), AGENT_SURFACE_CODE)

    def test_a_quoted_local_uses_has_its_timeouts_read(self):
        base = 'jobs:\n  a:\n    "uses": ./.github/workflows/leg.yml\n    with:\n'
        old, new = ("      leg-timeout-minutes: 30", "      leg-timeout-minutes: 90")
        wf = _file(
            WORKFLOW,
            patch=_patch(f"-{old}", f"+{new}"),
            contents=(f"{base}{old}\n", f"{base}{new}\n"),
        )
        self.assertIn(COST_CODE, _codes(_cost([wf], public=False)))

    def test_a_raised_retention_holds_however_its_key_is_written(self):
        for line in (
            '+          "retention-days": 120',
            "+        with: {name: logs, retention-days: 120}",
        ):
            with self.subTest(line=line):
                wf = _file(WORKFLOW, patch=_patch(line), contents=("", "jobs: {}\n"))
                self.assertIn(COST_CODE, _codes(_cost([wf], public=False)))

    def _change(self, base: str, head: str, public: bool = True) -> RiskResult:
        patch = _patch(
            *(f"-{line}" for line in base.splitlines()),
            *(f"+{line}" for line in head.splitlines()),
        )
        wf = _file(
            WORKFLOW,
            patch=patch,
            contents=(f"jobs:\n{base}", f"jobs:\n{head}"),
        )
        return _cost([wf], public=public)

    def test_a_block_runner_holds_however_its_value_is_laid_out(self):
        for value in (
            "\n    - big-runner",
            "\n      - big-runner",
            "\n# a note\n      - big-runner",
            "\n\n      # a note\n      - big-runner",
            "\n      big-runner",
            "\n      [big-runner]",
            "\n      {group: larger-runners}",
            '\n      "group": larger-runners\n      labels: ubuntu-24.04',
            "\n      group: larger-runners",
            "\n      'labels': big-runner",
            " >-\n      big-runner",
        ):
            for key in ("runs-on", '"runs-on"'):
                with self.subTest(value=value, key=key):
                    head = f"  a:\n    {key}:{value}\n    steps: []\n"
                    self.assertIn(COST_CODE, _codes(self._change("", head)))

    def test_a_free_block_runner_does_not_hold(self):
        for value in (
            "\n    - ubuntu-24.04",
            "\n      # a note\n      - self-hosted",
            "\n      ubuntu-24.04",
            "\n      [self-hosted, gpu-a100]",
            "\n      type: string\n      description: >-\n        The runner label.",
        ):
            with self.subTest(value=value):
                head = f"  a:\n    runs-on:{value}\n    steps: []\n"
                self.assertNotIn(COST_CODE, _codes(self._change("", head)))

    def test_a_step_after_a_list_item_runner_key_is_not_a_runner(self):
        head = "  a:\n    include:\n    - runs-on:\n    - other: value\n"
        self.assertNotIn(COST_CODE, _codes(self._change("", head)))

    def test_an_edit_to_a_folded_runner_holds(self):
        job = "  a:\n    runs-on: >-\n      {}\n    steps: []\n"
        changed = self._change(job.format("small"), job.format("big-runner"))
        self.assertIn(COST_CODE, _codes(changed))

    def test_a_flow_runner_that_cannot_be_read_holds(self):
        for job in (
            '  a: {runs-on: {group: "${{ vars.GROUP }}"}, steps: []}\n',
            "  a: {runs-on: [\"${{ matrix['os'] }}\"], steps: []}\n",
        ):
            with self.subTest(job=job):
                self.assertIn(COST_CODE, _codes(self._change("", job)))

    def test_a_hash_inside_quotes_does_not_hide_a_flow_runner(self):
        job = '  a: {name: "Build #1", runs-on: big-runner, steps: []}\n'
        self.assertIn(COST_CODE, _codes(self._change("", job)))

    def test_a_comment_after_a_flow_mapping_is_not_a_runner(self):
        job = "  a: {steps: []} # was {runs-on: big-runner}\n"
        self.assertNotIn(COST_CODE, _codes(self._change("", job)))

    def test_text_in_a_script_does_not_cancel_a_new_runner(self):
        block = "  b:\n    runs-on:\n      - big-runner\n    steps: []\n"
        for script in (
            """      - run: |\n          echo '{"runs-on": "big-runner"}'\n""",
            "      - run: |\n          runs-on:\n          - big-runner\n",
            "      - run: |\n          runs-on: # one\n            - big-runner\n",
            '      - run: |\n          runs-on":\n            - big-runner\n',
            '      - run: |\n          {\n            "runs-on": "big-runner"\n          }\n',
        ):
            with self.subTest(script=script):
                base = f"  a:\n    steps:\n{script}"
                self.assertIn(COST_CODE, _codes(self._change(base, block)))

    def test_a_group_spelled_with_a_space_in_a_script_does_not_cancel_a_new_group(self):
        script = "      - run: |\n          runs-on:\n            group : big\n"
        block = "  b:\n    runs-on:\n      group: big\n    steps: []\n"
        base = f"  a:\n    steps:\n{script}"
        self.assertIn(COST_CODE, _codes(self._change(base, block)))

    def test_text_in_a_script_does_not_cancel_a_model_step_or_a_retention(self):
        step = "      - uses: anthropics/claude-code-action@v1\n"
        script = '          "uses": "anthropics/claude-code-action@v1"\n'
        self.assert_security_hold(self._change(script, step), AGENT_SURFACE_CODE)
        new, old = (
            "          retention-days: 365\n",
            '          "retention-days": 365\n',
        )
        self.assertIn(COST_CODE, _codes(self._change(old, new, False)))

    def test_a_quote_in_a_tag_does_not_hide_the_next_line(self):
        text = 'jobs: !t\' {a: {name: "x\n  # y", permissions: {contents: write}}}\n'
        self.assertIn(
            "contents: write", "\n".join(diff_risk._code_lines(text.split("\n")))
        )

    def test_a_comment_beside_the_runner_key_does_not_hide_its_list(self):
        job = "  a:\n    runs-on: # pick one\n      - {}\n    steps: []\n"
        base, head = job.format("ubuntu-24.04"), job.format("big-runner")
        wf = _file(
            WORKFLOW,
            patch=_patch("-      - ubuntu-24.04", "+      - big-runner"),
            contents=(base, head),
        )
        self.assertIn(COST_CODE, _codes(_cost([wf], public=True)))

    def test_a_runner_on_its_own_line_of_a_flow_mapping_counts_once(self):
        flow = "  a: {{\n    steps: [],\n    runs-on: {}\n  }}\n"
        block = "  {}:\n    runs-on:\n      - big-runner\n    steps: []\n"
        changed = self._change(
            flow.format("big-runner"), block.format("a") + block.format("b")
        )
        self.assertIn(COST_CODE, _codes(changed))

    def test_an_unchanged_flow_runner_does_not_hold(self):
        job = "  a: {{name: {}, runs-on: big-runner, steps: []}}\n"
        base, head = job.format("old") + "  b: {}\n", job.format("old") + "  c: {}\n"
        wf = _file(
            WORKFLOW, patch=_patch("-  b: {}", "+  c: {}"), contents=(base, head)
        )
        self.assertNotIn(COST_CODE, _codes(_cost([wf], public=True)))

    def test_a_comma_before_a_free_runner_does_not_hold(self):
        head = (
            "  a:\n    name: Build, test,\n    runs-on: ubuntu-24.04\n    steps: []\n"
        )
        self.assertNotIn(COST_CODE, _codes(self._change("", head)))

    def test_a_removed_comment_does_not_cancel_a_retention(self):
        step = "        with: {name: logs, retention-days: 365}\n"
        for new in (step, "          retention-days: 365\n"):
            for old in (
                f"        # {step.strip()}\n",
                "        # retention-days: 365\n",
            ):
                with self.subTest(old=old, new=new):
                    self.assertIn(COST_CODE, _codes(self._change(old, new, False)))

    def test_a_retention_written_another_way_is_still_compared(self):
        flow = "        with: {{name: {}, retention-days: 365}}\n"
        plain = '          "retention-days": 365\n'
        for old, new in (
            (flow.format("a"), flow.format("b")),
            (plain, flow.format("a")),
            (plain.replace('"', ""), plain),
        ):
            with self.subTest(old=old, new=new):
                self.assertNotIn(COST_CODE, _codes(self._change(old, new, False)))

    def test_every_retention_on_a_line_is_read(self):
        new = "        x: [{retention-days: 7}, {retention-days: 400}]\n"
        self.assertIn(COST_CODE, _codes(self._change("", new, False)))

    def test_a_commented_retention_does_not_hold(self):
        new = "        # with: {name: logs, retention-days: 365}\n"
        self.assertNotIn(COST_CODE, _codes(self._change("", new, False)))

    def test_a_model_step_taken_out_of_a_comment_holds(self):
        for key in ("uses", '"uses"'):
            live = f"      - {key}: anthropics/claude-code-action@v1\n"
            with self.subTest(key=key):
                changed = self._change(f"      # {live.strip()}\n", live)
                self.assert_security_hold(changed, AGENT_SURFACE_CODE)

    def test_a_reworded_comment_about_a_model_package_does_not_hold(self):
        note = "      # {} @anthropic-ai/claude-code\n"
        changed = self._change(note.format("uses"), note.format("runs"))
        self.assertNotIn(AGENT_SURFACE_CODE, _codes(changed))

    def test_a_model_step_after_a_nested_uses_key_holds(self):
        line = "      - {name: uses:a,uses: anthropics/claude-code-action@v1}"
        self.assertEqual(
            diff_risk._new_model_legs([line], []),
            ["new model leg anthropics/claude-code-action"],
        )
        self.assert_security_hold(self._change("", line + "\n"), AGENT_SURFACE_CODE)

    def test_an_over_long_retention_value_holds_with_its_reason(self):
        line = "        retention-days: " + "9" * 5000
        self.assertEqual(
            diff_risk._raised_retention([line], []),
            ["retention raised to a 5000-digit value"],
        )
        self.assertIn(COST_CODE, _codes(self._change("", line + "\n", False)))

    def test_leading_zeros_do_not_lengthen_a_retention_value(self):
        line = "        retention-days: " + "0" * 5000 + "7"
        self.assertEqual(diff_risk._raised_retention([line], []), [])

    def test_a_longer_retention_value_holds_past_a_removed_long_one(self):
        key = "        retention-days: "
        for removed, added, reason in (
            ("1" + "0" * 21, "9" * 23, "retention raised to " + "9" * 23),
            ("9" * 5000, "9" * 5001, "retention raised to a 5001-digit value"),
            (
                "0" * 5000 + "1" + "0" * 21,
                "0" * 10 + "9" * 23,
                "retention raised to " + "9" * 23,
            ),
            ("30", "60", "retention raised to 60"),
            ("1" * 40, "9" * 40, "retention raised to " + "9" * 40),
            ("1" * 41, "9" * 41, "retention raised to a 41-digit value"),
        ):
            with self.subTest(removed=len(removed), added=len(added)):
                self.assertEqual(
                    diff_risk._raised_retention([key + added], [key + removed]),
                    [reason],
                )
                self.assertEqual(
                    diff_risk._raised_retention([key + removed], [key + added]), []
                )

    def test_a_value_the_length_of_the_default_holds_only_above_it(self):
        key = "        retention-days: "
        self.assertEqual(
            diff_risk._raised_retention([key + "95"], []), ["retention raised to 95"]
        )
        self.assertEqual(diff_risk._raised_retention([key + "85"], []), [])

    def test_long_hostile_lines_are_read_in_linear_time(self):
        for line, runners in (
            ("{runs-on:${{" * 17_000, ["$"]),
            (" " * 200_000 + "x", []),
            ('!"" ' * 50_000, []),
            ('"key":"value",' * 14_300, []),
            ("x: " + '""' * 100_000, []),
            ("uses:" * 8000, []),
            ('"uses":' * 5800, []),
            ('"x"' * 20_000 + " !" + "'b'a" * 10_000, []),
            ('"k"' + " " * 100_000 + ": !" + '""' * 50_000, []),
        ):
            with self.subTest(line=line[:12]):
                started = time.process_time()
                found = (
                    diff_risk._new_runners(None, [line], True),
                    diff_risk._raised_retention([line], []),
                    diff_risk._new_model_legs([line], []),
                    diff_risk._uncommented(line, ""),
                )
                self.assertLess(time.process_time() - started, 2)
                self.assertEqual(found, (runners, [], [], (line, "")))

    def test_free_standard_runners_do_not_hold_on_a_public_repository(self):
        for value in (
            "ubuntu-24.04",
            "ubuntu-latest",
            "ubuntu-24.04-arm",
            "windows-2025",
            "macos-26",
            "melodic-ubuntu-24.04-x64",
            "[ubuntu-24.04]",
            "[self-hosted, gpu-a100]",
        ):
            with self.subTest(value=value):
                self.assertNotIn(COST_CODE, _runner(value))

    def test_an_existing_runner_expression_does_not_hold(self):
        base = "jobs:\n  build:\n    runs-on: ${{ inputs.runner }}\n"
        wf = _file(
            WORKFLOW,
            patch=_patch("+    timeout-minutes: 5"),
            contents=(base, base + "    timeout-minutes: 5\n"),
        )
        self.assertNotIn(COST_CODE, _codes(_cost([wf], public=True)))

    def test_the_runner_check_reads_runs_on_values_only(self):
        wf = _file(
            WORKFLOW,
            patch=_patch("+        run: git lfs pull --include=assets-large"),
            contents=("", "jobs: {}\n"),
        )
        self.assertNotIn(COST_CODE, _codes(_cost([wf], public=True)))

    def test_a_concurrency_group_does_not_hold(self):
        head = "concurrency:\n  group: ${{ github.ref }}\njobs: {}\n"
        wf = _file(
            WORKFLOW, patch=_patch("+  group: ${{ github.ref }}"), contents=("", head)
        )
        self.assertNotIn(COST_CODE, _codes(_cost([wf], public=True)))

    def test_windows_or_macos_in_a_matrix_holds_on_a_private_repository(self):
        for line in ("+        os: [windows-2025]", "+          - macos-26"):
            with self.subTest(line=line):
                wf = _file(WORKFLOW, patch=_patch(line), contents=("", "jobs: {}\n"))
                self.assertIn(COST_CODE, _codes(_cost([wf], public=False)))

    def test_model_flags_in_a_workflow_are_not_cost(self):
        for line in (
            "+          claude_args: --model opus",
            "+          claude_args: --max-turns 200",
        ):
            with self.subTest(line=line):
                wf = _file(WORKFLOW, patch=_patch(line), contents=("", "jobs: {}\n"))
                for public in (True, False, None):
                    with self.subTest(public=public):
                        self.assert_not_cost(_cost([wf], public=public))

    def test_a_file_under_a_pulumi_project_holds(self):
        program = _file("infra/Program.cs")
        held = _cost([program], pulumi_dirs=("infra",))
        self.assertIn(COST_CODE, _codes(held))
        root = _cost([_file("README.md")], pulumi_dirs=("",))
        self.assertIn(COST_CODE, _codes(root))
        elsewhere = _cost([_file("docs/x.md")], pulumi_dirs=("infra",))
        self.assertNotIn(COST_CODE, _codes(elsewhere))


class SecurityAndCostHolds(_Finding):
    """S&C's hold findings at f5d53282: each shape its probe passed now holds."""

    def _wf(self, *lines, contents=("", "jobs: {}\n")):
        return _file(WORKFLOW, patch=_patch(*lines), contents=contents)

    def test_any_pipeline_change_off_the_safe_list_is_reported(self):
        config = "docs/conventions/pr-pipeline.yaml"
        for patch in (
            _patch("+  review: {review-rounds: 9}"),
            _patch('+      "model": opus'),
            _patch("+    verify-pr: code-xhigh", "-    verify-pr: review"),
            _patch("+        base-turns: 900", "-        base-turns: 75"),
            _patch("+      large: run", "-      large: split"),
            _patch("+    max-in-flight: 50", "-    max-in-flight: 2"),
            _patch("+      - activity: verify-pr"),
            _patch("+      max-turns: *big"),
            _patch("+  quarantine-days: 7"),
        ):
            with self.subTest(patch=patch):
                reported = _file(config, patch=patch)
                self.assert_reported(_cost([reported], public=True))

    def test_a_value_swap_between_pipeline_profiles_is_reported(self):
        config = "docs/conventions/pr-pipeline.yaml"
        swap = (
            "@@ -10,3 +10,3 @@\n   review:\n-    max-turns: 60\n+    max-turns: 10\n"
            "@@ -20,3 +20,3 @@\n   summary:\n-    max-turns: 10\n+    max-turns: 60"
        )
        self.assert_reported(_cost([_file(config, patch=swap)], public=True))

    def test_any_net_new_secret_reference_holds_for_security(self):
        for line in (
            "+  KEY: ${{ secrets['ANTHROPIC_API_KEY'] }}",
            "+  ALL: ${{ toJSON(secrets) }}",
            "+    secrets: inherit",
            "+  K: ${{ secrets.ANTHROPIC_KEY }}",
            "+  K: ${{ secrets.LANE_TOKEN }}",
            "+  K: ${{ secrets.claude_x }}",
        ):
            with self.subTest(line=line):
                result = _cost([self._wf(line)], public=True)
                self.assert_security_hold(result, SECRET_EXPOSURE_CODE)

    def test_claude_actions_match_in_any_case_and_any_claude_code_name(self):
        for line in (
            "+      - uses: Anthropics/Claude-Code-Action@v1",
            "+      - uses: anthropics/claude-code-base-action@v1",
            "+      - uses: docker://ghcr.io/anthropics/claude-code:latest",
            "+      - uses: Org/Repo/.github/actions/Run-Claude-CLI@abc",
        ):
            with self.subTest(line=line):
                result = _cost([self._wf(line)], public=True)
                self.assert_security_hold(result, AGENT_SURFACE_CODE)

    def test_a_run_line_invoking_the_claude_code_package_holds_for_security(self):
        wf = self._wf("+        run: npx @anthropic-ai/claude-code -p hi")
        self.assert_security_hold(_cost([wf], public=True), AGENT_SURFACE_CODE)

    def test_a_raised_timeout_on_a_claude_code_base_action_workflow(self):
        def text(minutes: str) -> str:
            return (
                f"permissions: {{}}\njobs:\n  a:\n    timeout-minutes: {minutes}\n"
                "    steps:\n      - uses: Anthropics/Claude-Code-Base-Action@v1\n"
            )

        wf = self._wf(
            "-    timeout-minutes: 30",
            "+    timeout-minutes: 45",
            contents=(text("30"), text("45")),
        )
        self.assert_not_cost(_cost([wf], public=True))
        self.assertIn(COST_CODE, _codes(_cost([wf], public=False)))

    def test_the_multi_agent_role_defaults_are_no_charge(self):
        defaults = _file(
            "plugins/multi-agent/reference/defaults.yaml",
            patch=_patch("+  model: fable", "-  model: opus"),
        )
        self.assertNotIn(COST_CODE, _codes(_cost([defaults])))
        self.assertIn(COST_CODE, _codes(_cost([_file("infra/main.tf")])))

    def test_a_real_charge_beside_subscription_spend_holds_and_reports(self):
        wf = _file(PIPELINE, patch=_patch("+      model: opus"))
        result = _cost([wf, _file("infra/main.tf")], public=True)
        self.assertIn(COST_CODE, _codes(result))
        self.assertIn(COST_FINDING_CODE, _codes(result))
        self.assertTrue(holds(result))

    def test_an_owner_decision_clears_the_hold_and_keeps_the_finding(self):
        wf = _file(PIPELINE, patch=_patch("+      model: opus"))
        files = [wf, _file("infra/main.tf")]
        result = _cost(files, public=True, cost_decision=DECISION)
        self.assertEqual(_codes(result), (COST_FINDING_CODE,))
        self.assertFalse(holds(result))

    def test_an_owner_cost_decision_does_not_clear_a_security_hold(self):
        wf = self._wf(
            "+  K: ${{ secrets.LANE_TOKEN }}",
            "+      - uses: anthropics/claude-code-action@abc",
        )
        result = _cost([wf], public=True, cost_decision=DECISION)
        self.assert_security_hold(result, SECRET_EXPOSURE_CODE)
        self.assert_security_hold(result, AGENT_SURFACE_CODE)

    def test_an_unlisted_base_tree_fails_closed(self):
        result = _cost([_file("infra/Program.cs")], pulumi_dirs=None)
        self.assertIn(COST_CODE, _codes(result))


def _jobs(a: str, b: str = "300", steps: str = "") -> str:
    a_line = f"    timeout-minutes: {a}\n" if a else ""
    b_line = f"    timeout-minutes: {b}\n" if b else ""
    return (
        "jobs:\n  a:\n    runs-on: ubuntu-24.04\n" + a_line + "    steps:\n" + steps
        + "      - uses: anthropics/claude-code-action@v1\n"
        "  b:\n    runs-on: ubuntu-24.04\n" + b_line + "    steps: []\n"
    )  # fmt: skip


class LowRatedShapes(_Finding):
    """S&C's LOW-rated probe rows on #9224 (#9241): the timeout shapes that
    bill off a public repository, a composite action's model leg, the secret
    and runner gaps in checks the hold makes, and the accepted move."""

    def assert_charge(self, wf):
        """Billed minutes off a public repository."""
        for public in (False, None):
            with self.subTest(public=public):
                self.assertIn(COST_CODE, _codes(_cost([wf], public=public)))

    def test_one_jobs_raise_is_not_hidden_by_another_jobs_value(self):
        patch = _patch(
            "-    timeout-minutes: 30",
            "+    timeout-minutes: 200",
            "-    timeout-minutes: 300",
            "+    timeout-minutes: 300",
        )
        self.assert_charge(
            _file(WORKFLOW, patch=patch, contents=(_jobs("30"), _jobs("200")))
        )
        unread = _file(WORKFLOW, patch=patch, contents=None)
        self.assertIn(COST_CODE, _codes(_cost([unread], public=False)))

    def test_a_timeout_swapped_between_jobs_counts_at_its_key_path(self):
        patch = _patch(
            "-    timeout-minutes: 30",
            "+    timeout-minutes: 300",
            "-    timeout-minutes: 300",
            "+    timeout-minutes: 30",
        )
        contents = (_jobs("30", "300"), _jobs("300", "30"))
        self.assert_charge(_file(WORKFLOW, patch=patch, contents=contents))

    def test_a_removed_timeout_lets_the_default_apply(self):
        wf = _file(
            WORKFLOW,
            patch=_patch("-    timeout-minutes: 30"),
            contents=(_jobs("30"), _jobs("")),
        )
        self.assert_charge(wf)

    def test_a_removed_job_or_a_removed_timeout_above_the_default_does_not_count(self):
        for base, head in ((_jobs("30") + "  c:\n    timeout-minutes: 5\n", _jobs("30")),
                           (_jobs("400"), _jobs(""))):  # fmt: skip
            with self.subTest(base=base):
                wf = _file(WORKFLOW, patch=_patch("-    x: y"), contents=(base, head))
                codes = _codes(_cost([wf], public=False))
                self.assertNotIn(COST_CODE, codes)

    def test_a_timeout_set_to_an_expression(self):
        line = "+    timeout-minutes: ${{ inputs.minutes }}"
        head = _jobs("${{ inputs.minutes }}")
        self.assert_charge(
            _file(WORKFLOW, patch=_patch(line), contents=(_jobs("30"), head))
        )
        self.assert_charge(_file(WORKFLOW, patch=_patch(line), contents=None))

    def test_a_flow_style_timeout(self):
        head = (
            "jobs:\n  a: {runs-on: ubuntu-24.04, timeout-minutes: 90}\n"
            "  b:\n    steps:\n      - uses: anthropics/claude-code-action@v1\n"
        )
        base = head.replace("90", "30")
        patch = _patch(
            "-  a: {runs-on: ubuntu-24.04, timeout-minutes: 30}",
            "+  a: {runs-on: ubuntu-24.04, timeout-minutes: 90}",
        )
        self.assert_charge(_file(WORKFLOW, patch=patch, contents=(base, head)))

    def test_a_raised_timeout_on_a_workflow_calling_a_local_workflow_or_action(self):
        for call in ("./.github/workflows/judge.yml", "./.github/actions/judge"):
            with self.subTest(call=call):
                head = (
                    "jobs:\n  a:\n    timeout-minutes: 90\n"
                    f"    steps:\n      - uses: {call}\n"
                )
                wf = _file(
                    WORKFLOW,
                    patch=_patch(
                        "-    timeout-minutes: 30", "+    timeout-minutes: 90"
                    ),
                    contents=(head.replace("90", "30"), head),
                )
                self.assert_charge(wf)

    def test_a_step_added_before_a_model_step_does_not_move_its_timeout(self):
        steps = "      - uses: actions/checkout@v4\n"
        leg = (
            "      - uses: o/r/.github/actions/run-claude-cli@abc\n"
            "        with:\n          leg-timeout-minutes: 10\n"
        )
        base = _jobs("30", steps=leg)
        head = _jobs("30", steps=steps + leg)
        wf = _file(WORKFLOW, patch=_patch("+" + steps.rstrip()), contents=(base, head))
        for public in (True, False):
            codes = _codes(_cost([wf], public=public))
            self.assertNotIn(COST_CODE, codes)
            self.assertNotIn(COST_FINDING_CODE, codes)

    def test_a_removed_step_or_a_lowering_timeout_does_not_count(self):
        def leg(n: str) -> str:
            return (
                f"      - uses: o/r/.github/actions/run-claude-cli@{n}\n"
                f"        with:\n          leg-timeout-minutes: {n}\n"
            )

        checkout = "      - uses: actions/checkout@v4\n        with:\n          x: 0\n"
        local = "jobs:\n  a:\n{line}    steps:\n      - uses: ./.github/actions/setup\n"
        for base, head, line in (
            (_jobs("30", steps=checkout + leg("10") + leg("20")),
             _jobs("30", steps=checkout + leg("20")), "-          leg-timeout-minutes: 10"),
            (_jobs("30", steps=leg("10") + checkout), _jobs("30", steps=checkout),
             "-          leg-timeout-minutes: 10"),
            (local.format(line=""), local.format(line="    timeout-minutes: 15\n"),
             "+    timeout-minutes: 15"),
            (_jobs("30"), _jobs("30"), "+    # timeout-minutes: 600"),
        ):  # fmt: skip
            with self.subTest(line=line):
                wf = _file(WORKFLOW, patch=_patch(line), contents=(base, head))
                self.assertNotIn(COST_CODE, _codes(_cost([wf], public=False)))

    def test_a_timeout_added_at_or_below_the_highest_at_its_path_does_not_count(self):
        for uses in (
            "./.github/actions/judge",
            "$/.github/actions/judge",
            "o/r/.github/actions/run-claude-cli@abc",
        ):

            def step(timeout: str = "", leg: str = "", uses: str = uses) -> str:
                return (
                    f"      - uses: {uses}\n"
                    + (f"        timeout-minutes: {timeout}\n" if timeout else "")
                    + (f"        with:\n          leg-timeout-minutes: {leg}\n" if leg else "")
                )  # fmt: skip

            def wf(*steps: str) -> str:
                return "jobs:\n  a:\n    timeout-minutes: 30\n    steps:\n" + "".join(
                    steps
                )

            for base, head, line in (
                (wf(step("10")), wf(step("10"), step("5")), "+        timeout-minutes: 5"),
                (wf(step("10")), wf(step("10"), step("10")), "+        timeout-minutes: 10"),
                (wf(step()), wf(step(leg="10")), "+          leg-timeout-minutes: 10"),
            ):  # fmt: skip
                with self.subTest(head=head):
                    f = _file(WORKFLOW, patch=_patch(line), contents=(base, head))
                    self.assertNotIn(COST_CODE, _codes(_cost([f], public=False)))
            raised = _file(
                WORKFLOW,
                patch=_patch("+        timeout-minutes: 20"),
                contents=(wf(step("10")), wf(step("10"), step("20"))),
            )
            with self.subTest(uses=uses, raised=True):
                self.assert_charge(raised)

    def test_a_removed_leg_timeout_counts(self):
        leg = (
            "      - uses: o/r/.github/actions/run-claude-cli@abc\n"
            "        with:\n          prompt: x\n"
        )
        base = _jobs("30", steps=leg + "          leg-timeout-minutes: 10\n")
        wf = _file(
            WORKFLOW,
            patch=_patch("-          leg-timeout-minutes: 10"),
            contents=(base, _jobs("30", steps=leg)),
        )
        self.assert_charge(wf)

    def test_a_step_edited_while_it_loses_its_timeout_counts(self):
        leg = (
            "      - name: {name}\n"
            "        uses: o/r/.github/actions/run-claude-cli@abc\n"
            "        with:\n{timeout}          prompt: x\n"
        )
        cap = "          leg-timeout-minutes: 10\n"
        checkout = "      - uses: actions/checkout@v4\n"
        for before, after in (
            (leg.format(name="Review", timeout=cap), leg.format(name="Review PR", timeout="")),
            (checkout + leg.format(name="Review", timeout=cap),
             leg.format(name="Review PR", timeout="")),
            (leg.format(name="Review", timeout=cap) + checkout,
             checkout + leg.format(name="Review PR", timeout="")),
        ):  # fmt: skip
            with self.subTest(before=before, after=after):
                wf = _file(
                    WORKFLOW,
                    patch=_patch("-          leg-timeout-minutes: 10"),
                    contents=(_jobs("30", steps=before), _jobs("30", steps=after)),
                )
                self.assert_charge(wf)

    def test_a_model_leg_in_a_composite_action_holds_for_security(self):
        action = ".github/actions/judge/action.yml"
        for line in (
            "+    - uses: anthropics/claude-code-action@v1",
            "+      run: npx @anthropic-ai/claude-code -p hi",
        ):
            with self.subTest(line=line):
                result = _cost([_file(action, patch=_patch(line))], public=True)
                self.assert_security_hold(result, AGENT_SURFACE_CODE)
        repin = _patch(
            "-    - uses: anthropics/claude-code-action@aaa",
            "+    - uses: anthropics/claude-code-action@bbb",
        )
        codes = _codes(_cost([_file(action, patch=repin)], public=True))
        self.assertNotIn(AGENT_SURFACE_CODE, codes)

    def test_a_composite_action_with_no_patch_holds_for_security(self):
        for action in (
            ".github/actions/judge/action.yml",
            ".github/actions/judge/action.yaml",
        ):
            with self.subTest(action=action):
                result = _cost([_file(action, patch=None)], public=True)
                self.assert_security_hold(result, AGENT_SURFACE_CODE)
        other = _file(".github/actions/judge/run.mjs", patch=None)
        self.assertNotIn(AGENT_SURFACE_CODE, _codes(_cost([other], public=True)))
        renamed_and_edited = _file(
            ".github/actions/judge2/action.yml",
            status="renamed",
            previous_path=".github/actions/judge/action.yml",
            patch=None,
        )
        copied = _file(
            ".github/actions/judge2/action.yml",
            status="copied",
            previous_path=".github/actions/judge/action.yml",
            additions=0,
            deletions=0,
            patch=None,
        )
        renamed_in = _file(
            ".github/actions/judge/action.yml",
            status="renamed",
            previous_path="tools/judge/action.yml",
            additions=0,
            deletions=0,
            patch=None,
        )
        for held in (renamed_and_edited, copied, renamed_in):
            with self.subTest(status=held.status, previous=held.previous_path):
                self.assert_security_hold(
                    _cost([held], public=True), AGENT_SURFACE_CODE
                )

    def test_a_composite_action_moved_deleted_or_re_moded_with_no_patch_passes(self):
        action = ".github/actions/judge/action.yml"
        for changed in (
            _file(
                ".github/actions/judge2/action.yml",
                status="renamed",
                previous_path=action,
                additions=0,
                deletions=0,
                patch=None,
            ),
            _file(action, status="removed", additions=0, deletions=40, patch=None),
            _file(
                action,
                additions=0,
                deletions=0,
                mode="100755",
                previous_mode="100644",
                patch=None,
            ),
        ):
            with self.subTest(status=changed.status):
                codes = _codes(_cost([changed], public=True))
                self.assertNotIn(AGENT_SURFACE_CODE, codes)

    def test_new_secret_reference_shapes_hold_for_security(self):
        for lines in (
            ("+  ALL: ${{ secrets }}",),
            ("+    if: ${{ contains(secrets, 'LANE_TOKEN') }}",),
            ("+  K: >-", "+    ${{ secrets", "+    .LANE_TOKEN }}"),
            ("+  K: ${{", "+    secrets.LANE_TOKEN }}"),
            ("+  ALL: ${{ toJSON(secrets.*) }}",),
            ("+    if: ${{ '}}' || contains(secrets, 'LANE_TOKEN') }}",),
            ("+  K: >-", "+    ${{ secrets", *("+",) * 8, "+    .LANE_TOKEN }}"),
            ("+    if: ${{ contains(secrets, 'LANE_TOKEN')",),
            ("+# ${{ '", "+  K: ${{ secrets }}'"),
            ("+  # ${{ '", "+  K: ${{ format('{0}{1}', secrets, 'a') }}"),
            (
                "+# ${{ '",
                "+  K: >-",
                "+    ${{ format('{0}}}',",
                "+    secrets, 'a') }}",
            ),
            ("+  K: ${{ format('{0}{1}', secrets, '${{') }}",),
            ("+  # ${{ '",),
            ("+  K: ${{ 'a", "+  # ${{ x }}"),
            ("+    if: contains(secrets, 'LANE_TOKEN')",),
            ("+      - if: contains(secrets, 'LANE_TOKEN')",),
            ("+        if: format('{0}{1}', secrets, 'x') != ''",),
            ("+    if: format('{0}', secrets) != ''",),
            ('+    if: "secrets != null"',),
            ("+    if: 'contains(secrets, ''LANE_TOKEN'')'",),
            ("+  a: {runs-on: ubuntu-24.04, if: \"contains(secrets, 'X')\"}",),
            (
                "+    if: >-",
                "+      github.event_name == 'push' &&",
                "+      contains(secrets, 'X')",
            ),
        ):
            with self.subTest(lines=lines):
                wf = _file(WORKFLOW, patch=_patch(*lines), contents=("", "jobs: {}\n"))
                self.assert_security_hold(
                    _cost([wf], public=True), SECRET_EXPOSURE_CODE
                )

    def test_secrets_in_prose_or_as_a_key_does_not_hold(self):
        for line in (
            "+      - name: Rotate keys, secrets, tokens",
            "+    secrets:",
            "+      run: echo secrets are masked",
            "+    if: ${{ contains(fromJSON(needs.a.outputs.jobs || '[]'), 'x-secrets') }}",
            "+    if: ${{ needs.x.outputs.has-secrets }}",
            "+    if: ${{ steps.secrets-check.outputs.ok }}",
            "+    if: contains(fromJSON(needs.a.outputs.jobs || '[]'), 'x-secrets')",
            "+    if: needs.x.outputs.has-secrets",
            "+      - if: steps.secrets-check.outputs.ok",
            "+    if: github.event_name == 'push'  # secrets stay unread",
            "+          if-no-files-found: secrets",
            "+    run-if: secrets",
        ):
            with self.subTest(line=line):
                wf = _file(WORKFLOW, patch=_patch(line), contents=("", "jobs: {}\n"))
                codes = _codes(_cost([wf], public=True))
                self.assertNotIn(SECRET_EXPOSURE_CODE, codes)

    def test_a_secret_reference_moved_within_one_file_passes(self):
        moved = (
            "@@ -1,2 +1,1 @@\n context\n-  K: ${{ secrets.LANE_TOKEN }}\n"
            "@@ -40,1 +39,2 @@\n context\n+      K: ${{ secrets.LANE_TOKEN }}"
        )
        split = (
            "@@ -1,2 +1,3 @@\n context\n-  K: ${{ secrets.LANE_TOKEN }}\n"
            "+  K: >-\n+    ${{ secrets\n+    .LANE_TOKEN }}"
        )
        unclosed = (
            "@@ -1,2 +1,1 @@\n context\n-  # ${{ '\n"
            "@@ -40,1 +39,2 @@\n context\n+      # ${{ '"
        )
        for patch in (moved, split, unclosed):
            with self.subTest(patch=patch):
                wf = _file(WORKFLOW, patch=patch, contents=("", "jobs: {}\n"))
                codes = _codes(_cost([wf], public=True))
                self.assertNotIn(SECRET_EXPOSURE_CODE, codes)
                self.assertNotIn(COST_CODE, codes)

    RENAMED_IF = (
        "@@ -764,7 +764,7 @@\n"
        "   # leaving it to work-unblock's hourly sweep.\n"
        "   stale:\n"
        "-    needs: [admit]\n"
        "+    needs: [check-admission]\n"
        "     if: >-\n"
        "-      ${{ !cancelled() && needs.admit.outputs.proceed == 'true'\n"
        "+      ${{ !cancelled() && needs.check-admission.outputs.proceed == 'true'\n"
        "       && needs.x.result != 'skipped' }}\n"
        "     runs-on: ubuntu-24.04\n"
        "@@ -827,3 +827,3 @@\n"
        "-  # It also reports the admit job's outside-author stop\n"
        "+  # It also reports the check-admission job's outside-author stop\n"
        "   skip:"
    )

    def test_an_if_expression_before_a_comment_is_no_secret_reference(self):
        trailing = _patch(
            "+    if: ${{ needs.a.outputs.ok == 'true' }} # the gate job's output"
        )
        for patch in (self.RENAMED_IF, trailing):
            with self.subTest(patch=patch):
                wf = _file(WORKFLOW, patch=patch, contents=("", "jobs: {}\n"))
                result = _cost([wf], public=True)
                self.assertNotIn(SECRET_EXPOSURE_CODE, _codes(result))
                self.assertNotIn("unclosed literal", str(result.reasons))

    def test_a_real_secret_beside_a_renamed_if_expression_holds(self):
        for added in (
            "+      ${{ !cancelled() && secrets.DEPLOY != ''",
            "+  K: ${{ secrets.DEPLOY }} # the deploy job's key",
        ):
            with self.subTest(added=added):
                patch = self.RENAMED_IF + "\n@@ -900,1 +900,2 @@\n context\n" + added
                wf = _file(WORKFLOW, patch=patch, contents=("", "jobs: {}\n"))
                self.assert_security_hold(
                    _cost([wf], public=True), SECRET_EXPOSURE_CODE
                )

    def test_a_secret_split_around_a_context_line_holds(self):
        for lines in (
            (
                "+  K: ${{ format('{0}{1}',",
                "   github.sha,",
                "+    secrets, 'a') }}",
            ),
            (
                "+    if: >-",
                "       github.event_name == 'push' &&",
                "+      contains(secrets, 'X')",
            ),
        ):
            with self.subTest(lines=lines):
                patch = "@@ -1,2 +1,3 @@\n" + "\n".join(lines)
                wf = _file(WORKFLOW, patch=patch, contents=None)
                codes = _codes(_cost([wf], public=True))
                self.assertIn(SECRET_EXPOSURE_CODE, codes)

    def test_a_runner_expression_gaining_a_larger_runner_holds(self):
        matrix = (
            "jobs:\n  build:\n    strategy:\n      matrix:\n        os: [{os}]\n"
            "    runs-on: ${{{{ matrix.os }}}}\n    steps: []\n"
        )
        block = (
            "jobs:\n  build:\n    strategy:\n      matrix:\n        include:\n"
            "          - os: ubuntu-24.04\n{extra}"
            "    runs-on: ${{{{ matrix.os }}}}\n    steps: []\n"
        )
        inputs = (
            "on:\n  workflow_call:\n    inputs:\n      runner:\n"
            "        type: string\n        default: {os}\n"
            "jobs:\n  build:\n    runs-on: ${{{{ inputs.runner }}}}\n    steps: []\n"
        )
        options = (
            "on:\n  workflow_dispatch:\n    inputs:\n      runner:\n"
            "        type: choice\n        options:\n          - ubuntu-24.04\n{extra}"
            "jobs:\n  build:\n    runs-on: ${{{{ inputs.runner }}}}\n    steps: []\n"
        )
        big = "ubuntu-24.04-16-cores"
        for base, head in (
            (
                matrix.format(os="ubuntu-24.04"),
                matrix.format(os=f"ubuntu-24.04, {big}"),
            ),
            (block.format(extra=""), block.format(extra=f"          - os: {big}\n")),
            (inputs.format(os="ubuntu-24.04"), inputs.format(os=big)),
            (options.format(extra=""), options.format(extra=f"          - {big}\n")),
        ):
            with self.subTest(head=head):
                wf = _file(
                    WORKFLOW, patch=_patch(f"+        - {big}"), contents=(base, head)
                )
                self.assertIn(COST_CODE, _codes(_cost([wf], public=True)))

    def test_a_runner_expression_gaining_a_free_label_does_not_hold(self):
        head = (
            "jobs:\n  build:\n    strategy:\n      matrix:\n"
            "        os: [ubuntu-24.04, macos-26]\n"
            "    runs-on: ${{ matrix.os }}\n    steps: []\n"
        )
        base = head.replace(", macos-26", "")
        wf = _file(WORKFLOW, patch=_patch("+        - macos-26"), contents=(base, head))
        self.assertNotIn(COST_CODE, _codes(_cost([wf], public=True)))

    def test_matrix_growth_behind_another_expression_adds_no_runner_value(self):
        def text(runs_on: str, matrix: str) -> str:
            return (
                f"jobs:\n  build:\n    strategy:\n      matrix:\n        {matrix}\n"
                f"    runs-on: {runs_on}\n    steps: []\n"
            )

        for runs_on, before, after in (
            ("${{ matrix.config.os }}",
             "config:\n          - {os: ubuntu-latest, cc: gcc}",
             "config:\n          - {os: ubuntu-latest, cc: gcc}\n"
             "          - {os: ubuntu-latest, cc: clang}"),
            ("${{ matrix.platform.os }}",
             "platform: [{os: ubuntu-latest, arch: x64}]",
             "platform: [{os: ubuntu-latest, arch: x64}, {os: ubuntu-latest, arch: arm64}]"),
            ("${{ matrix.os == 'win' && 'windows-latest' || 'ubuntu-latest' }}",
             "os: [win]", "os: [win, linux]"),
        ):  # fmt: skip
            with self.subTest(runs_on=runs_on):
                contents = (text(runs_on, before), text(runs_on, after))
                wf = _file(WORKFLOW, patch=_patch("+        - x"), contents=contents)
                self.assertNotIn(COST_CODE, _codes(_cost([wf], public=True)))

    def test_a_flow_style_include_entry_gaining_a_larger_runner_holds(self):
        def text(extra: str) -> str:
            return (
                "jobs:\n  build:\n    strategy:\n      matrix:\n        include:\n"
                f"          - {{os: ubuntu-24.04}}\n{extra}"
                "    runs-on: ${{ matrix.os }}\n    steps: []\n"
            )

        big = "          - {os: ubuntu-24.04-16-cores}\n"
        wf = _file(
            WORKFLOW, patch=_patch("+" + big.rstrip()), contents=(text(""), text(big))
        )
        self.assertIn(COST_CODE, _codes(_cost([wf], public=True)))

    def test_a_wrapped_flow_list_gaining_a_larger_runner_holds(self):
        matrix = (
            "jobs:\n  build:\n    strategy:\n      matrix:\n"
            "        os: [ubuntu-24.04,\n             {os}]\n"
            "    runs-on: ${{{{ matrix.os }}}}\n    steps: []\n"
        )
        options = (
            "on:\n  workflow_dispatch:\n    inputs:\n      runner:\n"
            "        type: choice\n        options: [ubuntu-24.04,\n                  {os}]\n"
            "jobs:\n  build:\n    runs-on: ${{{{ inputs.runner }}}}\n    steps: []\n"
        )
        runs_on = (
            "jobs:\n  build:\n    runs-on: [ubuntu-24.04,\n              {os}]\n"
            "    steps: []\n"
        )
        big = "ubuntu-24.04-16-cores"
        for text in (matrix, options, runs_on):
            with self.subTest(text=text):
                contents = (text.format(os="ubuntu-22.04"), text.format(os=big))
                wf = _file(
                    WORKFLOW, patch=_patch(f"+             {big}]"), contents=contents
                )
                self.assertIn(COST_CODE, _codes(_cost([wf], public=True)))


def _workflow(perms: str, job_perms: str = "", on: str = "on: push\n") -> str:
    return f"{on}{perms}jobs:\n  build:\n{job_perms}    runs-on: ubuntu-24.04\n"


READ_ONLY = _workflow("permissions:\n  contents: read\n")


def _broker_job(job_id: str, steps: str = "") -> str:
    return (
        f"  {job_id}:\n    name: Broker Check\n    runs-on: ubuntu-24.04\n"
        f"    permissions:\n      contents: read\n      id-token: write\n{steps}"
    )


BROKER = "on: push\njobs:\n" + _broker_job("broker-check")


def _detail(result, code):
    return "; ".join(r.detail for r in result.reasons if r.code == code)


class WorkflowPrivilegeHolds(_Finding):
    """A workflow change that widens its token or adds a privileged trigger is
    a person's hold (owner direction 2026-10-28: an AI review alone must not
    clear it), and no cost decision clears it."""

    def _change(self, base, head, patch="", status="modified", **kw):
        wf = _file(WORKFLOW, status=status, patch=patch, contents=(base, head))
        return _cost([wf], public=True, **kw)

    def assert_held(self, result, code):
        self.assertIn(code, [r.code for r in person_reasons(holding(result))])

    def assert_not_held(self, result, code):
        self.assertNotIn(code, _codes(result))

    def test_a_scope_raised_to_write_holds(self):
        head = _workflow("permissions:\n  contents: write\n")
        self.assert_held(self._change(READ_ONLY, head), PERMISSION_WIDENING_CODE)

    def test_write_all_and_a_flow_mapping_grant_hold(self):
        for head in (
            _workflow("permissions: write-all\n"),
            _workflow("permissions: { contents: read, issues: write }\n"),
            _workflow("permissions: {}\n", "    permissions:\n      id-token: write\n"),
        ):
            with self.subTest(head=head):
                self.assert_held(
                    self._change(READ_ONLY, head), PERMISSION_WIDENING_CODE
                )

    def test_dropping_the_permissions_block_holds(self):
        self.assert_held(
            self._change(READ_ONLY, _workflow("")), PERMISSION_WIDENING_CODE
        )

    def test_a_new_workflow_that_writes_holds_and_a_read_only_one_does_not(self):
        added = self._change(
            None, _workflow("permissions:\n  pull-requests: write\n"), status="added"
        )
        self.assert_held(added, PERMISSION_WIDENING_CODE)
        quiet = self._change(None, _workflow("permissions: read-all\n"), status="added")
        self.assert_not_held(quiet, PERMISSION_WIDENING_CODE)
        self.assert_not_held(quiet, PRIVILEGED_TRIGGER_CODE)

    def test_lowering_or_keeping_a_scope_does_not_hold(self):
        writes = _workflow("permissions:\n  contents: write\n")
        self.assert_not_held(self._change(writes, READ_ONLY), PERMISSION_WIDENING_CODE)
        same = writes.replace("on: push\n", "on: push\nname: renamed\n")
        self.assert_not_held(self._change(writes, same), PERMISSION_WIDENING_CODE)

    def test_a_renamed_job_widens_nothing_it_already_held(self):
        head = BROKER.replace("broker-check", "check-broker").replace(
            "Broker Check", "Check Broker"
        )
        patch = _patch("-  broker-check:", "+  check-broker:")
        self.assert_not_held(
            self._change(BROKER, head, patch=patch), PERMISSION_WIDENING_CODE
        )

    def test_a_renamed_job_that_gains_a_scope_or_a_new_job_holds(self):
        renamed = BROKER.replace("broker-check", "check-broker")
        grown = renamed.replace("contents: read\n", "issues: write\n")
        added = BROKER + _broker_job("mint")
        for head, scope in ((grown, "issues"), (added, "id-token")):
            with self.subTest(head=head):
                result = self._change(BROKER, head)
                self.assert_held(result, PERMISSION_WIDENING_CODE)
                detail = _detail(result, PERMISSION_WIDENING_CODE)
                self.assertIn(scope, detail)
                if scope == "issues":
                    self.assertNotIn("id-token", detail)

    def test_an_added_privileged_trigger_holds(self):
        for on in (
            "on: pull_request_target\n",
            "on: [push, workflow_run]\n",
            "on:\n  push:\n  workflow_run:\n    workflows: [ci]\n",
            "on:\n  push:\n  issue_comment:\n    types: [created]\n",
            "on: [push, issues]\n",
            "on:\n  - push\n  - issues\n",
            "on:\n  push:\n  issues:\n    types: [opened]\n",
            "on:\n  push:\n  pull_request_review_comment:\n",
            "on:\n  push:\n  discussion:\n",
            "on:\n  push:\n  repository_dispatch:\n",
        ):
            with self.subTest(on=on):
                head = _workflow("permissions: {}\n", on=on)
                base = _workflow("permissions: {}\n")
                self.assert_held(self._change(base, head), PRIVILEGED_TRIGGER_CODE)

    def test_an_existing_trigger_its_expressions_and_comments_do_not_hold(self):
        on = "on:\n  workflow_run:\n    workflows: [ci]\n"
        base = _workflow("permissions: {}\n", on=on)
        patch = _patch(
            "+    if: github.event.workflow_run.conclusion == 'success'",
            "+# pull_request_target would run the base copy; we do not use it",
        )
        result = self._change(base, base, patch=patch)
        self.assert_not_held(result, PRIVILEGED_TRIGGER_CODE)
        self.assert_not_held(result, PERMISSION_WIDENING_CODE)

    def test_an_issues_permission_is_not_an_issues_trigger(self):
        base = _workflow("permissions:\n  issues: read\n")
        head = _workflow("permissions:\n  issues: none\n")
        patch = _patch("-  issues: read", "+  issues: none")
        self.assert_not_held(
            self._change(base, head, patch=patch), PRIVILEGED_TRIGGER_CODE
        )

    def test_an_added_trigger_line_holds_even_when_the_text_reads_alike(self):
        base = _workflow("permissions: {}\n")
        result = self._change(base, base, patch=_patch("+  pull_request_target:"))
        self.assert_held(result, PRIVILEGED_TRIGGER_CODE)
        result = self._change(base, base, patch=_patch("+      issues: write"))
        self.assert_held(result, PERMISSION_WIDENING_CODE)

    def test_unreadable_text_holds(self):
        for head in (
            "on: push\non: pull_request\njobs: {}\n",
            "x: &a 1\ny: *a\njobs: {}\n",
            "on: push\njobs: [1]\n",
        ):
            with self.subTest(head=head):
                self.assert_held(
                    self._change(READ_ONLY, head), PERMISSION_WIDENING_CODE
                )

    def test_a_cost_decision_or_a_skipped_cost_branch_does_not_clear_it(self):
        head = _workflow("permissions: write-all\n", on="on: pull_request_target\n")
        for kw in ({"cost_decision": DECISION}, {"pulumi_dirs": None}):
            with self.subTest(kw=kw):
                result = self._change(READ_ONLY, head, **kw)
                self.assert_held(result, PERMISSION_WIDENING_CODE)
                self.assert_held(result, PRIVILEGED_TRIGGER_CODE)

    def test_an_object_form_secrets_reference_holds(self):
        for added in ("${{ secrets.* }}", "${{ toJSON(secrets) }}"):
            with self.subTest(added):
                head = READ_ONLY + f"    env:\n      K: {added}\n"
                wf = _file(
                    WORKFLOW, has_patch=False, patch=None, contents=(READ_ONLY, head)
                )
                result = _cost([wf], public=True, cost_decision=DECISION)
                self.assert_held(result, SECRET_EXPOSURE_CODE)

    def test_a_secret_the_head_text_gains_holds_without_a_patch(self):
        head = READ_ONLY + "    env:\n      K: ${{ secrets.DEPLOY_KEY }}\n"
        wf = _file(WORKFLOW, has_patch=False, patch=None, contents=(READ_ONLY, head))
        result = _cost([wf], public=True, cost_decision=DECISION)
        self.assert_held(result, SECRET_EXPOSURE_CODE)

    def test_a_secret_after_a_hash_in_quotes_or_a_block_scalar_holds(self):
        steps = READ_ONLY + "    steps:\n"
        for added in (
            '      - run: echo "a #b ${{ secrets.DEPLOY }}"\n',
            "      - run: |\n          echo a #b ${{ secrets.DEPLOY }}\n",
        ):
            with self.subTest(added):
                wf = _file(
                    WORKFLOW,
                    has_patch=False,
                    patch=None,
                    contents=(steps, steps + added),
                )
                result = _cost([wf], public=True, cost_decision=DECISION)
                self.assert_held(result, SECRET_EXPOSURE_CODE)
        for comment in (
            "      # ${{ secrets.DEPLOY }}\n",
            "      - run: echo a # ${{ secrets.DEPLOY }}\n",
        ):
            with self.subTest(comment):
                wf = _file(
                    WORKFLOW,
                    has_patch=False,
                    patch=None,
                    contents=(steps, steps + comment),
                )
                result = _cost([wf], public=True, cost_decision=DECISION)
                self.assert_not_held(result, SECRET_EXPOSURE_CODE)


@unittest.skipUnless(diff_risk._yaml(), "PyYAML is not installed")
class RenamedJobPairing(_Finding):
    """With PyYAML a renamed job pairs with its old id only when the rest of
    its body is the same, and each old job pairs once."""

    _change = WorkflowPrivilegeHolds._change
    assert_held = WorkflowPrivilegeHolds.assert_held

    def test_a_renamed_job_whose_steps_changed_is_a_new_job(self):
        steps = "    steps:\n      - run: make\n"
        head = "on: push\njobs:\n" + _broker_job("check-broker", steps)
        result = self._change(BROKER, head)
        self.assert_held(result, PERMISSION_WIDENING_CODE)
        self.assertIn(
            "check-broker:id-token", _detail(result, PERMISSION_WIDENING_CODE)
        )

    def test_a_copy_of_a_renamed_job_is_a_new_job(self):
        jobs = _broker_job("check-broker") + _broker_job("mint")
        result = self._change(BROKER, "on: push\njobs:\n" + jobs)
        self.assert_held(result, PERMISSION_WIDENING_CODE)
        self.assertIn("mint:id-token", _detail(result, PERMISSION_WIDENING_CODE))


class WorkflowPrivilegeHoldsWithoutYaml(WorkflowPrivilegeHolds):
    """The same holds where PyYAML is not installed: the raw-text reading."""

    def setUp(self):
        patcher = mock.patch.object(diff_risk, "_yaml", return_value=None)
        patcher.start()
        self.addCleanup(patcher.stop)


class LongLineNoHold(unittest.TestCase):
    """The main-run review folds a long diff line and reads every byte, so a
    long line beside a lane source holds no pull request for a person."""

    def test_a_long_line_beside_a_lane_source_does_not_hold(self):
        for patch in (_patch("+" + "x" * 4000), _patch("+" + "\u20ac" * 700)):
            files = (
                _file(".claude/rules/a.md", patch=patch),
                _file("app.py", patch=patch),
            )
            codes = [r.code for r in score(_input(files=files)).reasons]
            self.assertFalse([c for c in codes if c.startswith("long-line")], codes)


class NodePropertyReadingIsLinear(unittest.TestCase):
    """The raw-text workflow reading strips anchors and tags and finds block
    scalar openers in one pass, so a long line of them is read in linear time."""

    def test_node_properties_are_stripped_from_the_end_only(self):
        def strip(text: str) -> str:
            return text[: diff_risk._node_properties_start(text, len(text))]

        self.assertEqual(strip("key: &a !!str "), "key: ")
        self.assertEqual(strip("- !t"), "- ")
        self.assertEqual(strip("key: &a value "), "key: &a value ")
        self.assertEqual(strip("&a"), "&a")
        self.assertEqual(strip("key:!t "), "key:!t ")

    def test_block_scalar_openers(self):
        opens = diff_risk._opens_block_scalar
        for line in (
            "key: |",
            "- >-",
            "key: &a |",
            "  run: !t &a |2+  ",
            "x !a- |",
            " |",
        ):
            self.assertTrue(opens(line), line)
        for line in ("key: a |", "key:|", "|", "key: &a", "key: | x", "&a |"):
            self.assertFalse(opens(line), line)

    def test_long_runs_of_properties_read_in_linear_time(self):
        lines = (
            " " + "! " * 20000 + "'x",
            "a" + " !-" * 20000 + " x",
            "a:" + " &a" * 20000 + " |",
        )
        start = time.perf_counter()
        for line in lines:
            diff_risk._uncommented(line, "")
            diff_risk._opens_block_scalar(line)
        self.assertLess(time.perf_counter() - start, 1)
        with mock.patch.object(diff_risk, "_yaml", return_value=None):
            start = time.perf_counter()
            score(
                _input(
                    files=(
                        _file(WORKFLOW, patch=_patch(*("+" + line for line in lines))),
                    )
                )
            )
            self.assertLess(time.perf_counter() - start, 2)


class FastReadersMatchTheReference(unittest.TestCase):
    """Generated workflow lines (nested keys, quotes, anchors, tags, flow maps,
    comments): the linear-time readers return exactly what the reference
    readers return, so they hold everything the reference holds."""

    TOKENS = (
        "uses",
        "uses:",
        "uses: ",
        '"uses":',
        "'uses':",
        "Uses:",
        ":",
        ": ",
        " ",
        "  ",
        "\t",
        "'",
        '"',
        "''",
        '\\"',
        "{",
        "}",
        ",",
        "[",
        "]",
        "#",
        " #",
        "&a",
        "&a ",
        "!t ",
        "!!str ",
        "- ",
        "-",
        "? ",
        "|",
        ">-",
        "anthropics/claude-code-action",
        "run-claude-cli",
        "claude-code-x",
        "a",
        "x/y",
        "@v1",
        "retention-days",
        "name: ",
    )

    def _lines(self) -> list[str]:
        lines: list[str] = []
        for i in range(4000):
            picks = hashlib.blake2b(i.to_bytes(2, "big"), digest_size=15).digest()
            lines.append(
                "".join(
                    self.TOKENS[b % len(self.TOKENS)]
                    for b in picks[1 : 2 + picks[0] % 14]
                )
            )
        return lines

    def test_quotes_and_comments_are_read_as_the_reference_reads_them(self):
        for line in self._lines():
            for quote in ("", "'", '"'):
                self.assertEqual(
                    diff_risk._uncommented(line, quote),
                    reference.uncommented(line, quote),
                    (line, quote),
                )

    def test_block_scalar_parents_match_the_reference(self):
        for line in self._lines():
            self.assertEqual(
                diff_risk._scalar_parent(line), reference.scalar_parent(line), line
            )

    def test_model_steps_match_the_reference(self):
        for line in self._lines():
            for fast, slow in zip(
                diff_risk._MODEL_ACTIONS, reference.MODEL_ACTIONS, strict=True
            ):
                self.assertEqual(fast(line), slow(line), line)


if __name__ == "__main__":
    unittest.main()
