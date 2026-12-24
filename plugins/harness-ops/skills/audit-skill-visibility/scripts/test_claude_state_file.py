#!/usr/bin/env python3

from __future__ import annotations

import contextlib
import io
import json
import os
import tempfile
import unittest
from pathlib import Path
from typing import Any
from unittest import mock

import audit_skill_visibility as engine


def _write_json(path: str | Path, blob: Any) -> None:
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    Path(path).write_text(json.dumps(blob), encoding="utf-8")


class AuditedConfigDirTest(unittest.TestCase):
    def test_a_relocated_config_dir_supplies_the_counters_and_the_plugins(self):
        with tempfile.TemporaryDirectory() as tmp:
            plugin = Path(tmp, "alpha")
            (plugin / "skills" / "one").mkdir(parents=True)
            (plugin / "skills" / "one" / "SKILL.md").write_bytes(
                b'---\ndescription: "d"\n---\n\xff\n'
            )
            install = {"scope": "user", "version": "1", "installPath": str(plugin)}
            Path(tmp, "plugins").mkdir()
            _write_json(
                str(Path(tmp, "plugins", "installed_plugins.json")),
                {"version": 2, "plugins": {"alpha@mkt": [install]}},
            )
            _write_json(
                str(Path(tmp, ".claude.json")),
                {"firstStartTime": "2026-08-01T00:00:00Z"},
            )
            env = {"CLAUDE_CONFIG_DIR": tmp, "CLAUDE_PROJECT_DIR": tmp, "HOME": tmp}
            out = io.StringIO()
            with mock.patch.dict(os.environ, env), contextlib.redirect_stdout(out):
                rc = engine.main(["--installed", "--render", "json"])
        self.assertEqual(rc, 0)
        model = json.loads(out.getvalue())
        self.assertEqual([s["source"] for s in model["sources"]], ["native"])
        (row,) = model["skills"]
        self.assertEqual(row["qualified_name"], "alpha:one")

    def _install(self, name: str, config_dir: Path, state: Path, count: int):
        plugin = config_dir / "src" / name
        (plugin / "skills" / "one").mkdir(parents=True)
        (plugin / "skills" / "one" / "SKILL.md").write_text(
            '---\ndescription: "d"\n---\n', encoding="utf-8"
        )
        install = {"scope": "user", "version": "1", "installPath": str(plugin)}
        _write_json(
            config_dir / "plugins" / "installed_plugins.json",
            {"version": 2, "plugins": {f"{name}@mkt": [install]}},
        )
        usage = {"usageCount": count, "lastUsedAt": 1785600000000}
        _write_json(
            state,
            {
                "firstStartTime": "2026-08-01T00:00:00Z",
                "skillUsage": {f"{name}:one": usage},
            },
        )

    def _audited_counts(self, relocated: str, first_source: str, state: str = ""):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            work = home / ".claude-work"
            self._install("personal", home / ".claude", home / ".claude.json", 50)
            self._install("work", work, work / ".claude.json", 7)
            other = home / "mnt"
            self._install("other", other / ".claude", other / ".claude.json", 9)
            source = {"name": "a", "host": "host-a", "platform": "linux"}
            source["config_dir"] = str(home / first_source)
            _write_json(
                home / "sources.json",
                {"schema": "transcript-sources/v1", "sources": [source]},
            )
            env = {
                "CLAUDE_CONFIG_DIR": str(home / relocated) if relocated else "",
                "CLAUDE_PROJECT_DIR": tmp,
                "HOME": tmp,
            }
            argv = ["--installed", "--sources-file", str(home / "sources.json")]
            argv += ["--render", "json", "--now", "2026-08-02T00:00:00Z"]
            argv += ["--claude-json", str(home / state)] if state else []
            out = io.StringIO()
            with mock.patch.dict(os.environ, env), contextlib.redirect_stdout(out):
                self.assertEqual(engine.main(argv), 0)
        skills = json.loads(out.getvalue())["skills"]
        return {r["qualified_name"]: r["observation"]["count"] for r in skills}

    def test_the_counters_come_from_the_audited_config_dir(self):
        personal, work = {"personal:one": 50}, {"work:one": 7}
        for relocated, first_source, expected in (
            (".claude-work", ".claude", personal),
            (".claude-work", ".claude-work", work),
            ("", ".claude", personal),
            ("", ".claude-work", work),
            ("", "mnt/.claude", {"other:one": 9}),
        ):
            with self.subTest(relocated=relocated, first_source=first_source):
                self.assertEqual(
                    self._audited_counts(relocated, first_source), expected
                )

    def test_an_explicit_state_file_outranks_the_audited_config_dir(self):
        counts = self._audited_counts("", ".claude", ".claude-work/.claude.json")
        self.assertEqual(counts, {"personal:one": 0})


if __name__ == "__main__":
    unittest.main()
