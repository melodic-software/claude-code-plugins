"""Local full-history clone lookup, test-leg suite log parsing, and affected suite planning."""

from __future__ import annotations

import importlib
import json
import os
import sys
import tempfile
from pathlib import Path
from types import ModuleType

from babysit_postmerge_constants import (
    _BASH_ADVISORY,
    _BASH_FAIL,
    _BASH_NO_RESULT,
    _BASH_NONCE,
    _BASH_PASS,
    _BASH_START,
    _FULL_SHA,
    _LOG_STAMP,
    _PYTEST_CALL,
    _PYTEST_EXIT,
    _SUITE_RE,
    PLAN_SCRIPT,
    PLAN_TIMEOUT_SECONDS,
    SELECTOR_PATHS,
)
from babysit_util import CommandOptions, json_array, json_object


def _pm() -> ModuleType:
    return sys.modules.get("babysit_postmerge") or importlib.import_module(
        "babysit_postmerge"
    )


def _full_history_clones() -> list[Path]:
    policy = _pm().policy
    roots: list[Path] = []
    for checkout in policy._history_checkouts():
        top = policy._git(checkout, "rev-parse", "--show-toplevel")
        if not top or not top.strip():
            continue
        root = Path(top.strip())
        if root not in roots and (
            policy._git(root, "rev-parse", "--is-shallow-repository") == "false\n"
        ):
            roots.append(root)
    return roots


def _bash_suite_failures(lines: list[str]) -> set[str] | None:
    started: set[str] = set()
    passed: set[str] = set()
    failed: set[str] = set()
    advisory: set[str] = set()
    nonce: str | None = None
    for line in lines:
        if line.startswith("DISCRIMINATING SKIP"):
            return None
        if not started and nonce is None and (m := _BASH_NONCE.fullmatch(line)):
            nonce = m[1]
        elif m := _BASH_START.fullmatch(line):
            started.add(m[1])
        elif m := _BASH_PASS.fullmatch(line):
            passed.add(m[1])
        elif m := _BASH_FAIL.fullmatch(line):
            failed.add(m[1])
        elif m := _BASH_NO_RESULT.fullmatch(line):
            failed.add(m[1])
            started.add(m[1])
        elif (m := _BASH_ADVISORY.match(line)) and m[2] == nonce:
            advisory.add(m[1])
    if started - passed - failed:
        return None
    return (failed & started) - advisory


def _python_suite_failures(lines: list[str]) -> set[str] | None:
    nonces = [m[1] for line in lines if (m := _BASH_NONCE.fullmatch(line))]
    if len(nonces) != 1:
        return None
    called: set[str] = set()
    exits: dict[str, str] = {}
    for line in lines:
        if (m := _PYTEST_CALL.fullmatch(line)) and m[2] == nonces[0]:
            called.add(m[1])
        elif (m := _PYTEST_EXIT.fullmatch(line)) and m[3] == nonces[0]:
            exits[m[2]] = m[1]
    if called != set(exits):
        return None
    return {suite for suite, code in exits.items() if code != "0"}


def suite_failures(log: str, kind: str) -> frozenset[str] | None:
    """The suites a test leg's log shows failing, or None when the log cannot
    name every one: a suite with no result, a discriminating skip (which
    fails the leg with no suite failed), or no failing suite at all.
    `kind` is "bash" (scripts/run-plugin-tests.sh) or "python" (the test-python
    leg's step in pr-require-checks.yml, whose nonce must appear exactly once:
    a second line means a suite printed one, and a log with none is unframed)."""
    lines = [_LOG_STAMP.sub("", line.rstrip("\r")) for line in log.split("\n")]
    failed = (
        _bash_suite_failures(lines) if kind == "bash" else _python_suite_failures(lines)
    )
    if not failed or not all(_SUITE_RE.fullmatch(f) for f in failed):
        return None
    return frozenset(failed)


def _clone_with_commits(base_sha: str, head_sha: str) -> Path | None:
    policy = _pm().policy
    return next(
        (
            r
            for r in policy._clones_holding(head_sha)
            if policy._git(r, "cat-file", "-e", f"{base_sha}^{{commit}}") is not None
        ),
        None,
    )


def _parse_plan_output(stdout: str, changed: list[str]) -> frozenset[str] | None:
    suites: set[str] = set()
    for line in stdout.splitlines():
        key, _, value = line.partition("=")
        if key in ("bash_plan", "python_plan"):
            try:
                legs = json_object(json.loads(value))
            except ValueError:
                return None
            suites |= {str(x) for leg in legs.values() for x in json_array(leg)}
    return frozenset(suites | set(changed)) if suites else None


def _run_plan_in_worktree(tree: Path, changed: list[str]) -> frozenset[str] | None:
    if not (tree / PLAN_SCRIPT).is_file():
        return None
    unset = [
        arg
        for key in sorted(os.environ)
        if "TOKEN" in key.upper()
        for arg in ("-u", key)
    ]
    try:
        proc = _pm().run_command(
            ["env", *unset, "bash", PLAN_SCRIPT, "--", *changed],
            CommandOptions(
                allowed_executables=("env",),
                check=False,
                cwd=tree,
                timeout_seconds=PLAN_TIMEOUT_SECONDS,
            ),
        )
    except (RuntimeError, ValueError, OSError):
        return None
    if proc.returncode != 0:
        return None
    return _parse_plan_output(proc.stdout, changed)


def affected_suites(base_sha: str, head_sha: str) -> frozenset[str] | None:
    """The suites the PR runs' selector picks for the paths `base_sha..
    head_sha` changed: every suite of `PLAN_SCRIPT`'s bash and Python plans.
    The plan is the green commit's (`base_sha`) code, run in a temporary
    worktree of it, so no merge in the window can narrow its own set, and
    with no token in its environment; each changed path joins too, so a
    suite the window added counts. None (unknown, so the run demotes)
    when no local full-history clone holds both commits, the window changes
    the selector (`SELECTOR_PATHS`) or nothing, the green tree has no plan
    script, or the plan fails or picks no suite."""
    if not (_FULL_SHA.fullmatch(base_sha) and _FULL_SHA.fullmatch(head_sha)):
        return None
    root = _clone_with_commits(base_sha, head_sha)
    if root is None:
        return None
    policy = _pm().policy
    diff = policy._git(
        root, "diff", "--name-only", "-z", "--no-renames", base_sha, head_sha
    )
    changed = [path for path in (diff or "").split("\0") if path]
    if not changed or any(path.startswith(SELECTOR_PATHS) for path in changed):
        return None
    with tempfile.TemporaryDirectory(prefix="postmerge-affected-") as tmp:
        tree = Path(tmp) / "tree"
        if (
            policy._git(root, "worktree", "add", "--detach", str(tree), base_sha)
            is None
        ):
            return None
        try:
            return _run_plan_in_worktree(tree, changed)
        finally:
            policy._git(root, "worktree", "remove", "--force", str(tree))


__all__ = [
    "_full_history_clones",
    "affected_suites",
    "suite_failures",
]
