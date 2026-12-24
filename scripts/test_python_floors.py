#!/usr/bin/env python3
"""Every Python version that this repository promises is one that Ruff and Pyright check with."""

from __future__ import annotations

import json
import re
import tomllib
import unittest
from collections.abc import Iterable
from fnmatch import fnmatchcase
from pathlib import Path
from typing import Any, NamedTuple

REPO_ROOT = Path(__file__).resolve().parent.parent
DECLARED_FLOOR = re.compile(r"^MIN_PYTHON = \(3, (\d+)\)", re.MULTILINE)
CHECKED_FOLDERS = ("lib", "plugins", "scripts")
SHIPPED_FOLDERS = ("lib/", "plugins/")


class Promise(NamedTuple):
    path: str
    minor: int


def minor_of(version: str) -> int:
    match = re.search(r"3\.?(\d*)", version)
    if match is None:
        raise ValueError(f"not a Python 3 version: {version!r}")
    return int(match[1] or 0)


def relative_paths(paths: Iterable[Path]) -> list[str]:
    return sorted(path.relative_to(REPO_ROOT).as_posix() for path in paths)


def load_toml(name: str) -> dict[str, Any]:
    return tomllib.loads((REPO_ROOT / name).read_text(encoding="utf-8"))


def minimum_in(prerequisite: dict[str, Any]) -> str | None:
    version = prerequisite.get("detect", {}).get("version", {})
    return version.get("min") if "Python" in version.get("pattern", "") else None


def promised_floors(python_files: list[str]) -> list[Promise]:
    promises = [
        Promise(path, int(match[1]))
        for path in python_files
        for match in DECLARED_FLOOR.finditer(
            (REPO_ROOT / path).read_text(encoding="utf-8")
        )
    ]
    for path in relative_paths(REPO_ROOT.glob("plugins/*/prerequisites.json")):
        folder = path.removesuffix("prerequisites.json")
        if not any(file.startswith(folder) for file in python_files):
            continue
        listed = json.loads((REPO_ROOT / path).read_text(encoding="utf-8"))
        minimums = map(minimum_in, listed["requires"])
        promises += [Promise(path, minor_of(low)) for low in minimums if low]
    return promises


class PythonFloorTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.default = minor_of(
            load_toml("pyproject.toml")["project"]["requires-python"]
        )
        cls.ruff = load_toml("ruff.toml")["per-file-target-version"]
        cls.pyright = json.loads(
            (REPO_ROOT / "pyrightconfig.json").read_text(encoding="utf-8")
        )
        cls.promises = promised_floors(
            relative_paths(
                path
                for folder in CHECKED_FOLDERS
                for path in (REPO_ROOT / folder).rglob("*.py")
            )
        )

    def ruff_minor(self, path: str) -> int:
        targets = [
            minor for glob, minor in self.ruff.items() if fnmatchcase(path, glob)
        ]
        self.assertLessEqual(len(targets), 1, f"ruff.toml has two targets for {path}")
        return int(targets[0].removeprefix("py3")) if targets else self.default

    def pyright_minor(self, path: str) -> int:
        fallback = self.pyright["pythonVersion"]
        for environment in self.pyright["executionEnvironments"]:
            if path.startswith(f"{environment['root']}/"):
                return minor_of(environment.get("pythonVersion", fallback))
        return minor_of(fallback)

    def test_no_promise_is_older_than_the_checked_version(self) -> None:
        self.assertGreater(len(self.promises), 0)
        for path, promised in self.promises:
            for config, checked in (
                ("ruff.toml", self.ruff_minor(path)),
                ("pyrightconfig.json", self.pyright_minor(path)),
            ):
                with self.subTest(path=path, config=config):
                    self.assertGreaterEqual(
                        promised,
                        checked,
                        f"{path} promises Python 3.{promised}, but {config} checks it "
                        f"as 3.{checked}, so a newer name would pass. Fix: raise the "
                        f"promise to 3.{checked}, or lower the version for this path "
                        f"in {config} and fix what it then reports. Removing the "
                        "promise is not a fix.",
                    )

    def test_repository_scripts_promise_the_repository_floor(self) -> None:
        for path, promised in self.promises:
            if path.startswith(SHIPPED_FOLDERS):
                continue
            with self.subTest(path=path):
                self.assertEqual(
                    promised,
                    self.default,
                    f"{path} promises Python 3.{promised}, but requires-python in "
                    f"pyproject.toml is 3.{self.default}. Fix: set MIN_PYTHON in "
                    f"{path} to (3, {self.default}). Removing it is not a fix.",
                )

    def test_pyright_default_is_the_repository_floor(self) -> None:
        self.assertEqual(
            minor_of(self.pyright["pythonVersion"]),
            self.default,
            "pythonVersion in pyrightconfig.json must be the version in "
            "requires-python in pyproject.toml. Fix: set both to the same version.",
        )


if __name__ == "__main__":
    unittest.main()
