#!/usr/bin/env python3
# test-scope: pyproject.toml ruff.toml pyrightconfig.json scripts/lint-ratchet.py
# test-scope: lib/*.py plugins/*.py scripts/*.py plugins/*/prerequisites.json plugins/*/pydeps.json
"""Every Python version that this repository promises is one that Ruff and Pyright check with."""

from __future__ import annotations

import importlib.util
import json
import re
import tempfile
import tomllib
import unittest
from fnmatch import fnmatchcase
from pathlib import Path
from typing import Any, NamedTuple

REPO_ROOT = Path(__file__).resolve().parent.parent
SPEC = importlib.util.spec_from_file_location(
    "lint_ratchet", REPO_ROOT / "scripts/lint-ratchet.py"
)
assert SPEC and SPEC.loader
lint_ratchet = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(lint_ratchet)

DECLARATION = re.compile(r"^MIN_PYTHON\b[^=\n]*=(.*)$", re.MULTILINE)
READ_FROM_PYDEPS_JSON = "python_min"
CHECKED_FOLDERS = ("lib", "plugins", "scripts")


class Promise(NamedTuple):
    path: str
    minor: int
    covers: list[str]


def minor_of(version: str) -> int:
    match = re.search(r"3\.?(\d*)", version)
    if match is None:
        raise ValueError(f"not a Python 3 version: {version!r}")
    return int(match[1] or 0)


def minimum_in(prerequisite: dict[str, Any]) -> str | None:
    version = prerequisite.get("detect", {}).get("version", {})
    return version.get("min") if "Python" in version.get("pattern", "") else None


class Repository:
    def __init__(self, root: Path) -> None:
        self.root = root
        self.ruff_targets = self.toml("ruff.toml")["per-file-target-version"]
        self.pyright_floors = lint_ratchet.configured_floors(root)
        pyright = json.loads(self.text("pyrightconfig.json"))
        self.pyright_default = minor_of(pyright["pythonVersion"])
        self.unchecked = [f"{folder}/*" for folder in pyright["exclude"]]
        self.default = minor_of(
            self.toml("pyproject.toml")["project"]["requires-python"]
        )

    def text(self, path: str) -> str:
        return (self.root / path).read_text(encoding="utf-8")

    def toml(self, path: str) -> dict[str, Any]:
        return tomllib.loads(self.text(path))

    def matching(self, pattern: str) -> list[str]:
        return sorted(
            path.relative_to(self.root).as_posix() for path in self.root.glob(pattern)
        )

    def shipped_python_files(self) -> list[str]:
        return [
            path
            for folder in CHECKED_FOLDERS
            for path in self.matching(f"{folder}/**/*.py")
            if not Path(path).name.startswith("test_")
            and not any(fnmatchcase(path, glob) for glob in self.unchecked)
        ]

    def declared_minor(self, path: str) -> int | None:
        match = DECLARATION.search(self.text(path))
        if match is None or READ_FROM_PYDEPS_JSON in match[1]:
            return None
        minors = re.findall(r"\(3, (\d+)", match[1])
        if not minors:
            raise AssertionError(
                f"{path}: this suite cannot read the version in MIN_PYTHON. Fix: write "
                "it on one line as a tuple of numbers, such as (3, 10). Renaming or "
                "removing MIN_PYTHON is not a fix."
            )
        return min(map(int, minors))

    def promises(self) -> list[Promise]:
        files = self.shipped_python_files()
        declared = {path: self.declared_minor(path) for path in files}
        promises = [
            Promise(path, minor, [path]) for path, minor in declared.items() if minor
        ]
        for path in self.matching("plugins/**/pydeps.json"):
            minimum = json.loads(self.text(path))[READ_FROM_PYDEPS_JSON]
            promises.append(Promise(path, minor_of(minimum), [path]))
        for path in self.matching("plugins/*/prerequisites.json"):
            folder = path.removesuffix("prerequisites.json")
            covers = [
                file for file in files if file.startswith(folder) and not declared[file]
            ]
            minimums = map(minimum_in, json.loads(self.text(path))["requires"])
            promises += [
                Promise(path, minor_of(low), covers) for low in minimums if low
            ]
        return promises

    def ruff_minor(self, path: str) -> int:
        globs = [glob for glob in self.ruff_targets if fnmatchcase(path, glob)]
        if len(globs) > 1:
            raise AssertionError(
                f"ruff.toml: per-file-target-version has {len(globs)} globs for {path}: "
                f"{', '.join(globs)}. Fix: narrow or remove globs until one matches. "
                "Lowering the promise is not a fix."
            )
        return minor_of(self.ruff_targets[globs[0]]) if globs else self.default

    def pyright_minor(self, path: str) -> int:
        version = lint_ratchet.floor_of(path, self.pyright_floors)
        return minor_of(version) if version else self.pyright_default

    def checked_minor(self, path: str) -> tuple[int, str, str]:
        return max(
            (self.ruff_minor(path), "ruff.toml", path),
            (self.pyright_minor(path), "pyrightconfig.json", path),
        )

    def broken_promises(self) -> list[str]:
        broken: list[str] = []
        for path, promised, covers in self.promises():
            if not covers:
                continue
            checked, config, file = max(map(self.checked_minor, covers))
            if promised < checked:
                broken.append(
                    f"{path} promises Python 3.{promised}, but {config} checks {file} as "
                    f"3.{checked}, so a newer name would pass. Fix: raise the promise to "
                    f"3.{checked}. Removing the promise or lowering the version in "
                    f"{config} is not a fix."
                )
        return broken


class PythonFloorTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.repository = Repository(REPO_ROOT)

    def test_no_promise_is_older_than_the_checked_version(self) -> None:
        self.assertGreater(len(self.repository.promises()), 0)
        broken = self.repository.broken_promises()
        self.assertFalse(broken, "\n".join(broken))

    def test_repository_scripts_promise_the_repository_floor(self) -> None:
        default = self.repository.default
        for path, promised, _ in self.repository.promises():
            if not path.startswith("scripts/"):
                continue
            with self.subTest(path=path):
                self.assertEqual(
                    promised,
                    default,
                    f"{path} promises Python 3.{promised}, but requires-python in "
                    f"pyproject.toml is 3.{default}. Fix: set MIN_PYTHON in {path} to "
                    f"(3, {default}). Removing it is not a fix.",
                )

    def test_pyright_default_is_the_repository_floor(self) -> None:
        default = self.repository.default
        self.assertEqual(
            self.repository.pyright_default,
            default,
            "pythonVersion in pyrightconfig.json is not the version in requires-python "
            f"in pyproject.toml. Fix: set pythonVersion to 3.{default}. Lowering "
            "requires-python is not a fix.",
        )


class PlantedPromiseTests(unittest.TestCase):
    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.write("pyproject.toml", '[project]\nrequires-python = ">=3.12"\n')
        self.write("ruff.toml", '[per-file-target-version]\n"plugins/**" = "py310"\n')
        self.write_environments({"root": "plugins", "pythonVersion": "3.10"})
        self.write("plugins/a/tool.py", "")

    def write(self, path: str, text: str) -> None:
        target = self.root / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text, encoding="utf-8")

    def write_environments(self, *environments: dict[str, str]) -> None:
        config = {
            "exclude": ["**/evals/fixtures"],
            "pythonVersion": "3.12",
            "executionEnvironments": environments,
        }
        self.write("pyrightconfig.json", json.dumps(config))

    def write_plugin_promise(self, minimum: str) -> None:
        version = {"pattern": "Python (.*)", "min": minimum}
        self.write(
            "plugins/a/prerequisites.json",
            json.dumps({"requires": [{"detect": {"version": version}}]}),
        )

    def assert_broken(self, *wanted: str) -> None:
        broken = Repository(self.root).broken_promises()
        self.assertEqual(len(broken), 1, broken)
        for text in wanted:
            self.assertIn(text, broken[0])

    def assert_kept(self) -> None:
        self.assertEqual(Repository(self.root).broken_promises(), [])

    def test_the_stated_fix_clears_an_old_promise_in_each_spelling(self) -> None:
        for old, fixed in (
            ("(3, 8)", "(3, 10)"),
            ("(3, 8, 0)", "(3, 10, 0)"),
            (
                '(3, 12) if sys.platform == "win32" else (3, 8)',
                '(3, 12) if sys.platform == "win32" else (3, 10)',
            ),
        ):
            with self.subTest(old=old):
                self.write("plugins/a/tool.py", f"MIN_PYTHON = {old}\n")
                self.assert_broken(
                    "plugins/a/tool.py promises Python 3.8", "raise the promise to 3.10"
                )
                self.write("plugins/a/tool.py", f"MIN_PYTHON = {fixed}\n")
                self.assert_kept()

    def test_a_version_that_cannot_be_read_stops_the_suite(self) -> None:
        self.write("plugins/a/tool.py", "MIN_PYTHON = OLDEST\n")
        with self.assertRaisesRegex(AssertionError, "plugins/a/tool.py: .* Fix: "):
            Repository(self.root).broken_promises()

    def test_a_plugin_promise_covers_every_file_that_makes_none_itself(self) -> None:
        self.write_plugin_promise("3.10")
        self.write("plugins/a/new/tool.py", "")
        self.write_environments(
            {"root": "plugins/a/new"}, {"root": "plugins", "pythonVersion": "3.10"}
        )
        self.assert_broken(
            "plugins/a/prerequisites.json promises Python 3.10",
            "checks plugins/a/new/tool.py as 3.12",
        )
        self.write("plugins/a/new/tool.py", "MIN_PYTHON = (3, 12)\n")
        self.assert_kept()
        self.write("plugins/a/new/tool.py", "")
        self.write_plugin_promise("3.12")
        self.assert_kept()

    def test_a_pydeps_promise_is_read_from_its_json_file(self) -> None:
        self.write(
            "plugins/a/pydeps.py", 'MIN_PYTHON = _version(_CONFIG["python_min"])\n'
        )
        self.write("plugins/a/pydeps.json", '{"python_min": "3.9"}')
        self.assert_broken("plugins/a/pydeps.json promises Python 3.9")

    def test_two_ruff_globs_for_one_file_name_their_fix(self) -> None:
        self.write("plugins/a/tool.py", "MIN_PYTHON = (3, 10)\n")
        self.write(
            "ruff.toml",
            '[per-file-target-version]\n"plugins/**" = "py310"\n"plugins/a/**" = "py39"\n',
        )
        with self.assertRaisesRegex(AssertionError, "2 globs for .* Fix: narrow"):
            Repository(self.root).broken_promises()


if __name__ == "__main__":
    unittest.main()
