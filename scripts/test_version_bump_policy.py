#!/usr/bin/env python3
# test-scope: .github/version-bump/policy.yaml .github/scripts/*.sh scripts/*.sh

from __future__ import annotations

import re
import shutil
import subprocess
import unittest
from pathlib import Path
from typing import Any

import yaml

ROOT = Path(__file__).resolve().parent.parent
POLICY = ".github/version-bump/policy.yaml"
PIN = re.compile(r"^(?!MIN_)\w*(?:version|pin)=\D*\d+\.\d", re.IGNORECASE)


def tracked_scripts() -> list[str]:
    git = shutil.which("git")
    if git is None:
        raise RuntimeError("git is not on PATH")
    listed = subprocess.run(
        [git, "ls-files", "--", ".github/scripts/*.sh", "scripts/*.sh"],
        cwd=ROOT,
        check=True,
        capture_output=True,
        text=True,
    ).stdout.splitlines()
    return [path for path in listed if not path.endswith(".test.sh")]


def pins(tool: dict[str, Any]) -> list[tuple[str, str]]:
    return [
        (tool["file"], tool["version"]["regex"]),
        *(
            (field.get("file", tool["file"]), field["path"]["regex"])
            for field in tool.get("fields", [])
        ),
    ]


class VersionBumpPolicyTests(unittest.TestCase):
    def setUp(self) -> None:
        self.policy = yaml.safe_load((ROOT / POLICY).read_text(encoding="utf-8"))

    def test_every_entry_matches_one_line_of_its_file(self) -> None:
        for name, tool in self.policy["tools"].items():
            for file, pattern in pins(tool):
                with self.subTest(tool=name, file=file, pattern=pattern):
                    lines = (ROOT / file).read_text(encoding="utf-8").splitlines()
                    found = [m for line in lines if (m := re.search(pattern, line))]
                    self.assertEqual(
                        [len(m.groups()) for m in found],
                        [1],
                        f"{POLICY}, tool {name}: {pattern!r} must match one line of"
                        f" {file} and have one group. Fix: make the pattern match the"
                        " line that holds the pin. Not a fix: removing the entry.",
                    )

    def test_every_pinned_version_has_an_entry_or_a_reason(self) -> None:
        moved = [
            (file, re.compile(pattern))
            for tool in self.policy["tools"].values()
            for file, pattern in pins(tool)
        ]
        reasons = " ".join(e["reason"] for e in self.policy["exceptions"])
        for file in tracked_scripts():
            for line in (ROOT / file).read_text(encoding="utf-8").splitlines():
                if not PIN.search(line) or f"{file} " in reasons:
                    continue
                with self.subTest(file=file, line=line):
                    self.assertTrue(
                        any(path == file and rx.search(line) for path, rx in moved),
                        f"{file} pins {line!r}, and nothing moves it. Fix: read the"
                        " version from the ci-workflows action that installs the tool,"
                        f" or add a tools entry to {POLICY}. Not a fix: an exceptions"
                        " entry for a version that the bump engine can read.",
                    )


if __name__ == "__main__":
    unittest.main()
