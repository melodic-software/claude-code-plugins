#!/usr/bin/env python3
"""Adapter for `type-coverage`, the TypeScript type-debt collector.

Adapter contract (design/contracts.md section 3): `probe`, `measures`,
`collect <language> <measure> <file>...`, `install_hint`.

The measure is type-coverage's own ratio, the count of identifiers whose type
is not `any` over the total identifier count. It is not mypy's Any-expression
coverage, and the two percentages are never compared with each other.

Facts verified against type-coverage 2.30.1 and typescript 5.9.3 on
2026-09-05, and replayed by fixtures/tool-output/type-coverage.json; again on
2026-12-23 with type-coverage 2.31.3 and typescript 6.0.3 and 7.1.2:

- `--json-output` is a boolean flag: the JSON goes to stdout, with
  `correctCount`, `totalCount`, `percent` (`null` when nothing was counted),
  and, only when `--detail` is also passed, `details[]`, one entry per `any`
  location (`filePath`, 0-based `line` and `character`, the identifier
  `text`). So `collect` runs
  `type-coverage --detail --json-output --show-relative-path -- <files>` and
  the language row's `any_count` is `null` when the tool listed no locations at
  all.
- `--show-relative-path` makes `filePath` relative to the working directory
  (the tool resolves it against the cwd otherwise), which is how the
  dispatcher's scope paths are written; both sides are compared as absolute,
  normcased paths, so a Windows `filePath` with backslashes still matches.
- the CLI exposes no per-file denominator (its core's `fileCounts` option is
  never passed), so a file row carries `any_count` alone, the occurrences
  listed for that file, with the other three values `null`.
- the tool counts only the files of its `tsconfig.json` program and does not
  say which those are (verified on 2.30.1: a file outside `include`
  contributes nothing and is not named), so the program's file set is read
  through the `typescript` the tool itself loads (one `node` call: `createProgram`
  up to TypeScript 6, the `typescript/sync` API from 7.1, the source files outside
  `node_modules`; this is the set core's `lint` iterates). A scope file in the
  program with no listed occurrence reads `any_count: 0`, a measured zero; a
  scope file outside it gets no row and is counted in a stderr note the
  dispatcher relays as the run row's reason. When that call fails, only scope
  files with a listed occurrence get a row and the note says why. No file
  rows are emitted when `totalCount` is 0.
- files after `--` restrict the run to those files, so the row is the scope the
  dispatcher asked for rather than a project-wide figure. The tool still reads
  the working directory's `tsconfig.json`. Without one, typescript 6.0.3 and
  5.9.3 measure those files under default compiler options, and typescript
  7.1.2 prints an `error` without counts, which is exit 3. `percent: null`
  means that none of the files was counted, for example because all are outside
  the program; it stays `null` here rather than becoming zero.
- the tool crashes (`ts.SyntaxKind` undefined) when `typescript` does not
  resolve from the project, so `probe` requires both the binary and a
  resolvable `typescript` (design T1). A type-coverage and typescript that do
  not fit together (typescript 7.1 needs type-coverage-core 2.31) is not something
  the probe can distinguish; it surfaces as exit 3 with the tool's own error.

When the user allows the repository's own tools (`repository_tool`), the
project's pinned version wins over anything on `PATH`; otherwise only `PATH` is
read. Nothing is ever installed or fetched.
"""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
from collections import Counter
from pathlib import Path
from typing import Any, cast

from adapter_paths import (
    REPOSITORY_TOOLS,
    AdapterVerbs,
    dispatch,
    no_tool,
    normalize,
    print_version,
    repository_tool,
    require_python,
)

