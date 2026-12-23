# test-scope: .github/scripts/pr-merge/merge-holds.mjs plugins/work-items/tools/work-item-tracker/lib/binding.sh plugins/work-items/tools/work-item-tracker/lib/labels.sh plugins/work-items/skills/triage/scripts/yaml-subset.awk
from __future__ import annotations

import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_merge_policy as policy
import babysit_merge_skip as skip
import babysit_tracker_binding as binding
from babysit_merge_policy_models import HOLD_STATES, SEAM_HOLD_LABELS
from babysit_merge_policy_yaml import resolve_bash, yaml_records
from babysit_util import CommandOptions, run_command

YAML = "docs/conventions/work-items.yaml"
RETIRED = ".work-item-tracker.json"
ROLE = "human-gated"
DEFAULT = "needs-human"
BASH = resolve_bash(os.environ, sys.platform, lambda p: pathlib.Path(p).is_file())
ROOT = pathlib.Path(__file__).resolve().parents[6]
SEAM = ROOT / "plugins/work-items/tools/work-item-tracker/lib/binding.sh"
QUEUE = ROOT / ".github/scripts/pr-merge/merge-holds.mjs"
QUEUE_READ = """
const { humanGatedLabel, trackerBindingText } = await import(process.argv[1]);
const tracker = JSON.parse(trackerBindingText(process.argv[2]));
try {
  process.stdout.write(JSON.stringify(humanGatedLabel(tracker)));
} catch (error) {
  process.stdout.write(JSON.stringify({ refused: error.message }));
}
"""
NODE = shutil.which("node")
QUEUE_TOOLS = bool(NODE and shutil.which("yq"))


def retired(label: object) -> str:
    config = {"role_labels": {ROLE: label}}
    return json.dumps({"schema_version": "1.0", "config": config})


def yaml_binding(label: str) -> str:
    return (
        "tracker:\n"
        "  schema_version: '1.0'\n"
        "  provider: github\n"
        "  config:\n"
        "    role_labels:\n"
        f"      {ROLE}: {label}\n"
    )


class HoldStates(unittest.TestCase):
    def states(self, text: str | None) -> tuple[str, ...]:
        return binding.hold_states(lambda _path: text, yaml_records)

    def test_a_padded_entry_is_trimmed_as_the_seam_trims_it(self) -> None:
        text = "tracker:\n  config:\n    hold_states: [' parked ', \"on hold \"]\n"
        self.assertEqual(self.states(text), ("parked", "on hold"))

    def test_the_listed_hold_states_in_order(self) -> None:
        text = (
            "tracker:\n  provider: github\n  config:\n"
            "    hold_states: [parked, needs-human]\n"
        )
        self.assertEqual(self.states(text), ("parked", "needs-human"))

    def test_no_file_or_no_list_is_empty(self) -> None:
        self.assertEqual(self.states(None), ())
        self.assertEqual(self.states(yaml_binding("awaiting")), ())

    def test_a_scalar_tracker_raises(self) -> None:
        with self.assertRaises(binding.BindingError):
            self.states("tracker: github\n")

    def test_a_list_the_seam_rejects_raises(self) -> None:
        head = "tracker:\n  provider: github\n  config:\n    hold_states:"
        for why, rest in {
            "scalar": " parked\n",
            "mapping": "\n      a: parked\n",
            "empty entry": ' [parked, ""]\n',
            "blank entry": '\n      - parked\n      - " "\n',
            "control character": ' ["a\\tb"]\n',
            "quoted null": ' "null"\n',
            "quoted tilde": " '~'\n",
            "null entry": "\n      - ~\n",
            "NULL entry": "\n      - NULL\n",
            "null in a flow list": " [parked, null]\n",
            "tilde in a flow list": " [~]\n",
            "quoted null entry": ' ["null"]\n',
            "empty first entry": "\n      -\n      - parked\n",
            "mapping with number keys": "\n      5: parked\n",
        }.items():
            with self.subTest(why), self.assertRaises(binding.BindingError):
                self.states(head + rest)

    def test_number_and_bool_entries_stay_strings(self) -> None:
        text = (
            "tracker:\n  provider: github\n  config:\n"
            "    hold_states:\n      - 5\n      - true\n"
        )
        self.assertEqual(self.states(text), ("5", "true"))

    def test_a_null_or_empty_list_is_none(self) -> None:
        head = "tracker:\n  provider: github\n  config:\n    hold_states:"
        for rest in (" null\n", " Null\n", " NULL\n", " ~\n", " []\n", "\n"):
            with self.subTest(rest):
                self.assertEqual(self.states(head + rest), ())


class Config(unittest.TestCase):
    def test_a_tracker_that_is_a_list_raises(self) -> None:
        for text in ("tracker:\n  - x\n", "tracker:\n  - provider: github\n"):
            with self.subTest(text), self.assertRaises(binding.BindingError):
                binding.hold_states(lambda _, t=text: t, yaml_records)

    def test_a_config_that_is_no_mapping_raises(self) -> None:
        for config in ("x", "\n    - x", "\n    - hold_states: x"):
            text = f"tracker:\n  provider: github\n  config: {config}\n"
            with self.subTest(config):
                with self.assertRaises(binding.BindingError):
                    binding.hold_states(lambda _, t=text: t, yaml_records)
                with self.assertRaises(binding.BindingError):
                    binding.role_label(lambda _, t=text: t, yaml_records, ROLE, DEFAULT)


