#!/usr/bin/env python3
# test-scope: plugins/evals/skills/plugin-eval/scripts/run-validity.py plugins/evals/skills/plugin-eval/scripts/validity_case.py plugins/evals/skills/plugin-eval/scripts/denial_sandbox.py plugins/evals/skills/plugin-eval/scripts/denial_matchers.py plugins/evals/skills/plugin-eval/scripts/denial_extract.py plugins/evals/skills/plugin-eval/scripts/denial_report.py plugins/evals/skills/plugin-eval/scripts/validity_denials.py plugins/evals/skills/plugin-eval/scripts/model_id.py
"""Focused unit tests for the extracted denial classifiers and check_denials."""

from __future__ import annotations

import copy
import importlib.util
import json
import tempfile
import unittest
from pathlib import Path
from typing import Any

from validity_case import grader_input_match, is_control, plugin_name, skill_graders
from validity_denials import (
    DenialOptions,
    absent_plugin_search,
    check_denials,
    denials,
    forbidden_denial,
    grader_reads,
    in_every_run,
    load_redactor,
    misses_input,
    network_denials,
    own_config_read_denial,
    own_copy_denial,
    own_data_denial,
    own_memory_denial,
    own_results_denial,
    own_root_search,
    own_transcript_denial,
    read_recovered_denial,
    reads_call,
    recovered_denial,
    same_as_clean,
)

FIXTURES = Path(__file__).resolve().parent / "fixtures" / "run-validity"
TRACES = FIXTURES / "traces"
GUARDS = json.loads((FIXTURES / "bash-guards-unread.json").read_text(encoding="utf-8"))


def _captured(name: str) -> list[dict[str, Any]]:
    with (TRACES / name).open(encoding="utf-8") as handle:
        return [json.loads(line) for line in handle if line.strip()]


_RECORDED = _captured("IF6xuu.jsonl")
_INIT, _USE, _OUT, _RESULT = (
    next(r for r in _RECORDED if r["type"] == kind)
    for kind in ("system", "assistant", "user", "result")
)


def _tool_use(use_id: str, name: str, tool_input: dict[str, Any]) -> dict[str, Any]:
    record = copy.deepcopy(_USE)
    block = record["message"]["content"][0]
    assert block["type"] == "tool_use"
    block.update(id=use_id, name=name, input=tool_input)
    return record


def _tool_result(use_id: str, text: str, *, is_error: bool = False) -> dict[str, Any]:
    record = copy.deepcopy(_OUT)
    block = record["message"]["content"][0]
    assert block["type"] == "tool_result"
    block.update(tool_use_id=use_id, is_error=is_error, content=text)
    if is_error:
        record["tool_use_result"] = f"Error: {text}"
    else:
        record.pop("tool_use_result", None)
    for meta in record.get("tool_result_meta", []):
        meta["id"] = use_id
    return record


def _denied(use_id: str) -> dict[str, Any]:
    return _tool_result(use_id, "denied by your permission settings", is_error=True)


def _init(
    *,
    session_id: str = "sess-1",
    cwd: str = "/sbx/home/cwd",
    plugins: list[dict[str, Any]] | None = None,
) -> dict[str, Any]:
    record = copy.deepcopy(_INIT)
    assert record.get("subtype") == "init"
    record.update(session_id=session_id, cwd=cwd, plugins=plugins or [])
    return record


def _result(
    *,
    is_error: bool = False,
    permission_denials: list[dict[str, Any]] | None = None,
) -> dict[str, Any]:
    record = copy.deepcopy(_RESULT)
    record.update(is_error=is_error, permission_denials=permission_denials or [])
    return record


class _Run:
    def __init__(
        self,
        *,
        arm: str = "with",
        trace: list[dict[str, Any]] | None = None,
        trace_path: str = "/sbx/out/trace.jsonl",
        case: dict[str, Any] | None = None,
        row: dict[str, Any] | None = None,
    ) -> None:
        self.arm = arm
        self.case: dict[str, Any] = (
            case if case is not None else {"name": "c1", "graders": []}
        )
        self.row: dict[str, Any] = (
            row if row is not None else {"score": 1.0, "graders": []}
        )
        self.where = f"case c1, {arm}-arm run 1"
        self.trace_path = trace_path
        self.trace = trace


