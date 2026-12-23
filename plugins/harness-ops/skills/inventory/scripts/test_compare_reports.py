#!/usr/bin/env python3
"""Tests for compare_reports.py.

Run: python3 -m unittest test_compare_reports
"""

from __future__ import annotations

import contextlib
import io
import json
import pathlib
import shutil
import tempfile
import unittest
from typing import Any
from unittest import mock

import compare_reports as cr
import docs_builtins
import inventory


def _report(**agent: object) -> dict:
    rec = {
        "description": "Fast search",
        "disallowed_tools": ["Agent", "Edit"],
    }
    rec.update(agent)
    return {
        "schema": 1,
        "host": {"python": "3.14.0"},
        "sources": {
            "docs": {
                "commands": {
                    "url": "https://example.test",
                    "age_seconds": 1,
                    "stale": False,
                }
            }
        },
        "builtin_agents": {"Explore": rec},
    }


def _by_pointer(result: dict) -> dict[str, str]:
    return {r["pointer"]: r["class"] for r in result["changes"]}


def _classes(old: dict, new: dict, allow: list | None = None) -> dict[str, str]:
    return _by_pointer(cr.compare(old, new, allow))


AGENT = "/builtin_agents/Explore"


class TestClassification(unittest.TestCase):
    def test_identical_reports_have_no_change(self) -> None:
        result = cr.compare(_report(), _report())
        self.assertEqual(result["changes"], [])
        self.assertFalse(result["failed"])

    def test_run_metadata_is_ignored(self) -> None:
        new = _report()
        new["host"] = {"python": "3.15.0"}
        new["sources"]["docs"]["commands"].update(
            age_seconds=900, stale=True, reason="http-503"
        )
        self.assertEqual(cr.compare(_report(), new)["changes"], [])

    def _real_report(
        self, extra: dict[str, Any], rows: str = "| `/add-dir` | Add a directory |\n"
    ) -> dict[str, Any]:
        page = ("## All commands\n\n" + rows, None, extra)
        with tempfile.TemporaryDirectory() as d:
            out = pathlib.Path(d) / "report.json"
            with (
                mock.patch.object(docs_builtins, "fetch_text", return_value=page),
                contextlib.redirect_stderr(io.StringIO()),
            ):
                code = inventory.main(["--builtins-only", "--out", str(out)])
            self.assertEqual(code, 0)
            return json.loads(out.read_text(encoding="utf-8"))

    def test_a_command_the_docs_gained_is_an_addition_in_a_real_report(self) -> None:
        fresh = {"age_seconds": 1, "stale": False}
        old = self._real_report(fresh)
        new = self._real_report(
            fresh, "| `/add-dir` | Add a directory |\n| `/btw` | Ask an aside |\n"
        )
        self.assertNotEqual(
            old["sources"]["docs"]["commands"]["rows"],
            new["sources"]["docs"]["commands"]["rows"],
        )
        self.assertEqual(_classes(old, new), {"/builtin_commands/btw": "added"})
        self.assertFalse(cr.compare(old, new)["failed"])

    def test_a_page_served_stale_is_no_change_in_a_real_report(self) -> None:
        stale = {"age_seconds": 90000, "stale": True, "reason": "http-503"}
        fresh_report = self._real_report({"age_seconds": 1, "stale": False})
        stale_report = self._real_report(stale)
        self.assertIn(
            "commands page served stale (http-503)",
            stale_report["integrity"]["lanes"]["builtin_commands"]["advisories"],
        )
        self.assertEqual(cr.compare(fresh_report, stale_report)["changes"], [])
        stale_report["integrity"]["lanes"]["builtin_commands"]["status"] = "ok"
        self.assertTrue(cr.compare(fresh_report, stale_report)["failed"])

    def test_metadata_keys_outside_sources_are_compared(self) -> None:
        old, new = _report(file="/a"), _report(file="/b")
        self.assertEqual(_classes(old, new), {AGENT + "/file": "value->value"})

    def test_a_key_that_only_starts_with_sources_is_compared(self) -> None:
        old, new = _report(), _report()
        old["sources_summary"] = {"file": "/a", "age_seconds": 1}
        new["sources_summary"] = {"file": "/b", "age_seconds": 2}
        self.assertEqual(
            _classes(old, new),
            {
                "/sources_summary/file": "value->value",
                "/sources_summary/age_seconds": "value->value",
            },
        )

    def test_a_concrete_value_that_changes_is_value_to_value_and_fails(self) -> None:
        result = cr.compare(_report(), _report(description="Slow search"))
        self.assertEqual(
            _by_pointer(result),
            {AGENT + "/description": "value->value"},
        )
        self.assertTrue(result["failed"])

    def test_an_inserted_name_is_one_change_not_a_shift(self) -> None:
        new = _report(disallowed_tools=["Agent", "Artifact", "Edit"])
        self.assertEqual(
            _classes(_report(), new), {AGENT + "/disallowed_tools": "value->value"}
        )

    def test_added_and_removed_keys(self) -> None:
        old, new = _report(), _report()
        del old["builtin_agents"]["Explore"]["description"]
        new["builtin_agents"]["Plan"] = {"tools": []}
        self.assertEqual(
            _classes(old, new),
            {
                AGENT + "/description": "added",
                "/builtin_agents/Plan": "added",
            },
        )
        self.assertEqual(
            _classes(new, old),
            {AGENT + "/description": "removed", "/builtin_agents/Plan": "removed"},
        )
        self.assertFalse(cr.compare(old, new)["failed"])

    def test_list_items_of_objects_diff_by_index(self) -> None:
        old = {"rows": [{"a": 1}, {"a": 2}]}
        new = {"rows": [{"a": 1}, {"a": 3}, {"a": 4}]}
        self.assertEqual(
            _classes(old, new), {"/rows/1/a": "value->value", "/rows/2": "added"}
        )

    def test_a_type_change_is_a_change(self) -> None:
        self.assertEqual(_classes({"n": 1}, {"n": True}), {"/n": "value->value"})

    def test_a_type_change_inside_a_scalar_list_is_a_change(self) -> None:
        self.assertEqual(_classes({"n": [1]}, {"n": [True]}), {"/n": "value->value"})
        self.assertEqual(_classes({"n": [0]}, {"n": [0.0]}), {"/n": "value->value"})
        self.assertEqual(_classes({"n": [1, "a"]}, {"n": [1, "a"]}), {})

    def test_pointer_segments_are_escaped(self) -> None:
        self.assertEqual(
            _classes({"a/b~c": 1}, {"a/b~c": 2}), {"/a~1b~0c": "value->value"}
        )