class MergeHoldLabels(unittest.TestCase):
    def test_a_list_the_seam_rejects_raises(self) -> None:
        head = "tracker:\n  provider: github\n  config:\n    merge_hold_labels:"
        for why, rest in {
            "scalar": " on-hold\n",
            "mapping": "\n      a: on-hold\n",
            "blank entry": '\n      - on-hold\n      - " "\n',
        }.items():
            with self.subTest(why), self.assertRaises(binding.BindingError):
                binding.merge_hold_labels(lambda _path, t=head + rest: t, yaml_records)


class RoleLabel(unittest.TestCase):
    def label(self, files: dict[str, str]) -> str:
        self.reads: list[str] = []

        def read(path: str) -> str | None:
            self.reads.append(path)
            return files.get(path)

        return binding.role_label(read, policy.yaml_records, ROLE, DEFAULT)

    def test_the_paths_are_the_ones_the_seam_reads(self) -> None:
        self.assertEqual(binding.PATHS, (YAML,))

    def test_the_yaml_binding_maps_the_role(self) -> None:
        files = {YAML: yaml_binding("' human-review '"), RETIRED: retired("from-json")}
        self.assertEqual(self.label(files), "human-review")
        self.assertEqual(self.reads, [YAML])

    def test_a_yaml_binding_that_maps_no_role_is_the_default(self) -> None:
        files = {YAML: "tracker:\n  provider: github\n", RETIRED: retired("from-json")}
        self.assertEqual(self.label(files), DEFAULT)
        self.assertEqual(self.reads, [YAML])

    def test_a_yaml_file_with_no_tracker_key_is_the_default(self) -> None:
        other = "work_priority_order:\n  - 'priority: high'\n"
        files = {YAML: other, RETIRED: retired("from-json")}
        self.assertEqual(self.label(files), DEFAULT)
        self.assertEqual(self.reads, [YAML])

    def test_a_root_json_file_alone_never_binds(self) -> None:
        self.assertEqual(self.label({RETIRED: retired("from-json")}), DEFAULT)
        self.assertEqual(self.reads, [YAML])

    def test_a_blank_label_raises(self) -> None:
        for value in ("''", "'  '"):
            with self.subTest(value=value), self.assertRaises(binding.BindingError):
                self.label({YAML: yaml_binding(value)})

    def test_role_labels_that_are_no_mapping_raise(self) -> None:
        head = "tracker:\n  provider: github\n  config:\n    role_labels:"
        for rest in (
            " x\n",
            " []\n",
            "\n      - x\n",
            "\n      - human-gated: x\n",
            "\n      -\n      - x\n",
        ):
            with self.subTest(rest), self.assertRaises(binding.BindingError):
                self.label({YAML: head + rest})

    def test_with_no_file_the_default_applies(self) -> None:
        self.assertEqual(self.label({}), DEFAULT)
        self.assertEqual(self.reads, [YAML])

    def test_a_yaml_file_that_does_not_parse_raises(self) -> None:
        files = {YAML: "tracker: {provider: github}\n"}
        with self.assertRaises(policy.PolicyReadError):
            self.label(files)

    def test_a_scalar_tracker_key_raises(self) -> None:
        files = {YAML: "tracker: github\n"}
        with self.assertRaises(binding.BindingError):
            self.label(files)

    def test_a_failed_read_passes_through(self) -> None:
        def read(path: str) -> str | None:
            raise RuntimeError(f"{path}: HTTP 502")

        with self.assertRaisesRegex(RuntimeError, "HTTP 502"):
            binding.role_label(read, policy.yaml_records, ROLE, DEFAULT)


