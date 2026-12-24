#!/usr/bin/env python3
# test-scope: plugins/code-metrics/scripts/collectors/*.py
from __future__ import annotations

import contextlib
import io
import json
import os
import runpy
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from harness.stub_harness import version_gate, write_stub

SCRIPT_DIR = Path(__file__).resolve().parent
OPT_IN = "CODE_METRICS_REPOSITORY_TOOLS"
OPTION_NAMES = ("--output_file=x.py", "--output_file=/tmp/x.py")
RUN_ROW_REASON_LIMIT = 200
WINDOWS_WHICH_SKIPS_CWD = "NODEFAULTCURRENTDIRECTORYINEXEPATH"

ESLINT_OUTPUT = """
printf '[{"filePath": "%s/%s", "messages": [{"ruleId": "RULE", "line": 1,
"message": "MESSAGE"}]}]' "$PWD" "${@: -1}"
"""
COLLECTORS = {
    "dupl": (
        ("dupl", "go", "duplication"),
        'printf \'found 2 clones:\\n  %s:1,9\\n  %s:11,19\\n\' "${@: -1}" "${@: -1}"',
    ),
    "eslint-complexity": (
        ("eslint", "typescript", "cyclomatic"),
        ESLINT_OUTPUT.replace("RULE", "complexity").replace(
            "MESSAGE", "Function 'f' has a complexity of 1."
        ),
    ),
    "gocognit": (
        ("gocognit", "go", "cognitive"),
        'printf \'[{"FuncName": "f", "Complexity": 1, "Pos": {"Filename": "%s", "Line": 1}}]\' "${@: -1}"',
    ),
    "gocyclo": (
        ("gocyclo", "go", "cyclomatic"),
        "printf '1 main f %s:1:1\\n' \"${@: -1}\"",
    ),
    "lizard": (
        ("lizard", "python", "cyclomatic"),
        'printf \'1,1,1,0,1,"f@1-1@%s","%s","f","f( )",1,1\\n\' "${@: -1}" "${@: -1}"',
    ),
    "multimetric": (
        ("multimetric", "python", "halstead"),
        'printf \'{"files": {"%s/%s": {}}}\' "$PWD" "${@: -1}"',
    ),
    "mypy-report": (
        ("mypy", "python", "type_coverage"),
        "printf '%s 0 1 100.00%%\\n' --output_file=x x Total >\"$2/any-exprs.txt\"",
    ),
    "radon": (
        ("radon", "python", "cyclomatic"),
        'printf \'{"%s": [{"name": "f", "lineno": 1, "endline": 1, "complexity": 1}]}\' "${@: -1}"',
    ),
    "scc": (
        ("scc", "python", "file_lines"),
        'printf \'[{"Files": [{"Location": "%s", "Lines": 1}]}]\' "${@: -1}"',
    ),
    "shellmetrics": (
        ("shellmetrics", "bash", "cyclomatic"),
        "printf '%s,f,1,1,1,1,0,0\\n' \"${@: -1}\"",
    ),
    "sonarjs": (
        ("eslint", "typescript", "cognitive"),
        ESLINT_OUTPUT.replace("RULE", "sonarjs/cognitive-complexity").replace(
            "MESSAGE", "Cognitive Complexity from 1"
        ),
    ),
}
PROGRAM_LISTING = """
module.exports = {
  sys: {},
  findConfigFile: () => 'tsconfig.json',
  readConfigFile: () => ({}),
  parseJsonConfigFileContent: () => ({}),
  createProgram: () => ({ getSourceFiles: () => [{ fileName: 'a.ts' }] }),
};
"""
TYPESCRIPT_7_MANIFEST = json.dumps(
    {"version": "7.1.2", "exports": {".": "./index.js", "./sync": "./sync.js"}}
)
TYPESCRIPT_7_API = """
const path = require('path');
class API {
  createSnapshot({ openProjects: [opened] }) {
    const names = [path.join(path.dirname(opened), 'a.ts')];
    const project = { program: { getSourceFileNames: () => names } };
    return { getConfiguredProject: config => (config === opened ? project : undefined) };
  }
  close() {}
}
module.exports = { API };
"""
REPOSITORY_TOOL_COLLECTORS = {
    "eslint-complexity": ("eslint", "typescript", "cyclomatic"),
    "sonarjs": ("eslint", "typescript", "cognitive"),
    "jscpd": ("jscpd", "typescript", "duplication"),
    "type-coverage": ("type-coverage", "typescript", "type_coverage"),
}


