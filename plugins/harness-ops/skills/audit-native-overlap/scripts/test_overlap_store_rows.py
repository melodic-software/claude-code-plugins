#!/usr/bin/env python3
from __future__ import annotations

import argparse
import contextlib
import io
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).resolve().parent))

import overlap


class MalformedStoreRowTests(unittest.TestCase):
    def test_a_malformed_row_is_skipped_beside_a_valid_one(self) -> None:
        native = {"name": "commit", "class": "bundled-skill"}
        component = {"plugin": "source-control", "skill": "commit"}
        store = {
            "schema": 1,
            "rows": [
                {"native": native, "component": component, "verdict": "complementary"},
                {
                    "native": native,
                    "component": {"skill": "commit"},
                    "verdict": "defer",
                },
                {"native": native, "component": "commit"},
                {"native": None},
                7,
            ],
        }
        inventory = {
            "schema": 1,
            "builtin_commands": {},
            "bundled_skills": {
                "commit": {"name": "commit", "description": "Create a git commit"}
            },
            "plugin_backed": {},
            "integrity": {"status": "ok"},
        }
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            skill = repo / "plugins/source-control/skills/commit/SKILL.md"
            skill.parent.mkdir(parents=True)
            skill.write_text(
                "---\ndescription: Create a git commit.\n---\n", encoding="utf-8"
            )
            args = ["detect", "--repo", tmp, "--out", str(repo / "out.json")]
            inputs: dict[str, Any] = {
                "store": store,
                "inventory": inventory,
                "pairs": {"schema": 1, "pairs": []},
            }
            for name, data in inputs.items():
                path = repo / f"{name}.json"
                path.write_text(json.dumps(data), encoding="utf-8")
                args += [f"--{name}", str(path)]
            self.assertEqual(overlap.main(args), 0)
            report = json.loads((repo / "out.json").read_text(encoding="utf-8"))
        self.assertEqual(report["target_scan"], {"skills": 1, "agents": 0})
        [existing] = report["discovery"]["existing"]
        self.assertEqual(existing["store_verdict"], "complementary")
        self.assertEqual(existing["component"], {**component, "kind": "skill"})

    def test_a_list_as_a_name_is_a_problem_not_a_crash(self) -> None:
        for side, field in (("native", "name"), ("component", "plugin")):
            row: dict[str, Any] = {
                "native": {"name": "commit"},
                "component": {"plugin": "a", "skill": "b", "kind": "skill"},
            }
            row[side][field] = []
            problems = overlap.validate_store({"schema": 1, "rows": [row, row]})
            self.assertIn(f"`{side}.{field}`", " ".join(problems))
            self.assertNotIn("duplicate", " ".join(problems))


class UnreadableInputTests(unittest.TestCase):
    def test_a_store_that_is_not_utf8_is_an_error_line(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            store = Path(tmp) / "store.json"
            store.write_bytes(b'{"schema": "\xff"}')
            err = io.StringIO()
            with contextlib.redirect_stderr(err), contextlib.redirect_stdout(err):
                code = overlap.main(["generate", "--repo", tmp, "--store", str(store)])
        self.assertEqual(code, 1)
        self.assertIn("is not valid JSON", err.getvalue())

    def test_a_skill_that_is_not_utf8_is_skipped(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            good = b"---\ndescription: Lint, when the built-in lint skill is available.\n---\n"
            for name, data in (("bad", b"\xff"), ("good", good)):
                skill = Path(tmp) / "plugins/p/skills" / name / "SKILL.md"
                skill.parent.mkdir(parents=True)
                skill.write_bytes(data)
            advisories = overlap.check_presence_mentions(Path(tmp))
        self.assertEqual([a.split()[0] for a in advisories], ["p:good"])

    @unittest.skipUnless(Path("/dev/fd").is_dir(), "needs a path that names a pipe")
    def test_a_piped_store_keeps_its_verdicts_and_dismissals(self) -> None:
        pair = {
            "native": {"name": "commit"},
            "component": {"plugin": "source-control", "skill": "commit"},
        }
        read_end, write_end = os.pipe()
        try:
            store = {"rows": [{**pair, "verdict": "defer"}], "dismissals": [pair]}
            os.write(write_end, json.dumps(store).encode())
            os.close(write_end)
            inventory: dict[str, Any] = {"integrity": {}}
            with tempfile.TemporaryDirectory() as tmp:
                args = argparse.Namespace(
                    store=f"/dev/fd/{read_end}", threshold=0.5, top_k=1
                )
                context = vars(overlap)["_DetectContext"](Path(tmp), inventory, args)
        finally:
            os.close(read_end)
        key = ("commit", "source-control", "commit", "skill")
        self.assertEqual(context.store_verdicts, {key: "defer"})
        self.assertEqual(context.store_dismissals, {key: pair})


if __name__ == "__main__":
    unittest.main()