@unittest.skipUnless(BASH, "needs bash")
class RoleLabelParity(unittest.TestCase):
    """The gate, the tracker seam's `binding.sh` and the merge queue's
    `merge-holds.mjs` read one role label from one binding file: surrounding
    whitespace trimmed, letter case kept, null the default, and a value that
    is no label refused."""

    def labels(self, mapped: str) -> tuple[str | None, str | None, str | None]:
        text = yaml_binding(mapped) + "    lease_ttl_hours: 24\n"
        try:
            gate = binding.role_label(lambda _: text, yaml_records, ROLE, DEFAULT)
        except binding.BindingError:
            gate = None
        return gate, self.seam_label(text), self.queue_label(text)

    def queue_label(self, text: str) -> str | None:
        if not QUEUE_TOOLS and os.environ.get("PLUGIN_TEST_REQUIRE_NODE") != "1":
            self.skipTest("needs node and yq")
        self.assertTrue(QUEUE_TOOLS, "node or yq is not on PATH")
        with tempfile.TemporaryDirectory() as root:
            path = pathlib.Path(root) / "work-items.yaml"
            path.write_text(text, encoding="utf-8")
            node = str(NODE)
            done = run_command(
                [
                    node,
                    "--input-type=module",
                    "-e",
                    QUEUE_READ,
                    QUEUE.as_uri(),
                    str(path),
                ],
                CommandOptions(allowed_executables=(node,)),
            )
        read: str | dict[str, str] = json.loads(done.stdout)
        if isinstance(read, dict):
            self.assertIn(f"tracker.config.role_labels.{ROLE}", read["refused"])
            return None
        return read

    def seam_label(self, text: str) -> str | None:
        done = self.seam_read(text, "WIT_HUMAN_GATED_LABEL")
        if done.returncode:
            self.assertIn(f"invalid tracker.config.role_labels.{ROLE}", done.stderr)
            return None
        return done.stdout

    def seam_read(self, text: str, name: str) -> subprocess.CompletedProcess[str]:
        with tempfile.TemporaryDirectory() as root:
            path = pathlib.Path(root) / "work-items.yaml"
            path.write_text(text, encoding="utf-8")
            script = 'source "$1" && wit_read_binding "$2" && printf %s "${!3}"'
            bash = str(BASH)
            return run_command(
                [bash, "-c", script, "_", SEAM.as_posix(), path.as_posix(), name],
                CommandOptions(allowed_executables=(bash,), check=False),
            )

    def test_the_gate_default_holds_are_the_seams(self) -> None:
        text = yaml_binding("null") + "    lease_ttl_hours: 24\n"
        for name, gate in (
            ("WIT_HOLD_LABELS_JSON", SEAM_HOLD_LABELS),
            ("WIT_HOLD_STATES_JSON", HOLD_STATES),
        ):
            with self.subTest(name):
                seam = json.loads(self.seam_read(text, name).stdout)
                self.assertEqual(sorted(seam), sorted(gate))

    def test_both_readers_refuse_a_null_list_entry(self) -> None:
        head = yaml_binding("null") + "    lease_ttl_hours: 24\n"
        for name, gate in (
            ("hold_labels", binding.hold_labels),
            ("hold_states", binding.hold_states),
        ):
            for rest in ("[~]", "[parked, null]", '["NULL"]', "\n      - ~"):
                text = f"{head}    {name}: {rest}\n"
                with self.subTest(name=name, rest=rest):
                    with self.assertRaises(binding.BindingError):
                        gate(lambda _, t=text: t, yaml_records)
                    done = self.seam_read(text, "WIT_HOLD_LABELS_JSON")
                    self.assertIn(f"invalid tracker.config.{name}", done.stderr)

    def test_the_readers_trim_and_keep_the_case(self) -> None:
        for mapped, want in (
            ("human-review", "human-review"),
            ("' human-review '", "human-review"),
            ("'  Human Review'", "Human Review"),
            ("'\u00a0Human-Review\u2003'", "Human-Review"),
        ):
            with self.subTest(mapped=mapped):
                self.assertEqual(self.labels(mapped), (want,) * 3)

    def test_the_readers_take_a_null_as_the_default(self) -> None:
        for mapped in ("", "null", "~", "NULL # unset"):
            with self.subTest(mapped=mapped):
                self.assertEqual(self.labels(mapped), (DEFAULT,) * 3)
        self.assertEqual(self.labels("'null'"), ("null",) * 3)

    def test_the_readers_refuse_a_value_that_is_no_label(self) -> None:
        for why, mapped in {
            "empty": "''",
            "blank": "'  '",
            "comma": "'human,review'",
            "double quote": "'human\"review'",
            "control character": '"human\\treview"',
            "dot": ".",
            "padded dots": "' .. '",
            "list": "\n        - human-review",
            "empty list": "[]",
            "mapping": "\n        name: human-review",
        }.items():
            with self.subTest(why):
                self.assertEqual(self.labels(mapped), (None,) * 3)


class RepeatedReads(unittest.TestCase):
    def test_a_failed_parse_is_tried_again(self) -> None:
        answers = iter([ValueError("no awk"), {"tracker.config.hold_labels.0": "x"}])

        def records(_text: str) -> dict[str, str]:
            answer = next(answers)
            if isinstance(answer, Exception):
                raise answer
            return answer

        def read(_path: str) -> str:
            return yaml_binding("awaiting")

        with self.assertRaises(ValueError):
            binding.hold_labels(read, records)
        self.assertEqual(binding.hold_labels(read, records), ("x",))

    def test_each_text_and_parser_gets_its_own_answer(self) -> None:
        for label in ("first", "second"):
            for parser in ("one", "two"):
                with self.subTest(label=label, parser=parser):
                    found = {f"tracker.config.role_labels.{ROLE}": label + parser}
                    self.assertEqual(
                        binding.role_label(
                            lambda _path, text=label: yaml_binding(text),
                            lambda _text, found=found: found,
                            ROLE,
                            DEFAULT,
                        ),
                        label + parser,
                    )


class SkipKeysOnTheBinding(unittest.TestCase):
    def test_the_skip_key_covers_the_binding_file(self) -> None:
        self.assertLessEqual(set(binding.PATHS), set(skip.MAIN_PATHS))


if __name__ == "__main__":
    unittest.main()