NAME = "type-coverage"
MEASURE = "type_coverage"
LANGUAGE = "typescript"
NO_TYPESCRIPT = "type-coverage needs a resolvable typescript (the probe found none)"
NO_TSCONFIG = (
    "with TypeScript 7.1 or later, type-coverage needs a tsconfig.json in the working directory: "
    "add one there that includes these files, or run from the directory that has it; "
    "leaving the files out of the audit does not measure them"
)
PROGRAM_SCRIPT = """
const fs = require('fs');
const path = require('path');
const tool = process.argv[1];
const packages = [['node_modules'], ['..']]
  .map(up => path.join(path.dirname(tool), ...up, 'type-coverage'))
  .filter(dir => fs.existsSync(dir))
  .map(dir => fs.realpathSync(dir));
let ts = {};
let API;
let found = 'no typescript';
try {
  const core = require.resolve('type-coverage-core', { paths: [tool, ...packages] });
  const load = name => require(require.resolve(name, { paths: [core] }));
  ts = load('typescript');
  found = `typescript ${ts.version} without a compiler API`;
  if (!ts.createProgram) ({ API } = load('typescript/sync'));
} catch (error) {
  if (!['MODULE_NOT_FOUND', 'ERR_PACKAGE_PATH_NOT_EXPORTED'].includes(error.code)) throw error;
}
if (!ts.createProgram && !API) {
  console.error(`${found} beside type-coverage: install typescript 7.1 or later there, for example `
    + `npm install -g type-coverage typescript with that copy first on PATH; looked from ${tool}`);
  process.exit(1);
}
const listWithApi = () => {
  const config = path.resolve('tsconfig.json');
  if (!fs.existsSync(config)) return null;
  const api = new API({ cwd: process.cwd() });
  try {
    const { program } = api.createSnapshot({ openProjects: [config] }).getConfiguredProject(config);
    return program.getSourceFileNames();
  } finally {
    api.close();
  }
};
const listWithCompiler = () => {
  const config = ts.findConfigFile(process.cwd(), ts.sys.fileExists);
  if (!config) return null;
  const read = ts.readConfigFile(config, ts.sys.readFile);
  const parsed = ts.parseJsonConfigFileContent(read.config || {}, ts.sys, path.dirname(config));
  return ts.createProgram(parsed.fileNames, parsed.options).getSourceFiles().map(f => f.fileName);
};
console.log(JSON.stringify(API ? listWithApi() : listWithCompiler()));
"""


def resolve_binary() -> str | None:
    return repository_tool(NAME) or shutil.which(NAME)


def typescript_resolves() -> bool:
    """True when `typescript` resolves from the current directory."""
    if (Path("node_modules") / "typescript" / "package.json").is_file():
        return True
    node = shutil.which("node")
    if not node:
        return False
    try:
        result = subprocess.run(  # noqa: S603 - the user's node resolves a name and runs no module
            [node, "-e", "require.resolve('typescript')"],
            capture_output=True,
            text=True,
            check=False,
        )
    except OSError:
        return False
    return result.returncode == 0


def probe() -> int:
    exe = resolve_binary()
    if not exe:
        print(no_tool(NAME), file=sys.stderr)
        return 1
    if not typescript_resolves():
        print(NO_TYPESCRIPT, file=sys.stderr)
        return 1
    return print_version(exe, NAME)


def _key(path: str) -> str:
    resolved = normalize(str(Path(path).absolute()))
    return resolved.lower() if os.name == "nt" else resolved


def _under_node_modules(path: str) -> bool:
    """True when a whole path segment is `node_modules`, the dependency tree
    the tool itself leaves out; a file whose name merely contains the string
    (`src/node_modules_helper.ts`) is a source file and stays."""
    return "node_modules" in re.split(r"[\\/]", path)


def _row(language: str, file: str | None, values: dict, labels: list[str]) -> dict:
    return {
        "file": file,
        "function": None,
        "language": language,
        "values": values,
        "collector": NAME,
        "labels": labels,
    }


def program_files(exe: str) -> tuple[set[str] | None, str]:
    """The tsconfig program's files as match keys, or None and why not."""
    node = shutil.which("node")
    if not node:
        return None, "node is not on PATH"
    try:
        result = subprocess.run(  # noqa: S603 - the user's node and a fixed script
            [node, "-e", PROGRAM_SCRIPT, str(Path(exe).resolve())],
            capture_output=True,
            text=True,
            check=False,
        )
    except OSError as exc:
        return None, f"node failed to start: {exc}"
    if result.returncode != 0:
        said = result.stderr.strip().splitlines()
        fallback = said[-1] if said else f"node exited {result.returncode}"
        reason = next((line for line in said if "Error:" in line), fallback)
        return None, reason[:200]
    try:
        listed = json.loads(result.stdout)
    except json.JSONDecodeError:
        return None, "the program listing was not JSON"
    if not isinstance(listed, list):
        return None, "no tsconfig.json resolves from the working directory"
    return {
        _key(str(name)) for name in listed if not _under_node_modules(str(name))
    }, ""