def reported_files(stdout: str) -> set[str]:
    rows = [json.loads(line) for line in stdout.splitlines()]
    return {
        entry["file"]
        for row in rows
        for entry in (row, *row.get("instances", []))
        if entry["file"]
    }


class ScratchRepository(unittest.TestCase):
    def setUp(self) -> None:
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.bin = Path(scratch.name) / "bin"
        self.repository = Path(scratch.name) / "repository"
        self.marker = Path(scratch.name) / "repository-code-ran"
        self.bin.mkdir()
        for tool in ("bash", "node"):
            found = shutil.which(tool)
            if found:
                (self.bin / tool).symlink_to(found)
        modules = self.repository / "node_modules"
        for package in ("typescript", "eslint-plugin-sonarjs"):
            (modules / package).mkdir(parents=True)
            (modules / package / "package.json").write_text("{}", encoding="utf-8")

    def run_collector(
        self, name: str, *args: str, opt_in: str = ""
    ) -> subprocess.CompletedProcess[str]:
        script = str(SCRIPT_DIR / f"{name}.py")
        out, err, code = io.StringIO(), io.StringIO(), 0
        with (
            contextlib.chdir(self.repository),
            contextlib.redirect_stdout(out),
            contextlib.redirect_stderr(err),
            mock.patch.dict(os.environ, {"PATH": str(self.bin), OPT_IN: opt_in}),
            mock.patch.object(sys, "argv", [script, *args]),
        ):
            try:
                runpy.run_path(script, run_name="__main__")
            except SystemExit as stop:
                code = int(stop.code or 0)
        return subprocess.CompletedProcess(
            [script, *args], code, out.getvalue(), err.getvalue()
        )


class OptionLikePathTests(ScratchRepository):
    def test_a_path_named_like_an_option_reaches_the_tool_as_a_path(self) -> None:
        argv_log = self.bin / "argv"
        for name, ((tool, language, measure), output) in COLLECTORS.items():
            write_stub(
                self.bin / tool, f'printf "%s\\n" "$@" >"{argv_log}"\n{output}\n'
            )
            for path in OPTION_NAMES:
                with self.subTest(collector=name, path=path):
                    result = self.run_collector(
                        name, "collect", language, measure, path
                    )
                    self.assertEqual(result.returncode, 0, result.stderr)
                    argv = argv_log.read_text(encoding="utf-8").splitlines()
                    self.assertEqual(argv[-1], f"./{path}")
                    self.assertEqual(reported_files(result.stdout), {path})