class TestAllow(unittest.TestCase):
    def test_an_allowed_pointer_does_not_fail(self) -> None:
        allow = [{"pointer": AGENT + "/description", "reason": "fix 5"}]
        result = cr.compare(_report(), _report(description="Slow"), allow)
        self.assertFalse(result["failed"])
        self.assertEqual(result["changes"][0]["allowed"], "fix 5")
        self.assertEqual(result["unused_allow"], [])

    def test_an_allowed_prefix_covers_its_subtree_only(self) -> None:
        allow = [{"pointer": AGENT, "reason": "fix"}]
        self.assertFalse(
            cr.compare(_report(), _report(description="x"), allow)["failed"]
        )
        old, new = {"Explorer": 1, "Explore": 1}, {"Explorer": 2, "Explore": 1}
        allow = [{"pointer": "/Explore", "reason": "fix"}]
        self.assertTrue(cr.compare(old, new, allow)["failed"])

    def test_allow_pointers_keep_rfc_6901_meaning(self) -> None:
        old, new = {"a": {"": 1, "b": 1}}, {"a": {"": 2, "b": 2}}
        result = cr.compare(old, new, [{"pointer": "/a/", "reason": "empty key"}])
        self.assertEqual(
            {r["pointer"]: "allowed" in r for r in result["changes"]},
            {"/a/": True, "/a/b": False},
        )
        result = cr.compare(old, new, [{"pointer": "/", "reason": "not all"}])
        self.assertEqual(result["disallowed"], 2)
        self.assertEqual(result["unused_allow"], ["/"])

    def test_a_narrower_entry_under_a_broader_one_is_used(self) -> None:
        allow = [
            {"pointer": AGENT, "reason": "broad"},
            {"pointer": AGENT + "/description", "reason": "narrow"},
        ]
        result = cr.compare(_report(), _report(description="x"), allow)
        self.assertFalse(result["failed"])
        self.assertEqual(result["unused_allow"], [])

    def test_an_unused_allow_entry_is_reported(self) -> None:
        allow = [{"pointer": "/nowhere", "reason": "stale"}]
        self.assertEqual(
            cr.compare(_report(), _report(), allow)["unused_allow"], ["/nowhere"]
        )


class TestCli(unittest.TestCase):
    def setUp(self) -> None:
        self.dir = pathlib.Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.dir, True)

    def _write(self, name: str, data: object) -> str:
        path = self.dir / name
        path.write_text(json.dumps(data), encoding="utf-8")
        return str(path)

    def _run(self, *argv: str) -> tuple[int, str, str]:
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = cr.main(list(argv))
        return code, out.getvalue(), err.getvalue()

    def test_exit_codes_and_text_output(self) -> None:
        a = self._write("a.json", _report())
        b = self._write("b.json", _report(description="Slow"))
        code, out, _ = self._run(a, a)
        self.assertEqual(code, 0)
        self.assertIn("OK: no disallowed value->value change", out)
        code, out, _ = self._run(a, b)
        self.assertEqual(code, 1)
        self.assertIn("FAIL: 1 value->value change(s) not in --allow", out)
        self.assertIn(AGENT + "/description", out)
        allow = self._write(
            "allow.json", [{"pointer": AGENT + "/description", "reason": "fix"}]
        )
        self.assertEqual(self._run(a, b, "--allow", allow)[0], 0)

    def test_json_output(self) -> None:
        a = self._write("a.json", _report())
        b = self._write("b.json", _report(model="opus"))
        code, out, _ = self._run(a, b, "--json")
        self.assertEqual(code, 0)
        data = json.loads(out)
        self.assertEqual(data["counts"]["added"], 1)
        self.assertEqual(data["changes"][0]["new"], "opus")

    def test_bad_input_exits_2(self) -> None:
        a = self._write("a.json", _report())
        bad = self._write("bad.json", [{"pointer": "/x"}])
        self.assertEqual(self._run(a, a, "--allow", bad)[0], 2)
        self.assertEqual(self._run(a, str(self.dir / "missing.json"))[0], 2)


if __name__ == "__main__":
    unittest.main()
