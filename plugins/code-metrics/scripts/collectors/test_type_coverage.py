#!/usr/bin/env python3
"""Output-based tests for the type-coverage adapter at its command line.

type-coverage is an unmanaged out-of-process dependency, so it is stubbed:
each test generates a fake `type-coverage` that replays the committed capture
fixtures/tool-output/type-coverage.json, either on a temporary directory
prepended to PATH or inside a scratch project's node_modules/.bin (design T13;
no executable is committed). The probe's second requirement, a resolvable
`typescript`, is stubbed by a scratch node_modules/typescript/package.json.
"""

from __future__ import annotations

import json
import subprocess
import tempfile
import unittest
from pathlib import Path

from harness.stub_harness import (
    SOURCES,
    TOOL_OUTPUT,
    RunEnv,
    run_adapter,
    version_gate,
    write_stub,
)

SCRIPT_DIR = Path(__file__).resolve().parent
SCRIPT = SCRIPT_DIR / "type-coverage.py"
CAPTURE = TOOL_OUTPUT / "type-coverage.json"
DETAIL = TOOL_OUTPUT / "type-coverage-detail.json"
DETAIL_SCOPE = ("src/a.ts", "src/sub/b.ts", "src/clean.ts", "other/outside.ts")
NO_TYPESCRIPT = "type-coverage needs a resolvable typescript (the probe found none)"


def make_stub(
    path: Path,
    capture: Path = CAPTURE,
    exit_code: int = 0,
    argv_log: Path | None = None,
) -> None:
    log = f'printf \'%s\\n\' "$@" >"{argv_log}"\n' if argv_log is not None else ""
    write_stub(
        path,
        version_gate("Version: 2.30.1")
        + log
        + f'cat "{capture}"\n'
        + f"exit {exit_code}\n",
    )


def make_node_stub(
    path: Path, program: list[str] | None, exit_code: int = 0, stderr: str = ""
) -> None:
    listing = json.dumps(program) if program is not None else "null"
    write_stub(
        path,
        f"printf '%s\\n' '{listing}'\n"
        + (f"printf '%s\\n' '{stderr}' >&2\n" if stderr else "")
        + f"exit {exit_code}\n",
    )


def make_project(
    root: Path, with_typescript: bool = True, local_stub: bool = False
) -> None:
    root.mkdir(parents=True, exist_ok=True)
    if with_typescript:
        package = root / "node_modules" / "typescript" / "package.json"
        package.parent.mkdir(parents=True, exist_ok=True)
        package.write_text('{"name": "typescript", "version": "5.9.3"}\n', "utf-8")
    if local_stub:
        make_stub(root / "node_modules" / ".bin" / "type-coverage")


def run(
    *args: str, path_prefix: Path | None = None, cwd: Path | None = None
) -> subprocess.CompletedProcess[str]:
    return run_adapter(
        SCRIPT, "tc", *args, env_opts=RunEnv(path_prefix=path_prefix, cwd=cwd)
    )