class RepositoryToolTests(ScratchRepository):
    def plant(self, tool: str) -> None:
        write_stub(
            self.repository / "node_modules" / ".bin" / tool,
            f': >"{self.marker}"\n' + version_gate("9.9.9"),
        )

    def stub_type_coverage(self) -> None:
        write_stub(
            self.bin / "type-coverage",
            'printf \'{"percent": 100, "correctCount": 1, "totalCount": 1, "details": []}\'\n',
        )

    def install_type_coverage_packages(self, packages: Path, typescript: str) -> None:
        for package, source in {
            "type-coverage-core": "",
            "typescript": typescript,
        }.items():
            (packages / package).mkdir(parents=True)
            (packages / package / "index.js").write_text(source, encoding="utf-8")

    def list_program(self, *more: str) -> subprocess.CompletedProcess[str]:
        return self.run_collector(
            "type-coverage", "collect", "typescript", "type_coverage", "a.ts", *more
        )

    def test_the_repository_tool_does_not_run_without_the_opt_in(self) -> None:
        for name, (tool, language, measure) in REPOSITORY_TOOL_COLLECTORS.items():
            self.plant(tool)
            for opt_in in ("", "0"):
                for args in (("probe",), ("collect", language, measure, "a.ts")):
                    with self.subTest(collector=name, opt_in=opt_in, verb=args[0]):
                        result = self.run_collector(name, *args, opt_in=opt_in)
                        self.assertNotEqual(result.returncode, 0)
                        self.assertFalse(self.marker.exists())

    def test_the_windows_tool_lookup_skips_the_audited_directory(self) -> None:
        with mock.patch.dict(os.environ):
            os.environ.pop(WINDOWS_WHICH_SKIPS_CWD, None)
            runpy.run_path(str(SCRIPT_DIR / "adapter_paths.py"))
            self.assertIn(WINDOWS_WHICH_SKIPS_CWD, os.environ)

    def test_windows_needs_python_3_12(self) -> None:
        for minor, code in {11: 2, 12: 0}.items():
            with (
                self.subTest(minor=minor),
                mock.patch.object(sys, "platform", "win32"),
                mock.patch.object(sys, "version_info", (3, minor)),
                mock.patch.dict(sys.modules),
            ):
                sys.modules.pop("adapter_paths", None)
                result = self.run_collector("gocyclo", "measures")
                self.assertEqual(result.returncode, code, result.stderr)
                self.assertEqual(
                    "needs Python 3.12 or later" in result.stderr, code == 2
                )

    def test_the_probe_names_the_skipped_tool_and_the_opt_in(self) -> None:
        for name, (tool, _, _) in REPOSITORY_TOOL_COLLECTORS.items():
            self.plant(tool)
            with self.subTest(collector=name):
                reason = self.run_collector(name, "probe").stderr.strip()
                self.assertIn(f"node_modules/.bin/{tool} was not run", reason)
                self.assertIn(f"{OPT_IN}=1", reason)
                self.assertLessEqual(len(reason), RUN_ROW_REASON_LIMIT)

    def test_the_opt_in_runs_the_repository_tool(self) -> None:
        for name, (tool, _, _) in REPOSITORY_TOOL_COLLECTORS.items():
            self.plant(tool)
            with self.subTest(collector=name):
                result = self.run_collector(name, "probe", opt_in="1")
                self.assertEqual(
                    (result.returncode, result.stdout.strip()), (0, "9.9.9")
                )

    @unittest.skipUnless(shutil.which("node"), "node is not on PATH")
    def test_type_coverage_lists_the_program_with_the_tools_own_typescript(
        self,
    ) -> None:
        self.stub_type_coverage()
        (self.repository / "node_modules" / "typescript" / "index.js").write_text(
            f"require('fs').writeFileSync({json.dumps(str(self.marker))}, '');\n",
            encoding="utf-8",
        )
        for name, packages in {
            "npm": self.bin / "node_modules" / "type-coverage" / "node_modules",
            "shim": self.bin.parent / "store" / "node_modules",
        }.items():
            with self.subTest(layout=name):
                self.install_type_coverage_packages(packages, PROGRAM_LISTING)
                if name == "shim":
                    (packages / "type-coverage").mkdir()
                    (self.bin.parent / "type-coverage").symlink_to(
                        packages / "type-coverage"
                    )
                result = self.list_program()
                self.assertEqual((result.returncode, result.stderr), (0, ""))
                self.assertEqual(reported_files(result.stdout), {"a.ts"})
                self.assertFalse(self.marker.exists())
                shutil.rmtree(packages.parent)

    @unittest.skipUnless(shutil.which("node"), "node is not on PATH")
    def test_type_coverage_lists_the_program_through_the_typescript_7_api(
        self,
    ) -> None:
        self.stub_type_coverage()
        packages = self.bin / "node_modules" / "type-coverage" / "node_modules"
        self.install_type_coverage_packages(
            packages, "module.exports = {version: '7.1.2'};\n"
        )
        typescript = packages / "typescript"
        (typescript / "package.json").write_text(
            TYPESCRIPT_7_MANIFEST, encoding="utf-8"
        )
        (typescript / "sync.js").write_text(TYPESCRIPT_7_API, encoding="utf-8")
        self.assertIn("no tsconfig.json resolves", self.list_program().stderr)
        (self.repository / "tsconfig.json").write_text("{}", encoding="utf-8")
        result = self.list_program("outside.ts")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(reported_files(result.stdout), {"a.ts"})
        self.assertIn("1 scope file(s) are outside the tsconfig program", result.stderr)

    @unittest.skipUnless(shutil.which("node"), "node is not on PATH")
    def test_an_unusable_typescript_is_named_with_its_fix(self) -> None:
        self.stub_type_coverage()
        packages = self.bin / "node_modules" / "type-coverage" / "node_modules"
        for found, source in {
            "no typescript": None,
            "typescript 7.0.0": "module.exports = {version: '7.0.0'};\n",
        }.items():
            with self.subTest(found=found):
                if source:
                    self.install_type_coverage_packages(packages, source)
                reason = self.list_program().stderr
                self.assertIn(found, reason)
                self.assertIn("npm install -g type-coverage typescript with", reason)

    def test_the_multimetric_version_probe_imports_no_repository_module(self) -> None:
        launcher = self.bin / "multimetric"
        launcher.write_text(f"#!{sys.executable}\n", encoding="utf-8")
        launcher.chmod(0o755)
        (self.repository / "email.py").write_text(
            f"open({str(self.marker)!r}, 'w').close()\n", encoding="utf-8"
        )
        result = self.run_collector("multimetric", "probe")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse(self.marker.exists())


if __name__ == "__main__":
    unittest.main()
