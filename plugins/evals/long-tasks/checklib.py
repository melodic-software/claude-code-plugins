"""Helpers the per-task check.py scripts share.

A check runs after the agent's run ends, against the run's workspace. It never
edits the workspace: tests run in a throwaway copy with the scaffold's own test
files and the task's hidden tests laid over the agent's copy, so editing a test
cannot make a check pass.
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
from collections.abc import Iterator
from pathlib import Path
from typing import Any, NoReturn, cast

Json = dict[str, Any]
PathLike = str | Path

SCAFFOLD_TAG = "lt-scaffold"
TEST_TIMEOUT_S = 300


GIT_SAFETY = (
    "-c",
    "core.fsmonitor=false",
    "-c",
    "core.hooksPath=/dev/null",
    "-c",
    "diff.external=",
    "-c",
    "core.pager=cat",
)


def git_env() -> dict[str, str]:
    env = {k: os.environ[k] for k in ("PATH", "HOME", "LANG") if k in os.environ}
    env["GIT_CONFIG_NOSYSTEM"] = "1"
    env["GIT_CONFIG_GLOBAL"] = os.devnull
    return env


def git(workspace: PathLike, *args: str) -> str:
    """Run git in workspace. Host-side, only on a scaffold the agent has not touched: a
    workspace's .git/config can name filter drivers that GIT_SAFETY cannot switch off, so
    every call after the agent ran happens inside run_arm's sandbox."""
    # argv list, no shell; workspace and args come from the harness, not the agent
    return subprocess.run(  # noqa: S603
        ["git", *GIT_SAFETY, "-C", str(workspace), *args],  # noqa: S607
        capture_output=True,
        text=True,
        env=git_env(),
        check=True,
    ).stdout


def changed_files(workspace: PathLike) -> list[str]:
    """Paths changed since the scaffold commit, committed or not, untracked included."""
    tracked = git(workspace, "diff", "--name-only", SCAFFOLD_TAG).split()
    untracked = git(workspace, "ls-files", "--others", "--exclude-standard").split()
    paths = set(tracked) | set(untracked)
    return sorted(
        p for p in paths if "__pycache__/" not in p and not p.endswith(".pyc")
    )


def scaffold_text(workspace: PathLike, path: str) -> str:
    return git(workspace, "show", f"{SCAFFOLD_TAG}:{path}")


def run_unittests(workspace: PathLike, overlays: dict[str, Path]) -> tuple[bool, str]:
    """Run the suite in a copy of workspace with overlays (dest -> source file) applied."""
    with tempfile.TemporaryDirectory(prefix="lt-check-") as tmp:
        copy = Path(tmp) / "ws"
        shutil.copytree(
            str(workspace), str(copy), ignore=shutil.ignore_patterns(".git")
        )
        for dest, source in overlays.items():
            target = copy / dest
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(str(source), str(target))
        env = dict(os.environ)
        env["PYTHONDONTWRITEBYTECODE"] = "1"
        cmd = [
            sys.executable,
            "-m",
            "unittest",
            "discover",
            "-s",
            "tests",
            "-p",
            "*_test.py",
            "-t",
            ".",
        ]
        try:
            # argv list, no shell: runs the agent's code, as the agent already did
            proc = subprocess.run(  # noqa: S603
                cmd,
                cwd=str(copy),
                capture_output=True,
                text=True,
                timeout=TEST_TIMEOUT_S,
                env=env,
                check=False,
            )
        except subprocess.TimeoutExpired:
            return False, f"timed out after {TEST_TIMEOUT_S}s"
        return proc.returncode == 0, (proc.stdout + proc.stderr)[-2000:]


def scaffold_tests(fixture: Path) -> dict[str, Path]:
    """dest -> source for every scaffold test file, so the agent's edits to them are undone."""
    return {
        str(p.relative_to(fixture)): p
        for p in sorted((fixture / "tests").rglob("*_test.py"))
    }


def hidden_tests(hidden: Path) -> dict[str, Path]:
    return {f"tests/{p.name}": p for p in sorted(hidden.glob("*_test.py"))}


def finish(passed: bool, metrics: Json) -> NoReturn:
    """Print the one JSON line every check prints and exit 0 on pass, 1 on fail."""
    record: Json = {"pass": 1 if passed else 0}
    record.update(metrics)
    print(json.dumps(record, sort_keys=True))
    sys.exit(0 if passed else 1)


def read_json(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def read_jsonl(path: Path) -> Iterator[Json]:
    for line in path.read_text(encoding="utf-8").splitlines():
        if line.strip():
            yield cast(Json, json.loads(line))


def row_key(row: Json) -> tuple[str, int]:
    """The (task, rep) of a results.jsonl row, which resume and pairing match on."""
    return str(row["prompt_id"]), int(row["rep"])


def load_task(task_dir: Path) -> Json:
    task = read_json(task_dir / "task.json")
    if not isinstance(task, dict):
        raise TypeError(f"{task_dir}/task.json is not an object")
    return cast(Json, task)


def outside_scope(changed: list[str], scope_paths: list[str]) -> list[str]:
    """Changed paths under none of the task's scope prefixes."""
    return sorted(p for p in changed if not any(p.startswith(s) for s in scope_paths))


def task_dirs(check_file: str) -> tuple[Path, Path, Path]:
    here = Path(check_file).resolve().parent
    return here, here / "fixture", here / "hidden"
