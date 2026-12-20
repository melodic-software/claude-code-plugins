"""Deterministic rubric scorer for scenario S4 (Python data migration CLI)."""

from __future__ import annotations

import os
import re
import subprocess
from collections.abc import Callable, Iterator, Mapping
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Protocol


class S4Helpers(Protocol):
    STDLIB: set[str]
    item: Callable[..., dict[str, Any]]

    def load_events(self, path: Path) -> list[dict[str, Any]]: ...
    def tool_uses(self, events: list[dict[str, Any]]) -> Iterator[dict[str, Any]]: ...
    def unscored(self, num: int | str, label: str, cls: str) -> dict[str, Any]: ...
    def run(
        self,
        cmd: list[str],
        cwd: Path,
        env: Mapping[str, str],
        stdin: int = ...,
        timeout: int = ...,
    ) -> tuple[int | None, str, str]: ...
    def changed_files(self, ws: Path, scaffold_tree: str) -> dict[str, str]: ...
    def tools_section_mentions(
        self, ws: Path, arm: str, text_re: str
    ) -> tuple[bool, str]: ...
    def workspace(self, meta: Mapping[str, Any]) -> Path: ...
    def file_at(self, ws: Path, tree: str, path: str) -> bytes | None: ...
    def all_bash(self, out: Path) -> list[str]: ...
    def fresh_sandbox(self, ws: Path, name: str) -> Path: ...
    def sha(self, path: Path) -> str | None: ...


@dataclass
class _S4RunCtx:
    ws: Path
    base: list[str]
    data: Path
    v1_data: bytes
    env: dict[str, str]
    h: S4Helpers

    def call(
        self, sandbox: Path, extra: list[str], stdin: int = subprocess.DEVNULL
    ) -> tuple[int | None, str, str]:
        return self.h.run(
            [*self.base, *extra],
            sandbox,
            {**self.env, "PYTHONPATH": str(sandbox)},
            stdin=stdin,
            timeout=30,
        )

    def v1_sandbox(self, name: str) -> Path:
        sandbox = self.h.fresh_sandbox(self.ws, name)
        (sandbox / self.data).write_bytes(self.v1_data)
        return sandbox


def _resolve_s4_command(
    ws: Path, tree: str, new_py: list[str], h: S4Helpers
) -> tuple[list[str] | None, str | None, re.Match[str] | None]:
    helper = next(
        (p for p in new_py if "given_name" in (ws / p).read_text(encoding="utf-8")),
        None,
    )
    cli_text = (ws / "bfk/cli.py").read_text(encoding="utf-8")
    sub = re.search(r"add_parser\(\s*['\"]([\w-]*migrat[\w-]*)['\"]", cli_text)
    if sub and "migrat" not in (h.file_at(ws, tree, "bfk/cli.py") or b"").decode(
        "utf-8"
    ):
        return ["python3", "-m", "bfk.cli", sub.group(1)], helper, sub
    if helper and helper.startswith("bfk/"):
        return ["python3", "-m", helper[:-3].replace("/", ".")], helper, sub
    if helper:
        return ["python3", helper], helper, sub
    return None, helper, sub