class TypeCoverageProbeTests(unittest.TestCase):
    def test_probe_fails_when_the_binary_is_absent(self) -> None:
        result = run("probe")
        self.assertEqual(result.returncode, 1)
        self.assertIn("not on PATH", result.stderr)
        self.assertNotIn(NO_TYPESCRIPT, result.stderr)

    def test_probe_fails_with_its_own_sentence_when_typescript_does_not_resolve(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            stubs = Path(tmp) / "bin"
            make_stub(stubs / "type-coverage")
            project = Path(tmp) / "project"
            make_project(project, with_typescript=False)
            result = run("probe", path_prefix=stubs, cwd=project)
            self.assertEqual(result.returncode, 1)
            self.assertIn(NO_TYPESCRIPT, result.stderr)

    def test_probe_passes_when_both_the_binary_and_typescript_resolve(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            stubs = Path(tmp) / "bin"
            make_stub(stubs / "type-coverage")
            project = Path(tmp) / "project"
            make_project(project)
            result = run("probe", path_prefix=stubs, cwd=project)
            self.assertEqual((result.returncode, result.stdout.strip()), (0, "2.30.1"))

    def test_probe_finds_the_binary_in_the_project_node_modules(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            empty = Path(tmp) / "bin"
            empty.mkdir()
            project = Path(tmp) / "project"
            make_project(project, local_stub=True)
            result = run_adapter(
                SCRIPT,
                "tc",
                "probe",
                env_opts=RunEnv(
                    path_prefix=empty,
                    cwd=project,
                    env_extra={"CODE_METRICS_REPOSITORY_TOOLS": "1"},
                ),
            )
            self.assertEqual((result.returncode, result.stdout.strip()), (0, "2.30.1"))


class TypeCoverageCollectTests(unittest.TestCase):
    def _collect(
        self,
        tmp: str,
        capture: Path = CAPTURE,
        exit_code: int = 0,
        cwd: Path | None = None,
    ) -> subprocess.CompletedProcess[str]:
        stubs = Path(tmp) / "bin"
        make_stub(stubs / "type-coverage", capture=capture, exit_code=exit_code)
        make_node_stub(stubs / "node", [f"{SOURCES}/cm-sample.ts"])
        return run(
            "collect",
            "typescript",
            "type_coverage",
            f"{SOURCES}/cm-sample.ts",
            path_prefix=stubs,
            cwd=cwd,
        )

    def test_collect_translates_the_capture_into_a_file_row_and_the_language_row(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            result = self._collect(tmp)
            self.assertEqual(result.returncode, 0, result.stderr)
            rows = [json.loads(line) for line in result.stdout.splitlines()]
            self.assertEqual(len(rows), 2)
            language_row, file_row = rows
            self.assertEqual(result.stderr, "")
            self.assertEqual(
                (file_row["file"], file_row["function"], file_row["labels"]),
                (f"{SOURCES}/cm-sample.ts", None, []),
            )
            self.assertEqual(
                file_row["values"],
                {
                    "type_coverage_pct": None,
                    "typed_identifiers": None,
                    "total_identifiers": None,
                    "any_count": 4,
                },
            )
            self.assertEqual(
                (language_row["file"], language_row["function"]), (None, None)
            )
            self.assertEqual(language_row["language"], "typescript")
            self.assertEqual(language_row["collector"], "type-coverage")
            self.assertEqual(language_row["labels"], ["language-total"])
            self.assertEqual(
                language_row["values"],
                {
                    "type_coverage_pct": 55.55,
                    "typed_identifiers": 5,
                    "total_identifiers": 9,
                    "any_count": 4,
                },
            )

    def test_an_error_without_counts_is_a_failure_that_names_the_error(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            capture = Path(tmp) / "capture.json"
            capture.write_text(
                json.dumps(
                    {"succeeded": False, "error": "typescript@7.0.2\nworks from 7.1"}
                ),
                encoding="utf-8",
            )
            project = Path(tmp) / "project"
            project.mkdir()
            result = self._collect(tmp, capture=capture, exit_code=1, cwd=project)
            self.assertEqual((result.returncode, result.stdout), (3, ""))
            self.assertIn("typescript@7.0.2 works from 7.1; ", result.stderr)
            self.assertIn("add one there that includes these files", result.stderr)
            (project / "tsconfig.json").write_text("{}", encoding="utf-8")
            result = self._collect(tmp, capture=capture, exit_code=1, cwd=project)
            self.assertEqual((result.returncode, result.stdout), (3, ""))
            self.assertTrue(
                result.stderr.endswith("typescript@7.0.2 works from 7.1\n"),
                result.stderr,
            )

    def test_file_rows_group_the_listed_occurrences_by_scope_file(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            stubs = Path(tmp) / "bin"
            argv_log = Path(tmp) / "argv"
            make_stub(stubs / "type-coverage", capture=DETAIL, argv_log=argv_log)
            make_node_stub(stubs / "node", ["src/a.ts", "src/clean.ts", "src/sub/b.ts"])
            result = run(
                "collect",
                "typescript",
                "type_coverage",
                *DETAIL_SCOPE,
                path_prefix=stubs,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            rows = [json.loads(line) for line in result.stdout.splitlines()]
            self.assertEqual(
                [(r["file"], r["values"]["any_count"]) for r in rows],
                [
                    (None, 9),
                    ("src/a.ts", 5),
                    ("src/sub/b.ts", 4),
                    ("src/clean.ts", 0),
                ],
            )
            self.assertEqual(rows[0]["values"]["type_coverage_pct"], 57.14)
            self.assertEqual(rows[0]["labels"], ["language-total"])
            self.assertEqual(
                result.stderr.strip(),
                "1 scope file(s) are outside the tsconfig program and were not "
                "measured: other/outside.ts",
            )
            argv = argv_log.read_text(encoding="utf-8").splitlines()
            self.assertEqual(
                argv[:5],
                ["--detail", "--json-output", "--show-relative-path", "--", "src/a.ts"],
            )

    def test_the_program_drops_node_modules_by_segment_not_by_substring(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            stubs = Path(tmp) / "bin"
            helper = Path(tmp) / "src" / "node_modules_helper.ts"
            helper.parent.mkdir(parents=True)
            helper.write_text("export const x: any = 1;\n", encoding="utf-8")
            capture = Path(tmp) / "capture.json"
            capture.write_text(
                json.dumps(
                    {
                        "percent": 50.0,
                        "correctCount": 1,
                        "totalCount": 2,
                        "details": [
                            {
                                "filePath": "src/node_modules_helper.ts",
                                "line": 0,
                                "character": 13,
                                "text": "x",
                            }
                        ],
                    }
                ),
                encoding="utf-8",
            )
            make_stub(stubs / "type-coverage", capture=capture)
            make_node_stub(
                stubs / "node",
                [
                    str(helper),
                    str(Path(tmp) / "node_modules" / "dep" / "index.d.ts"),
                ],
            )
            result = run(
                "collect",
                "typescript",
                "type_coverage",
                "src/node_modules_helper.ts",
                "node_modules/dep/index.d.ts",
                path_prefix=stubs,
                cwd=Path(tmp),
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            rows = [json.loads(line) for line in result.stdout.splitlines()]
            self.assertEqual(
                [(r["file"], r["values"]["any_count"]) for r in rows],
                [(None, 1), ("src/node_modules_helper.ts", 1)],
            )
            self.assertEqual(
                result.stderr.strip(),
                "1 scope file(s) are outside the tsconfig program and were not "
                "measured: node_modules/dep/index.d.ts",
            )

    def test_an_unreadable_program_keeps_only_the_listed_files(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            stubs = Path(tmp) / "bin"
            make_stub(stubs / "type-coverage", capture=DETAIL)
            make_node_stub(
                stubs / "node", None, exit_code=1, stderr="Cannot find module"
            )
            result = run(
                "collect",
                "typescript",
                "type_coverage",
                *DETAIL_SCOPE,
                path_prefix=stubs,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            rows = [json.loads(line) for line in result.stdout.splitlines()]
            self.assertEqual(
                [r["file"] for r in rows], [None, "src/a.ts", "src/sub/b.ts"]
            )
            self.assertEqual(
                result.stderr.strip(),
                "the tsconfig program could not be read (Cannot find module); "
                "only scope files with a listed occurrence have a row",
            )

    def test_a_reporting_exit_code_still_yields_a_row(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            result = self._collect(tmp, exit_code=1)
            self.assertEqual(result.returncode, 0, result.stderr)
            row = json.loads(result.stdout.splitlines()[0])
            self.assertEqual(row["values"]["type_coverage_pct"], 55.55)

    def test_a_capture_without_details_reports_a_null_any_count(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            payload = json.loads(CAPTURE.read_text(encoding="utf-8"))
            payload.pop("details")
            terse = Path(tmp) / "terse.json"
            terse.write_text(json.dumps(payload), encoding="utf-8")
            result = self._collect(tmp, capture=terse)
            self.assertEqual(result.returncode, 0, result.stderr)
            row = json.loads(result.stdout.splitlines()[0])
            self.assertIsNone(row["values"]["any_count"])
            self.assertEqual(row["values"]["typed_identifiers"], 5)

    def test_a_null_percent_stays_null_rather_than_becoming_zero(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            empty = Path(tmp) / "empty.json"
            empty.write_text(
                json.dumps(
                    {
                        "succeeded": True,
                        "details": [],
                        "correctCount": 0,
                        "percent": None,
                        "percentString": "NaN",
                        "totalCount": 0,
                    }
                ),
                encoding="utf-8",
            )
            result = self._collect(tmp, capture=empty)
            self.assertEqual(result.returncode, 0, result.stderr)
            rows = [json.loads(line) for line in result.stdout.splitlines()]
            self.assertEqual(len(rows), 1)
            self.assertIsNone(rows[0]["values"]["type_coverage_pct"])
            self.assertEqual(rows[0]["values"]["any_count"], 0)

    def test_unparsable_output_is_exit_3(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            broken = Path(tmp) / "broken.json"
            broken.write_text("ts.SyntaxKind is undefined", encoding="utf-8")
            result = self._collect(tmp, capture=broken)
            self.assertEqual(result.returncode, 3)
            self.assertIn("unparsable", result.stderr)


class TypeCoverageVerbTests(unittest.TestCase):
    def test_other_verbs(self) -> None:
        self.assertEqual(run("measures").stdout.strip(), "typescript/type_coverage")
        self.assertIn("type-coverage", run("install_hint").stdout)
        self.assertIn("typescript", run("install_hint").stdout)
        self.assertEqual(
            run("collect", "typescript", "cyclomatic", "x.ts").returncode, 2
        )
        self.assertEqual(run().returncode, 2)


if __name__ == "__main__":
    unittest.main()
