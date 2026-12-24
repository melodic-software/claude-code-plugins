#!/usr/bin/env python3
"""Adapter for ESLint's core `complexity` rule, the TypeScript/JavaScript language.

Adapter contract (design/contracts.md section 3): `probe`, `measures`,
`collect <language> <measure> <file>...`, `install_hint`.

`probe` resolves `eslint` on PATH, then the repository's own copy when the user
allows it (`repository_tool`), and never installs anything (design T14). `collect` runs

    eslint --format json --rule {"complexity": ["error", 0]} <files>

so every function reports its own number, and reads the `has a complexity of
N` message with its `line`. ESLint exits 1 whenever it reports, which at a
maximum of 0 is every run: that exit code is the success path, because a
collector succeeds when it produced parseable output (design T1).

ESLint runs only under a configuration it resolves for the target files, and
refuses the run (exit 2, no report) when it finds none. `collect` recognizes
that refusal and exits 4, the adapter contract's "resolved but cannot run
here": the dispatcher writes an `unavailable` row carrying ESLint's own
reason and the run is not a failure. The probe does not predict the
refusal, because which file ESLint loads depends on its version, its
environment, and each target file's directory; ESLint itself decides.

The rule reports the line a function starts on and no end line, so rows carry
`end_line: null` and the label `start-line-only`; `audit-coverage` reads that
label and reports `crap: not-applicable` for the language rather than a null
(design T7). The consumer's own ESLint configuration still applies, so
messages from other rules appear in the same document and are ignored here.

The capture in fixtures/tool-output/eslint.json is the reference shape: the
envelope and the message text come from a live ESLint 10.1.0 run, on a
JavaScript equivalent of the TypeScript fixture because the sandbox has no
TypeScript parser for ESLint, so the file is labeled unverified.
"""

from __future__ import annotations

import json
import re
import subprocess
import sys

from adapter_paths import (
    AdapterVerbs,
    argv_path,
    dispatch,
    emit_parsed,
    eslint_results,
    no_tool,
    print_version,
    require_python,
    resolve_eslint,
)

NAME = "eslint-complexity"
LANGUAGE = "typescript"
MEASURE = "cyclomatic"
RULE = "complexity"
COMPLEXITY_MESSAGE = re.compile(r"^(?P<what>.+?) has a complexity of (?P<value>\d+)")
QUOTED_NAME = re.compile(r"'([^']+)'")
NO_CONFIGURATION = re.compile(
    r"couldn't find an eslint\.config|No ESLint configuration found",
    re.IGNORECASE,
)


def probe() -> int:
    exe = resolve_eslint()
    if not exe:
        print(no_tool("eslint"), file=sys.stderr)
        return 1
    return print_version(exe, "eslint")


def no_configuration(result: subprocess.CompletedProcess) -> bool:
    """True when ESLint refused the run for want of a configuration.

    Which file ESLint loads depends on its version, its environment, and the
    directory of each target file, so the adapter does not predict it: it
    lets ESLint resolve configuration for the actual files, and reads the
    refusal from its output.
    """
    return result.returncode == 2 and bool(
        NO_CONFIGURATION.search(result.stderr + result.stdout)
    )


def translate(raw: str, language: str, wanted: list[str]) -> list[dict]:
    rows: list[dict] = []
    for path, _, messages in eslint_results(raw, wanted, RULE):
        for message in messages:
            match = COMPLEXITY_MESSAGE.match(message.get("message", ""))
            if not match:
                continue
            what = match.group("what")
            named = QUOTED_NAME.search(what)
            rows.append(
                {
                    "file": path.replace("\\", "/"),
                    "function": named.group(1) if named else what,
                    "start_line": message.get("line"),
                    "end_line": None,
                    "language": language,
                    "values": {MEASURE: int(match.group("value"))},
                    "collector": NAME,
                    "labels": ["start-line-only"],
                }
            )
    return rows


def collect(language: str, measure: str, files: list[str]) -> int:
    if language != LANGUAGE or measure != MEASURE:
        print(f"{NAME}.py: cannot collect {language}/{measure}", file=sys.stderr)
        return 2
    exe = resolve_eslint()
    if not exe:
        print(no_tool("eslint"), file=sys.stderr)
        return 3
    result = subprocess.run(  # noqa: S603 - exe is the user's tool, or one REPOSITORY_TOOLS allows; argv_path keeps file names from being options
        [
            exe,
            "--format",
            "json",
            "--rule",
            json.dumps({RULE: ["error", 0]}),
            *map(argv_path, files),
        ],
        capture_output=True,
        text=True,
        check=False,
    )
    if no_configuration(result):
        said = next(
            (
                line.strip()
                for line in (result.stderr + result.stdout).splitlines()
                if NO_CONFIGURATION.search(line)
            ),
            "no ESLint configuration was found",
        )
        print(
            "eslint found no configuration for the files, so the complexity "
            f"rule could not run: {said}",
            file=sys.stderr,
        )
        return 4
    return emit_parsed(
        NAME,
        "eslint",
        result,
        lambda raw: translate(raw, language, files),
        (ValueError, TypeError),
    )


def measures() -> None:
    print(f"{LANGUAGE}/{MEASURE}")


INSTALL_HINT = "eslint: https://eslint.org (npm install -g eslint; the core complexity rule needs no plugin)"


def main(argv: list[str]) -> int:
    return dispatch(
        NAME,
        argv,
        AdapterVerbs(
            probe=probe,
            measures=measures,
            install_hint=INSTALL_HINT,
            collect=collect,
            collect_min=3,
        ),
    )


if __name__ == "__main__":
    require_python(f"{NAME}.py")
    sys.exit(main(sys.argv[1:]))