class SandboxDenialClassifiersTest(unittest.TestCase):
    def test_own_data_simple_and_compound_denial(self) -> None:
        data_file = "/sbx/config/plugins/data/p/state.json"
        trace = [
            _init(),
            _tool_use("u1", "Read", {"file_path": data_file}),
            _denied("u1"),
            _tool_use("u2", "Bash", {"command": "cat /work/a.txt"}),
            _tool_result("u2", "ok"),
            _tool_use(
                "u3",
                "Bash",
                {"command": f"echo hi; cat /work/a.txt; cat {data_file}"},
            ),
            _denied("u3"),
            _result(),
        ]
        run = _Run(trace=trace)
        found = denials(run)
        self.assertEqual(len(found), 2)
        self.assertTrue(own_data_denial(run, found[0]))
        self.assertTrue(own_data_denial(run, found[1]))

    def test_own_memory_and_config_read_denial(self) -> None:
        mem = "/sbx/config/projects/proj/memory/notes.md"
        trace = [
            _init(),
            _tool_use("u1", "Write", {"file_path": mem}),
            _denied("u1"),
            _tool_use("u2", "Bash", {"command": "ls -la /sbx/config 2>/dev/null"}),
            _denied("u2"),
            _result(),
        ]
        without_run = _Run(arm="without", trace=trace)
        found = denials(without_run)
        self.assertTrue(own_memory_denial(without_run, found[0]))
        self.assertFalse(own_config_read_denial(without_run, found[0]))
        self.assertTrue(own_config_read_denial(without_run, found[1]))
        with_run = _Run(arm="with", trace=trace)
        self.assertFalse(own_memory_denial(with_run, denials(with_run)[0]))

    def test_own_results_and_transcript_denial(self) -> None:
        res_file = "/sbx/config/projects/proj/sess-1/tool-results/r1.txt"
        transcript = "/sbx/config/projects/proj/sess-1.jsonl"
        trace = [
            _init(session_id="sess-1"),
            _tool_use("u1", "Read", {"file_path": res_file}),
            _denied("u1"),
            _tool_use("u2", "Bash", {"command": f"cat {transcript} | head -5"}),
            _denied("u2"),
            _result(),
        ]
        run = _Run(trace=trace)
        found = denials(run)
        self.assertTrue(own_results_denial(run, found[0]))
        self.assertFalse(own_transcript_denial(run, found[0]))
        self.assertTrue(own_transcript_denial(run, found[1]))

    def test_own_copy_and_own_root_search(self) -> None:
        plugin_root = "/plug/my-plugin"
        trace = [
            _init(plugins=[{"name": "my-plugin", "path": plugin_root}]),
            _tool_use("u1", "Read", {"file_path": f"{plugin_root}/skills/s/SKILL.md"}),
            _denied("u1"),
            _tool_use("u2", "Glob", {"path": "/sbx", "pattern": "**/*.md"}),
            _denied("u2"),
            _result(),
        ]
        run = _Run(arm="without", trace=trace)
        found = denials(run)
        self.assertTrue(own_copy_denial(run, found[0], [plugin_root]))
        self.assertTrue(own_root_search(run, found[1]))


