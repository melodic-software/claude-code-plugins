#!/usr/bin/env python3
# test-scope: .github/version-bump/policy.yaml .github/scripts/*.*sh scripts/*.*sh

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
SCRIPTS = (".github/scripts/*.*sh", "scripts/*.*sh")
PIN = re.compile(
    r"\b(?!MIN_)(?:"
    r"(?P<version>\w*(?:version|pin|tag)):?=\D*\d+\.\d"
    r"|(?P<checksum>\w+):?=[\"']?[0-9a-f]{64}\b)",
    re.IGNORECASE,
)


def tracked_scripts() -> list[str]:
    git = shutil.which("git")
    if git is None:
        raise RuntimeError("git is not on PATH")
    listed = subprocess.run(
        [git, "ls-files", "--", *SCRIPTS],
        cwd=ROOT,
        check=True,
        capture_output=True,
        text=True,
    ).stdout.splitlines()
    return [path for path in listed if not path.endswith((".test.sh", ".test.bash"))]


def pinned_name(line: str) -> str | None:
    found = PIN.search(line)
    return found and (found["version"] or found["checksum"])


def excepted(file: str, name: str, exceptions: list[dict[str, str]]) -> bool:
    return any(
        {file, name} <= set(re.findall(r"[\w./-]*\w", entry["reason"]))
        for entry in exceptions
    )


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
                        " line that holds the pin, or remove the entry when the file"
                        " no longer pins the tool. Not a fix: removing the entry while"
                        " the pin is still there.",
                    )

    def test_every_pin_has_an_entry_or_a_reason(self) -> None:
        moved = [
            (file, re.compile(pattern))
            for tool in self.policy["tools"].values()
            for file, pattern in pins(tool)
        ]
        for file in tracked_scripts():
            for line in (ROOT / file).read_text(encoding="utf-8").splitlines():
                name = pinned_name(line)
                if name is None or excepted(file, name, self.policy["exceptions"]):
                    continue
                with self.subTest(file=file, line=line):
                    self.assertTrue(
                        any(path == file and rx.search(line) for path, rx in moved),
                        f"{file} pins {name}, and nothing moves it. Fix: read the"
                        " version and checksum from the ci-workflows action that"
                        f" installs the tool, or give {name} its own pattern in the"
                        f" tool's entry in {POLICY}. Only when the bump engine cannot"
                        " read the version, add an exceptions entry whose reason names"
                        f" {file} and {name}. Not a fix: an exceptions entry for a"
                        " version that the engine can read, or renaming the variable.",
                    )

    def test_a_pin_is_found_in_each_shell_form(self) -> None:
        checksum = "0a" * 32
        for line in (
            "TOOL_VERSION=1.2.3",
            "  TOOL_VERSION='1.2.3'",
            "readonly TOOL_VERSION=1.2.3",
            "export TOOL_VERSION=v1.2.3",
            "local -r TOOL_VERSION=1.2.3",
            "declare -r TOOL_VERSION=1.2.3",
            "TOOL_VERSION=${TOOL_VERSION:-1.2.3}",
            ': "${TOOL_VERSION:=1.2.3}"',
        ):
            with self.subTest(line=line):
                self.assertEqual(pinned_name(line), "TOOL_VERSION")
        self.assertEqual(pinned_name("TOOL_TAG=v1.2.3"), "TOOL_TAG")
        self.assertEqual(pinned_name(f'  TOOL_SHA256="{checksum}"'), "TOOL_SHA256")
        self.assertIsNone(pinned_name("MIN_VERSION=1.2.3"))

    def test_a_reason_covers_only_the_pin_it_names(self) -> None:
        exceptions = [{"reason": "scripts/a.sh pins A_VERSION, a dated build."}]
        self.assertTrue(excepted("scripts/a.sh", "A_VERSION", exceptions))
        self.assertFalse(excepted("scripts/a.sh", "B_VERSION", exceptions))
        self.assertFalse(excepted("scripts/b.sh", "A_VERSION", exceptions))


if __name__ == "__main__":
    unittest.main()
