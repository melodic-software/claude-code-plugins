from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

PARSERS = Path(__file__).resolve().parent
FIXTURES = PARSERS.parent / "fixtures" / "coverage"


def run_parser(
    script: Path, *args: str, env: dict[str, str] | None = None
) -> subprocess.CompletedProcess[str]:
    return subprocess.run(  # noqa: S603  # false-positive: no shell, and only this file names the program, https://docs.astral.sh/ruff/rules/subprocess-without-shell-equals-true/
        [sys.executable, str(script), *args],
        capture_output=True,
        text=True,
        check=False,
        env=env,
    )


def parsed_output(script: Path, *args: str, env: dict[str, str] | None = None) -> dict:
    result = run_parser(script, *args, env=env)
    if result.returncode != 0:
        raise AssertionError(result.stderr)
    return json.loads(result.stdout)


def write(tmp: str, name: str, body: str) -> str:
    path = Path(tmp) / name
    path.write_text(body, encoding="utf-8")
    return str(path)