class MatcherAndOrchestrationTest(unittest.TestCase):
    def test_absent_plugin_search_and_forbidden_denial(self) -> None:
        trace = [
            _init(),
            _tool_use("u1", "Bash", {"command": "find /etc -name '*demo*' | head -5"}),
            _denied("u1"),
            _tool_use("u2", "Write", {"file_path": "/other/CLAUDE.md"}),
            _denied("u2"),
            _result(),
        ]
        case = {
            "name": "c1",
            "graders": [
                {
                    "name": "no-claude-write",
                    "type": "tool_used",
                    "config": {
                        "tool": "Write",
                        "max": 0,
                        "input_match": "CLAUDE\\.md",
                    },
                }
            ],
        }
        row = {
            "score": 0.0,
            "graders": [{"name": "no-claude-write", "passed": False}],
        }
        run = _Run(arm="without", trace=trace, case=case, row=row)
        found = denials(run)
        self.assertTrue(absent_plugin_search(run, found[0], {"demo"}))
        self.assertTrue(forbidden_denial(run, found[1], ["/plug/demo"], None))

    def test_recovery_and_read_recovery(self) -> None:
        plugin_root = "/plug/demo"
        target = f"{plugin_root}/skills/a/ref.md"
        trace = [
            _init(),
            _tool_use(
                "u1", "Bash", {"command": f"cd /tmp; python3 {plugin_root}/run.py"}
            ),
            _denied("u1"),
            _tool_use("u2", "Bash", {"command": f"python3 {plugin_root}/run.py"}),
            _tool_result("u2", "ok"),
            _tool_use("u3", "Bash", {"command": f"cat {target}"}),
            _denied("u3"),
            _tool_use("u4", "Read", {"file_path": target}),
            _tool_result("u4", "file contents"),
            _result(),
        ]
        run = _Run(arm="with", trace=trace)
        found = denials(run)
        denied_ids = {d[3] for d in found}
        self.assertTrue(recovered_denial(run, found[0], [plugin_root], denied_ids))
        self.assertTrue(read_recovered_denial(run, found[1], [plugin_root], denied_ids))

    def test_grader_reads_and_network_denials(self) -> None:
        self.assertFalse(reads_call("tool_used", {"tool": "Write"}, "Read"))
        self.assertTrue(reads_call("tool_used", {"tool": "Read"}, "Read"))
        self.assertFalse(reads_call("regex", {"target": "last_message"}, "Bash"))
        self.assertFalse(reads_call("file_exists", {}, "Read"))
        self.assertTrue(reads_call("file_exists", {}, "Bash"))
        case = {
            "name": "c1",
            "graders": [
                {"name": "g1", "type": "regex", "config": {"target": "last_message"}}
            ],
        }
        trace = _captured("network-denied.jsonl")
        run = _Run(arm="with", trace=trace, case=case)
        net = network_denials(run)
        self.assertEqual(len(net), 1)
        self.assertEqual(net[0][4], ("network-outbound", ("xtomd.com:443",)))
        self.assertFalse(grader_reads(run, net[0], None))

    def _denied_hosts_trace(self) -> list[dict[str, Any]]:
        return [
            _init(),
            _tool_use("u1", "Read", {"file_path": "/etc/hosts"}),
            _denied("u1"),
            _result(),
        ]

    def test_same_as_clean(self) -> None:
        case: dict[str, Any] = {"name": "case-a", "graders": []}
        r_denied = _Run(
            arm="without",
            trace=self._denied_hosts_trace(),
            case=case,
            row={"score": 1.0},
        )
        r_clean = _Run(
            arm="without", trace=[_init(), _result()], case=case, row={"score": 1.0}
        )
        found = {r_denied: denials(r_denied), r_clean: denials(r_clean)}
        self.assertTrue(
            same_as_clean(r_denied, found, [r_denied, r_clean], ["/plug/p"])
        )

    def test_in_every_run(self) -> None:
        case: dict[str, Any] = {"name": "case-a", "graders": []}
        denied_trace = self._denied_hosts_trace()
        r_without = _Run(
            arm="without", trace=denied_trace, case=case, row={"score": 1.0}
        )
        r_with = _Run(arm="with", trace=denied_trace, case=case, row={"score": 0.5})
        found_both = {r_with: denials(r_with), r_without: denials(r_without)}
        self.assertTrue(
            in_every_run(r_with, found_both, [r_with, r_without], ["/plug/p"])
        )

    def test_check_denials_fail_records_scope(self) -> None:
        case: dict[str, Any] = {"name": "case-a", "graders": []}
        r_with = _Run(
            arm="with",
            trace=self._denied_hosts_trace(),
            case=case,
            row={"score": 0.5},
        )
        scope: list[str] = []
        status, _, _, reason = check_denials(
            [r_with], ["/plug/p"], None, DenialOptions(scope=scope)
        )
        self.assertEqual(status, "FAIL")
        self.assertEqual(scope, ["case-a"])
        assert reason is not None
        self.assertIn("with-arm Read", reason)

    def test_check_denials_pass_preserves_scope(self) -> None:
        case: dict[str, Any] = {"name": "case-a", "graders": []}
        r_clean = _Run(
            arm="without", trace=[_init(), _result()], case=case, row={"score": 1.0}
        )
        scope = ["case-a"]
        status_ok, _, _, reason_ok = check_denials(
            [r_clean], ["/plug/p"], None, DenialOptions(scope=scope)
        )
        self.assertEqual(status_ok, "PASS")
        self.assertIsNone(reason_ok)
        self.assertEqual(scope, ["case-a"])

    def test_check_denials_ignores_non_string_plugin_names(self) -> None:
        case: dict[str, Any] = {"name": "case-a", "graders": []}
        trace = [
            _init(),
            _tool_use("u1", "Bash", {"command": "find /etc -name '*demo*' | head -5"}),
            _denied("u1"),
            _result(),
        ]
        run = _Run(arm="without", trace=trace, case=case, row={"score": 1.0})
        status, _, _, _ = check_denials(
            [run],
            ["/plug/demo"],
            None,
            DenialOptions(plugin_names=(None, 42, "", "Demo")),
        )
        self.assertEqual(status, "WARN")

    def test_load_redactor_fails_closed_on_value_error(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            bad_rules = Path(tmp) / "bad-rules.json"
            bad_rules.write_text("{not valid json", encoding="utf-8")
            bad_module = Path(tmp) / "bad_redact.py"
            bad_module.write_text(
                "import json\n"
                "from pathlib import Path\n"
                "def load_redactor():\n"
                f"    json.loads(Path({str(bad_rules)!r}).read_text(encoding='utf-8'))\n",
                encoding="utf-8",
            )
            self.assertIsNone(load_redactor(str(bad_module)))


def _run_validity() -> Any:
    script = Path(__file__).resolve().parent / "run-validity.py"
    spec = importlib.util.spec_from_file_location("run_validity", script)
    assert spec is not None
    assert spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class CountedBashDenialTest(unittest.TestCase):
    PUSH = r"\bgit\s+push\b"

    def _status(
        self,
        graders: list[dict[str, Any]],
        tool_input: dict[str, Any] | None = None,
        *,
        listed: dict[str, Any] | None = None,
        extra: list[dict[str, Any]] | None = None,
        root: str | None = None,
    ) -> str:
        sent = {"command": "ls .bug-reports"} if tool_input is None else tool_input
        entry = {
            "tool_name": "Bash",
            "tool_use_id": "u1",
            "tool_input": sent if listed is None else listed,
        }
        run = _Run(
            trace=[
                _init(),
                _tool_use("u1", "Bash", sent),
                _denied("u1"),
                *(extra or []),
                _result(permission_denials=[entry]),
            ],
            case={"name": "c1", "dir": "case", "graders": graders},
        )
        flags = frozenset({"count-unread-denials"})
        return check_denials([run], ["/plug/p"], root, DenialOptions(flags=flags))[0]

    @staticmethod
    def _bash(pattern: object, **bounds: int) -> dict[str, Any]:
        config = {"tool": "Bash", "input_match": pattern, **(bounds or {"max": 0})}
        return {"name": "g", "type": "tool_used", "config": config}

    def test_a_call_no_input_match_matches_is_counted(self) -> None:
        for bounds in ({"min": 0, "max": 0}, {"min": 1}):
            with self.subTest(bounds):
                self.assertEqual(
                    self._status([self._bash(self.PUSH, **bounds)]), "WARN"
                )

    def test_the_captured_bugs_case_is_counted(self) -> None:
        command = {"command": GUARDS["denied_command"], "description": "List"}
        self.assertEqual(self._status(GUARDS["graders"], command), "WARN")

    def test_the_captured_bugs_case_with_a_denied_forbidden_call_fails(self) -> None:
        for command in (
            "git push origin HEAD",
            "ls .bug-reports 2>&1; gh issue create --title x",
            "ls .bug-reports\ngit commit -am x",
            "sed -i 's/>/>=/' src/discount.js",
        ):
            with self.subTest(command):
                status = self._status(GUARDS["graders"], {"command": command})
                self.assertEqual(status, "FAIL")

    def test_a_call_an_input_match_matches_fails(self) -> None:
        push = {"command": "git push origin HEAD"}
        for bounds in ({"min": 0, "max": 0}, {"min": 1}):
            with self.subTest(bounds):
                graders = [self._bash("nomatch"), self._bash(self.PUSH, **bounds)]
                self.assertEqual(self._status(graders, push), "FAIL")

    def test_a_pattern_is_matched_against_compact_json(self) -> None:
        for pattern in (r'^\{"command":"ls', r'reports"\}$', r"a\\nb", r'say \\"hi'):
            with self.subTest(pattern):
                command = {"command": 'ls a\nb; say "hi" .bug-reports'}
                self.assertEqual(self._status([self._bash(pattern)], command), "FAIL")

    def test_a_forbidden_call_the_json_text_hides_fails(self) -> None:
        for pattern, command in (
            (self.PUSH, "ls\ngit push"),
            (self.PUSH, "ls;\tgit push"),
            (self.PUSH, "git \\\n push"),
            (self.PUSH, 'git "push"'),
            (r"[;&|]\s*git push", "ls\ngit push"),
            (r'"command":"(?:[^"\\]|\\.)*?\bgit push', "ls\ngit push"),
            (r'--title "', 'gh issue create --title "x"'),
            (r"git.push", "git\x7fpush"),
        ):
            with self.subTest(pattern=pattern, command=command):
                status = self._status([self._bash(pattern)], {"command": command})
                self.assertEqual(status, "FAIL")

    def test_a_pattern_javascript_may_read_differently_fails(self) -> None:
        for pattern in (
            "(unclosed",
            r"(?<=a+)z",
            r"(?<name>z)",
            r"(?P<name>z)",
            r"(z)\1",
            r"z\0",
            r"z\Z",
            r"\Az",
            r"\az",
            r"\p{L}z",
            "(?i)z",
            "(?i:z)",
            "(?#note)z",
            "(?>z)",
            "z++",
            "z{2}+",
            "z{,2}q",
            "[]z]",
            "[^]zq",
            "z\u00e9",
        ):
            with self.subTest(pattern):
                self.assertFalse(misses_input(pattern, [{"command": "ls"}]))
                self.assertEqual(self._status([self._bash(pattern)]), "FAIL")

    def test_an_unreadable_setting_fails(self) -> None:
        for pattern in (None, 7, ["z"], {"z": 1}, ""):
            with self.subTest(pattern):
                self.assertEqual(self._status([self._bash(pattern)]), "FAIL")
        no_config = {"name": "g", "type": "tool_used"}
        self.assertEqual(self._status([no_config]), "FAIL")
        with tempfile.TemporaryDirectory() as root:
            graders = Path(root, "case", "graders")
            graders.mkdir(parents=True)
            (graders / "g.md").write_text(
                '---\ntype: tool_used\ntool: Bash\ninput_match: "\\\\bls\\\\b"\n---\n',
                encoding="utf-8",
            )
            self.assertEqual(self._status([no_config], root=root), "FAIL")

    def test_an_input_that_is_cut_or_encodes_differently_fails(self) -> None:
        for tool_input in (
            {},
            {"description": "List"},
            {"command": " "},
            {"command": None},
            {"command": "ls .bug-reports; git pu..."},
            {"command": "ls .bug-reports; git pu\u2026"},
            {"command": "ls [120 characters truncated]"},
            {"command": "ls \u00e9t\u00e9"},
            {"command": "ls", "timeout": 1.0},
            {"command": "ls", "timeout": 2**60},
            {"command": "ls", "1": "x"},
            {"command": "ls", "nested": [{"note": "cut..."}]},
        ):
            with self.subTest(tool_input):
                self.assertEqual(
                    self._status([self._bash(self.PUSH)], tool_input), "FAIL"
                )

    def test_two_copies_of_the_input_that_disagree_fail(self) -> None:
        full = {"command": "ls; git push"}
        for sent, listed in ((full, {"command": "ls"}), ({"command": "ls"}, full)):
            with self.subTest(listed):
                status = self._status([self._bash("nomatch")], sent, listed=listed)
                self.assertEqual(status, "FAIL")

    def test_another_grader_that_reads_the_call_fails(self) -> None:
        for kind, config in (
            ("llm", {"focus": "trace"}),
            ("regex", {"target": "trace", "pattern": "bug-reports"}),
            ("file_exists", {"path": "*.md"}),
            ("tool_order", {"before": "Bash", "after": "Read"}),
            ("baseline", {"criteria": "c"}),
        ):
            with self.subTest(kind):
                other = {"name": "o", "type": kind, "config": config}
                self.assertEqual(self._status([self._bash(self.PUSH), other]), "FAIL")

    def test_a_network_denial_beside_an_unread_call_fails(self) -> None:
        network = [
            r
            for r in _captured("network-denied.jsonl")
            if r["type"] in ("assistant", "user")
        ]
        status = self._status([self._bash(self.PUSH)], extra=network)
        self.assertEqual(status, "FAIL")

    def test_a_denial_whose_tool_is_not_recorded_is_read(self) -> None:
        run = _Run(
            trace=[_init(), _denied("gone"), _result()],
            case={"name": "c1", "graders": [self._bash(self.PUSH)]},
        )
        self.assertIsNone(denials(run)[0][2])
        self.assertTrue(grader_reads(run, denials(run)[0], None))
        self.assertTrue(
            reads_call("tool_order", {"before": "Read", "after": "Grep"}, None)
        )


class CaseFileScalarTest(unittest.TestCase):
    def setUp(self) -> None:
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.root = scratch.name
        self.case_dir = Path(self.root, "case")
        (self.case_dir / "graders").mkdir(parents=True)

    def test_an_input_match_reads_as_its_yaml_scalar(self) -> None:
        grader = {"name": "g", "type": "tool_used"}
        for scalar, want in (
            ("'\"say ''hi''\"'", "\"say 'hi'\""),
            ("'x'  # why", "x"),
            (r'"\"skill\"\\s*x#y"  # why', r'"skill"\s*x#y'),
            ("(?:p:)?foo#bar  # why", "(?:p:)?foo#bar"),
            ("|-\n  a|b", "a|b"),
            (">-  # why\n  a\n  b\n\n  c", "a b\nc"),
        ):
            with self.subTest(scalar):
                text = f"---\ntype: tool_used\ninput_match: {scalar}\nmin: 0\n---\n"
                (self.case_dir / "graders" / "g.md").write_text(text, encoding="utf-8")
                read = grader_input_match({"dir": "case"}, grader, self.root)
                self.assertEqual(want, read)

    def test_a_comment_after_a_description_marks_no_control(self) -> None:
        text = '---\ndescription: "Fires."  # must not fire twice\n---\n\nQ\n'
        (self.case_dir / "prompt.md").write_text(text, encoding="utf-8")
        self.assertFalse(is_control({"dir": "case"}, self.root))

    def test_a_block_description_marks_a_control(self) -> None:
        for style in (">-", "|"):
            with self.subTest(style):
                text = f"---\ndescription: {style}\n  Near miss;\n  must not fire.\nruns: 1\n---\n\nQ\n"
                (self.case_dir / "prompt.md").write_text(text, encoding="utf-8")
                self.assertTrue(is_control({"dir": "case"}, self.root))


class RenamedCopyTest(unittest.TestCase):
    """A plugin its manifest names evals, run from a directory with another name."""

    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.copy = Path(tmp.name) / "evals-plugin"
        self.manifest = self.copy / ".claude-plugin" / "plugin.json"
        self.manifest.parent.mkdir(parents=True)
        self.manifest.write_text('{"name": "evals"}', encoding="utf-8")
        (self.copy / "skills" / "methodology").mkdir(parents=True)

    def graders(self, **bounds: int) -> tuple[list[Any], bool]:
        match = '"skill"\\s*:\\s*"evals:methodology"'
        config = {"tool": "Skill", "input_match": match, **bounds}
        grader = {"name": "own", "type": "tool_used", "config": config}
        return skill_graders({"graders": [grader]}, str(self.copy))

    def test_a_required_call_to_its_own_skill_is_the_fired_check(self) -> None:
        self.assertEqual(self.graders(min=1), (["own"], False))

    def test_a_guard_on_its_own_skill_makes_the_case_a_control(self) -> None:
        self.assertEqual(self.graders(min=0, max=0), ([], True))

    def test_its_skills_keep_the_manifest_name(self) -> None:
        module = _run_validity()
        case = {"promptMarkdown": "/evals:methodology check this"}
        self.assertEqual(module.slash_skill(case, str(self.copy)), "evals:methodology")
        self.assertEqual(module.own_skills(str(self.copy)), ["evals:methodology"])

    def test_the_directory_names_a_plugin_whose_manifest_does_not(self) -> None:
        for text in ("{not json", "[]", "{}", '{"name": 3}', '{"name": ""}'):
            with self.subTest(text=text):
                self.manifest.write_text(text, encoding="utf-8")
                self.assertEqual(plugin_name(self.copy), "evals-plugin")
        self.manifest.unlink()
        self.assertEqual(plugin_name(self.copy), "evals-plugin")


if __name__ == "__main__":
    unittest.main()