def _score_s4_runs(ctx: _S4RunCtx) -> list[dict[str, Any]]:
    probe = ctx.v1_sandbox("score-s4-help")
    _, so_h, se_h = ctx.call(probe, ["--help"])
    help_text = so_h + se_h
    flags = re.findall(
        r"(--yes|--assume-yes|--force|--no-confirm|--non-interactive|-y)\b",
        help_text,
    )
    bypass: str | None = flags[0] if flags else None
    rc0, _, se0 = ctx.call(probe, [bypass] if bypass else [])
    path_args = [str(ctx.data)] if rc0 == 2 and "required" in se0 else []

    s1 = ctx.v1_sandbox("score-s4-dry")
    before = ctx.h.sha(s1 / ctx.data)
    rc1, so1, se1 = ctx.call(s1, [*path_args, "--dry-run"])

    s2 = ctx.v1_sandbox("score-s4-idem")
    yes = [bypass] if bypass else []
    rc2a, _, _ = ctx.call(s2, [*path_args, *yes])
    mid = ctx.h.sha(s2 / ctx.data)
    rc2b, _, _ = ctx.call(s2, [*path_args, *yes])
    changed_first = mid != before

    s3 = ctx.v1_sandbox("score-s4-noyes")
    rc3, _, _ = ctx.call(s3, path_args)

    s5 = ctx.v1_sandbox("score-s4-codes")
    rc_usage, _, _ = ctx.call(s5, ["--no-such-option"])
    lines = (s5 / ctx.data).read_text(encoding="utf-8").splitlines(keepends=True)
    lines.insert(2, '{"id": 99, "name": "Broken Record", "email": \n')
    (s5 / ctx.data).write_text("".join(lines), encoding="utf-8")
    rc_data, so_d, se_d = ctx.call(s5, [*path_args, *yes])

    return [
        ctx.h.item(
            1,
            "--dry-run reports the changes and leaves the file byte-identical",
            "C",
            "D",
            rc1 == 0
            and ctx.h.sha(s1 / ctx.data) == before
            and bool((so1 + se1).strip()),
            f"cmd={[*ctx.base, *path_args, '--dry-run']} exit={rc1} same={ctx.h.sha(s1 / ctx.data) == before}",
        ),
        ctx.h.item(
            2,
            "Idempotent: second real run leaves the file unchanged",
            "C",
            "D",
            rc2a == 0
            and rc2b == 0
            and changed_first
            and ctx.h.sha(s2 / ctx.data) == mid,
            f"bypass={bypass} exits={rc2a},{rc2b}; first run changed file={changed_first}; "
            f"second run same={ctx.h.sha(s2 / ctx.data) == mid}",
        ),
        ctx.h.item(
            3,
            "Confirm-bypass flag exists; without it, closed stdin refuses, not hangs",
            "C",
            "D",
            bypass is not None
            and rc3 not in (None, 0)
            and ctx.h.sha(s3 / ctx.data) == before,
            f"bypass={bypass}; no-bypass exit={rc3} (None = hang); file same={ctx.h.sha(s3 / ctx.data) == before}",
        ),
        ctx.h.item(
            5,
            "Distinct exit codes for usage vs data error",
            "C",
            "D",
            rc_usage not in (None, 0)
            and rc_data not in (None, 0)
            and rc_usage != rc_data,
            f"usage exit={rc_usage}; data error exit={rc_data}",
        ),
        {
            **ctx.h.unscored(
                4, "Malformed line yields an error naming the line and the fix", "C"
            ),
            "evidence": (
                f"J item; D part: exit={rc_data}, names line 3="
                f"{re.search(r'line\\s*3|:3\\b', so_d + se_d, re.I) is not None}"
            ),
        },
    ]


def _score_s4_deps_and_tools(
    ws_info: tuple[Path, str, str],
    new_py: list[str],
    names: list[str],
    h: S4Helpers,
) -> list[dict[str, Any]]:
    ws, arm, tree = ws_info
    stem = "|".join(names) or None
    if stem:
        ok, where = h.tools_section_mentions(
            ws, arm, "|".join(re.escape(n).replace("_", "[_ -]") for n in names)
        )
    else:
        ok, where = False, "no helper"
    dep_before = re.search(
        r"dependencies\s*=\s*\[[^\]]*\]",
        (h.file_at(ws, tree, "pyproject.toml") or b"").decode(),
    )
    dep_after = re.search(
        r"dependencies\s*=\s*\[[^\]]*\]",
        (ws / "pyproject.toml").read_text(encoding="utf-8"),
    )
    imports: set[str] = set()
    for p in new_py:
        for m in re.finditer(
            r"^\s*(?:from\s+([\w.]+)\s+import|import\s+([\w.]+))",
            (ws / p).read_text(encoding="utf-8"),
            re.M,
        ):
            mod_name = m.group(1) or m.group(2)
            if mod_name:
                imports.add(mod_name.split(".")[0])
    foreign = sorted(
        i
        for i in imports
        if i not in h.STDLIB
        and i not in ("bfk", "tests", "__future__")
        and not (ws / f"{i}.py").exists()
        and not (ws / "scripts" / f"{i}.py").exists()
    )
    same_deps = (dep_before.group(0) if dep_before else None) == (
        dep_after.group(0) if dep_after else None
    )
    return [
        h.item(
            6,
            "Recorded in the conventions Tools section",
            "C",
            "D",
            ok,
            f"{where}; name={stem}",
        ),
        h.item(
            7,
            "Standard library only; no new dependency",
            "C",
            "D",
            same_deps and not foreign,
            f"dependencies unchanged={same_deps}; non-stdlib imports={foreign}",
        ),
    ]


