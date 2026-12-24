from __future__ import annotations

import json
import os
import stat
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any, NamedTuple

COLLECTORS = Path(__file__).resolve().parents[1]
TOOL_OUTPUT = COLLECTORS.parent / "fixtures" / "tool-output"
REPO_ROOT = COLLECTORS.parents[3]
SOURCES = "plugins/code-metrics/scripts/fixtures/sources"


def version_gate(version_line: str) -> str:
    return (
        'if [[ "${1:-}" == "--version" ]]; then '
        f"printf '%s\\n' \"{version_line}\"; exit 0; fi\n"
    )


def dash_version_gate(version_line: str) -> str:
    return (
        'case "${1:-}" in -version | --version) '
        f"printf '%s\\n' \"{version_line}\"; exit 0 ;; esac\n"
    )


def write_stub(path: Path, body: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("#!/usr/bin/env bash\n" + body, encoding="utf-8")
    path.chmod(path.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)


class RunEnv(NamedTuple):
    path_prefix: Path | None = None
    env_extra: dict[str, str] | None = None
    cwd: Path | str | None = None
    real_path: bool = False


def run_adapter(
    script: Path,
    slug: str,
    *args: str,
    env_opts: RunEnv | None = None,
) -> subprocess.CompletedProcess[str]:
    opts = env_opts or RunEnv()
    env = dict(os.environ)
    if opts.path_prefix is not None:
        env["PATH"] = f"{opts.path_prefix}{os.pathsep}{env.get('PATH', '')}"
    elif not opts.real_path:
        env["PATH"] = str(
            Path(tempfile.gettempdir()) / f"definitely-empty-path-for-{slug}-tests"
        )
    env.update(opts.env_extra or {})
    return subprocess.run(  # noqa: S603  # false-positive: no shell, sys.executable runs a script of this plugin
        [sys.executable, str(script), *args],
        capture_output=True,
        text=True,
        env=env,
        cwd=str(opts.cwd if opts.cwd is not None else REPO_ROOT),
        check=False,
    )


def rows_of(result: subprocess.CompletedProcess[str]) -> list[dict[str, Any]]:
    return [json.loads(line) for line in result.stdout.splitlines()]