def uncounted_error(payload: Any) -> str:
    if not isinstance(payload, dict):
        return ""
    answer = cast("dict[str, Any]", payload)
    said = "" if "totalCount" in answer else str(answer.get("error", ""))
    return " ".join(said.split())


def translate(
    payload: Any,
    language: str,
    files: list[str],
    program: set[str] | None,
    why_no_program: str,
) -> tuple[list[dict], list[str]]:
    """The rows for one capture, the language row first, and the notes for
    stderr: a row per scope file in the tsconfig program when the tool counted
    anything; scope files outside the program are named in a note, never
    given a 0."""
    percent = payload.get("percent")
    details = payload.get("details")
    notes: list[str] = []
    file_rows: list[dict] = []
    if payload.get("totalCount") and isinstance(details, list):
        listed = Counter(_key(str(entry.get("filePath", ""))) for entry in details)
        outside: list[str] = []
        for path in files:
            key = _key(path)
            if program is None:
                if key not in listed:
                    continue
            elif key not in program:
                outside.append(path)
                continue
            file_rows.append(
                _row(
                    language,
                    path,
                    {
                        "type_coverage_pct": None,
                        "typed_identifiers": None,
                        "total_identifiers": None,
                        "any_count": listed[key],
                    },
                    [],
                )
            )
        if program is None:
            notes.append(
                f"the tsconfig program could not be read ({why_no_program}); "
                "only scope files with a listed occurrence have a row"
            )
        elif outside:
            shown = ", ".join(outside[:3]) + (", ..." if len(outside) > 3 else "")
            notes.append(
                f"{len(outside)} scope file(s) are outside the tsconfig program "
                f"and were not measured: {shown}"
            )
    language_row = _row(
        language,
        None,
        {
            "type_coverage_pct": float(percent) if percent is not None else None,
            "typed_identifiers": payload.get("correctCount"),
            "total_identifiers": payload.get("totalCount"),
            "any_count": len(details) if isinstance(details, list) else None,
        },
        ["language-total"],
    )
    return [language_row, *file_rows], notes


def collect(language: str, measure: str, files: list[str]) -> int:
    if measure != MEASURE:
        print(f"{NAME}.py: cannot collect {measure}", file=sys.stderr)
        return 2
    exe = resolve_binary()
    if not exe:
        print(no_tool(NAME), file=sys.stderr)
        return 3
    result = subprocess.run(  # noqa: S603 - exe is the user's tool, or one REPOSITORY_TOOLS allows; file names follow --
        [exe, "--detail", "--json-output", "--show-relative-path", "--", *files],
        capture_output=True,
        text=True,
        check=False,
    )
    try:
        payload = json.loads(result.stdout)
    except json.JSONDecodeError as exc:
        print(
            f"{NAME}.py: unparsable {NAME} output ({exc}); stderr: {result.stderr.strip()}",
            file=sys.stderr,
        )
        return 3
    said = uncounted_error(payload)
    if said:
        fix = "" if Path("tsconfig.json").is_file() else f"; {NO_TSCONFIG}"
        print(f"{NAME}.py: {NAME} counted nothing: {said}{fix}", file=sys.stderr)
        return 3
    program: set[str] | None = None
    why = ""
    if isinstance(payload, dict) and payload.get("totalCount"):
        program, why = program_files(exe)
    try:
        rows, notes = translate(payload, language, files, program, why)
    except (ValueError, TypeError, AttributeError) as exc:
        print(f"{NAME}.py: unparsable {NAME} output ({exc})", file=sys.stderr)
        return 3
    for row in rows:
        print(json.dumps(row))
    if notes:
        print("; ".join(notes), file=sys.stderr)
    return 0


def measures() -> None:
    print(f"{LANGUAGE}/{MEASURE}")


INSTALL_HINT = (
    "type-coverage: npm install -g type-coverage typescript, or npm install --save-dev type-coverage "
    f"and set {REPOSITORY_TOOLS}=1; the repository needs typescript in its node_modules "
    "(https://github.com/plantain-00/type-coverage)"
)


def main(argv: list[str]) -> int:
    return dispatch(
        NAME,
        argv,
        AdapterVerbs(
            probe=probe,
            measures=measures,
            install_hint=INSTALL_HINT,
            collect=collect,
        ),
    )


if __name__ == "__main__":
    require_python(f"{NAME}.py")
    sys.exit(main(sys.argv[1:]))