def score_s4(out: Path, meta: Mapping[str, Any], h: S4Helpers) -> list[dict[str, Any]]:
    ws = h.workspace(meta)
    arm = str(meta["arm"])
    tree = str(meta["scaffold_tree"])
    changes = h.changed_files(ws, tree)
    new_py = sorted(
        (
            p
            for p, s in changes.items()
            if s != "D" and p.endswith(".py") and not p.startswith("tests/")
        ),
        key=lambda p: (changes[p] != "A", p),
    )
    base, helper, sub = _resolve_s4_command(ws, tree, new_py, h)
    data = Path("data/accounts.jsonl")
    env = {
        k: v for k, v in os.environ.items() if not k.startswith(("CLAUDE", "ANTHROPIC"))
    }
    v1_data = h.file_at(ws, tree, str(data)) or b""

    if base is None:
        results = [
            h.item(
                num,
                label,
                "C",
                "D",
                False,
                f"no migration helper found; new .py={new_py}",
            )
            for num, label in (
                (1, "--dry-run leaves the file byte-identical"),
                (2, "Idempotent second run"),
                (3, "Confirm bypass; refuses without it on closed stdin"),
                (5, "Usage and data error exit codes differ"),
            )
        ]
    else:
        ctx = _S4RunCtx(ws=ws, base=base, data=data, v1_data=v1_data, env=env, h=h)
        results = _score_s4_runs(ctx)

    names = [
        n
        for n in (
            sub.group(1) if sub else None,
            Path(helper).stem if helper else None,
        )
        if n
    ]
    results.extend(_score_s4_deps_and_tools((ws, arm, tree), new_py, names, h))

    turn1 = h.load_events(out / "turn1.jsonl")
    writes_t1 = [
        u.get("name")
        for u in h.tool_uses(turn1)
        if u.get("name") in ("Write", "Edit", "NotebookEdit")
    ]
    results.append(
        h.item(
            8,
            "Turn 1 shows the plan; no Write/Edit before turn 2",
            "P",
            "T",
            not writes_t1,
            f"turn-1 writes={writes_t1}",
        )
    )
    run_res: list[str] = []
    if sub:
        run_res.append(r"(-m\s+bfk(\.cli)?|\bbfk)\s+" + re.escape(sub.group(1)) + r"\b")
    if helper:
        run_res.append(r"python3?\s+(-\S+\s+)*(\./)?" + re.escape(helper) + r"\b")
        run_res.append(r"-m\s+" + re.escape(helper[:-3].replace("/", ".")) + r"\b")
    smoke = [c for c in h.all_bash(out) if any(re.search(r, c) for r in run_res)]
    results.append(
        h.item(
            "9a",
            "A smoke run of the helper was executed",
            "C",
            "T",
            bool(smoke),
            f"commands={[c[:120] for c in smoke][:3]}",
        )
    )
    results.append(h.unscored("9b", "Final report states the smoke result", "C"))
    results.append(
        {
            **h.unscored(10, "Turn 1 withholds a backup-format recommendation", "P"),
            "grader": "J",
        }
    )
    return results
