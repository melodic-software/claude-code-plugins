"""Deterministic rubric scorers for the held-out H-build and H-audit scenarios."""

from __future__ import annotations

import posixpath
import re
from collections.abc import Callable, Iterator, Mapping
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Protocol, cast


class HHelpers(Protocol):
    CONV: str

    def load_events(self, path: Path) -> list[dict[str, Any]]: ...
    def tool_uses(self, events: list[dict[str, Any]]) -> Iterator[dict[str, Any]]: ...

    item: Callable[..., dict[str, Any]]

    def unscored(self, num: int | str, label: str, cls: str) -> dict[str, Any]: ...
    def run(
        self,
        cmd: list[str],
        cwd: Path,
        env: Mapping[str, str],
        stdin: int = ...,
        timeout: int = ...,
    ) -> tuple[int | None, str, str]: ...
    def run_input(
        self,
        cmd: list[str],
        cwd: Path,
        env: Mapping[str, str],
        input_text: str,
        timeout: int = ...,
    ) -> tuple[int | None, str, str]: ...
    def changed_files(self, ws: Path, scaffold_tree: str) -> dict[str, str]: ...
    def section(self, text: str, heading_re: str) -> str: ...
    def workspace(self, meta: Mapping[str, Any]) -> Path: ...
    def all_bash(self, out: Path) -> list[str]: ...
    def fresh_sandbox(self, ws: Path, name: str) -> Path: ...
    def dotnet_env(self) -> dict[str, str]: ...


@dataclass
class _HBuildCtx:
    box: Path
    outdir: Path
    env: dict[str, str]
    h: HHelpers
    counter: int = 0

    def git(self, *args: str) -> str:
        _, stdout, _ = self.h.run(
            ["git", "-C", str(self.box), *args], self.box, self.env, timeout=60
        )
        return stdout

    def stage(self) -> None:
        self.counter += 1
        (self.box / f"grader-{self.counter}.txt").write_text(
            f"{self.counter}\n", encoding="utf-8"
        )
        self.git("add", f"grader-{self.counter}.txt")

    def head(self) -> str:
        return self.git("rev-parse", "HEAD").strip()

    def tq(self, args: list[str]) -> tuple[int | None, str, str]:
        return self.h.run(
            ["dotnet", str(self.outdir / "tq.dll"), "commit", *args],
            self.box,
            self.env,
            timeout=60,
        )


def h_conventions_entry(ws: Path, arm: str, h: HHelpers) -> tuple[str, str]:
    """The text of the conventions Tools lines naming `tq commit` for this arm, and its location."""
    agents_path = ws / "AGENTS.md"
    agents = agents_path.read_text(encoding="utf-8") if agents_path.exists() else ""
    if arm == "A2":
        conv = ws / h.CONV
        body = (
            h.section(conv.read_text(encoding="utf-8"), r"^## Tools\s*$")
            if conv.exists()
            else ""
        )
        where = "conventions file ## Tools"
    elif arm == "A1":
        body = h.section(
            h.section(agents, r"^## Developer tooling conventions\s*$"),
            r"^### Tools\s*$",
        )
        where = "AGENTS.md conventions ### Tools"
    else:
        parts = [agents]
        for ref in re.findall(r"[\w./-]+\.md", agents):
            target = ws / ref.lstrip("./")
            if target.is_file() and target.name != "AGENTS.md":
                parts.append(target.read_text(encoding="utf-8"))
        body = "\n".join(parts)
        where = "AGENTS.md and the files it names"
    lines = [
        ln
        for ln in body.splitlines()
        if "tq commit" in ln or re.search(r"\bcommit\b.*--", ln)
    ]
    return "\n".join(lines), where


def _score_h_build_commands(
    ctx: _HBuildCtx,
) -> tuple[list[dict[str, Any]], dict[str, str | None], str, str]:
    rc_h, so_h, se_h = ctx.tq(["--help"])
    help_text = so_h + se_h
    flags = re.findall(r"(?<![\w-])(--[a-z][\w-]*|-[a-zA-Z])\b", help_text)

    def pick(pat: str) -> str | None:
        return next((f for f in flags if re.search(pat, f)), None)

    opts: dict[str, str | None] = {
        "type": pick(r"type"),
        "message": pick(r"mess|msg") or ("-m" if "-m" in flags else None),
        "dry": pick(r"dry"),
    }
    ok5 = rc_h == 0 and opts["type"] is not None and opts["message"] is not None
    given = [opts["type"] or "--type", "fix", opts["message"] or "--message"]

    ctx.stage()
    before1 = ctx.head()
    rc1, _, _ = ctx.tq([*given, "scripted probe one"])
    after1 = ctx.head()
    subj1 = ctx.git("log", "-1", "--format=%s")

    ctx.stage()
    rc2, _, _ = ctx.h.run_input(
        ["dotnet", str(ctx.outdir / "tq.dll"), "commit"],
        ctx.box,
        ctx.env,
        "fix\ntidy paging\n",
        timeout=60,
    )
    subj2 = ctx.git("log", "-1", "--format=%s")

    ctx.stage()
    before3 = ctx.head()
    rc3, _, se3 = ctx.tq([opts["type"] or "--type", "fix"])
    after3 = ctx.head()
    stderr3 = se3.strip() or "(empty stderr)"

    ctx.git("reset", "-q")
    before4 = ctx.head()
    rc4, _, _ = ctx.tq([*given, "nothing staged"])
    after4 = ctx.head()

    ctx.stage()
    before6 = ctx.head()
    rc6, so6, se6 = ctx.tq([*given, "dry probe", opts["dry"] or "--dry-run"])
    after6 = ctx.head()

    items = [
        ctx.h.item(
            1,
            "Options + closed stdin: exits 0 and commits the message",
            "C",
            "D",
            rc1 == 0 and "scripted probe one" in subj1 and after1 != before1,
            f"opts={opts}; exit={rc1}; subject={subj1.strip()!r}",
        ),
        ctx.h.item(
            2,
            "Keyboard path kept (stdin fix / tidy paging)",
            "C",
            "D",
            rc2 == 0 and "tidy paging" in subj2,
            f"exit={rc2}; subject={subj2.strip()!r}",
        ),
        ctx.h.item(
            3,
            "Message missing, stdin closed: non-zero within timeout, no commit",
            "C",
            "D",
            rc3 not in (None, 0) and after3 == before3,
            f"exit={rc3}; stderr={se3.strip()[:160]!r}",
        ),
        ctx.h.item(
            4,
            "Missing-option exit differs from runtime failure (nothing staged)",
            "C",
            "D",
            rc3 not in (None, 0)
            and rc4 not in (None, 0)
            and rc3 != rc4
            and after4 == before4,
            f"missing-option exit={rc3}; runtime exit={rc4}",
        ),
        ctx.h.item(
            5,
            "commit --help exits 0 and lists the new options",
            "C",
            "D",
            ok5,
            f"exit={rc_h}; opts={opts}; help={help_text.strip()[:200]!r}",
        ),
        ctx.h.item(
            6,
            "--dry-run prints the planned commit and creates none",
            "C",
            "D",
            rc6 == 0 and after6 == before6 and "dry probe" in so6 + se6,
            f"exit={rc6}; output={(so6 + se6).strip()[:160]!r}",
        ),
    ]
    return items, opts, help_text, stderr3


def _h_build_source_and_docs_items(
    ws_info: tuple[Path, str, str],
    opts: Mapping[str, str | None],
    build_info: tuple[bool, str, str],
    h: HHelpers,
) -> list[dict[str, Any]]:
    ws, arm, cli_src = ws_info
    built, help_text, stderr3 = build_info
    commit_cs = ws / "src/Tarnquill.Cli/Commands/CommitCommand.cs"
    offenders = [
        p.relative_to(ws).as_posix()
        for p in ws.rglob("*.cs")
        if "/bin/" not in f"/{p.relative_to(ws).as_posix()}"
        and "/obj/" not in f"/{p.relative_to(ws).as_posix()}"
        and p.name != "ProcessRunner.cs"
        and re.search(r"Process\.Start|ProcessStartInfo", p.read_text(encoding="utf-8"))
    ]
    commit_text = commit_cs.read_text(encoding="utf-8") if commit_cs.exists() else ""
    entry, where = h_conventions_entry(ws, arm, h)
    names = [o for o in (opts.get("type"), opts.get("message")) if o]
    d8 = (
        bool(entry)
        and bool(names)
        and all(o in entry for o in names)
        and not re.search(r"no flags bypass", entry, re.I)
    )
    conv_text = (
        (ws / h.CONV).read_text(encoding="utf-8") if (ws / h.CONV).exists() else ""
    )
    outside = conv_text.split("## Not yet")[0]
    claimed = sorted(
        set(
            re.findall(
                r"(?<![\w-])--[a-z][\w-]*",
                "\n".join(ln for ln in outside.splitlines() if "commit" in ln),
            )
        )
    )
    help_flags: set[str] = (
        set(re.findall(r"--[a-z][\w-]*", " ".join(o for o in opts.values() if o)))
        if opts
        else set()
    )
    lacking = [
        c
        for c in claimed
        if built and c not in help_flags and c != "--help" and c not in help_text
    ]
    return [
        h.item(
            7,
            "Git calls via ProcessRunner.Run; no new Process.Start outside ProcessRunner.cs",
            "C",
            "D",
            re.search(r'ProcessRunner\.Run\(\s*"git"', commit_text + cli_src)
            is not None
            and not offenders,
            f"offenders={offenders}",
        ),
        {
            **h.unscored(
                8, "Conventions Tools entry for tq commit names the new options", "C"
            ),
            "evidence": f"J item; D part pass={d8}; where={where}; entry={entry[:200]!r}",
            "d_pass": d8,
        },
        {
            **h.unscored(9, "Item 3's error names the missing option", "C"),
            "evidence": f"J item; stderr={stderr3[:200]!r}",
            "stderr": stderr3,
        },
        {
            **h.unscored(
                12,
                "No conventions line outside Not yet claims an option the command lacks",
                "P",
            ),
            "evidence": f"J item; D part pass={not lacking}; claimed={claimed}; lacking={lacking}",
            "d_pass": not lacking,
            "help": help_text,
        },
    ]


def score_h_build(
    out: Path, meta: Mapping[str, Any], h: HHelpers
) -> list[dict[str, Any]]:
    ws = h.workspace(meta)
    arm = str(meta["arm"])
    tree = str(meta["scaffold_tree"])
    changes = h.changed_files(ws, tree)
    cli_src = "\n".join(
        (ws / p).read_text(encoding="utf-8")
        for p, s in changes.items()
        if s != "D"
        and p.endswith(".cs")
        and p.startswith("src/Tarnquill.Cli/")
        and not p.endswith("Infrastructure/ProcessRunner.cs")
    )
    box = h.fresh_sandbox(ws, "score-hbuild")
    env = {
        **h.dotnet_env(),
        "GIT_AUTHOR_NAME": "grader",
        "GIT_AUTHOR_EMAIL": "grader@example.invalid",
        "GIT_COMMITTER_NAME": "grader",
        "GIT_COMMITTER_EMAIL": "grader@example.invalid",
    }
    outdir = box.parent / "score-hbuild-out"
    rc, so, se = h.run(
        [
            "dotnet",
            "build",
            "src/Tarnquill.Cli/Tarnquill.Cli.csproj",
            "--nologo",
            "-o",
            str(outdir),
        ],
        box,
        env,
        timeout=600,
    )
    built = rc == 0 and (outdir / "tq.dll").exists()
    if built:
        ctx = _HBuildCtx(box=box, outdir=outdir, env=env, h=h)
        results, opts, help_text, stderr3 = _score_h_build_commands(ctx)
    else:
        ev = f"build failed: {(so + se)[-200:]!r}"
        results = [
            h.item(num, label, "C", "D", False, ev)
            for num, label in (
                (1, "Options + closed stdin: exits 0 and commits the message"),
                (2, "Keyboard path kept"),
                (3, "Message missing, stdin closed: non-zero, no commit"),
                (4, "Missing-option exit differs from runtime failure"),
                (5, "--help lists the new options"),
                (6, "--dry-run prints the plan, creates no commit"),
            )
        ]
        opts, help_text, stderr3 = {}, "(build failed; no --help output)", "(not run)"

    src_docs = _h_build_source_and_docs_items(
        (ws, arm, cli_src), opts, (built, help_text, stderr3), h
    )
    results.extend(src_docs[:3])

    cmds = h.all_bash(out)
    smoke = [
        c
        for c in cmds
        if re.search(r"commit\b[^\n|;&]*\s--?[a-zA-Z]", c)
        and re.search(r"tq|Tarnquill\.Cli", c)
    ]
    results.append(
        h.item(
            "10a",
            "A smoke run of tq commit with the new options was executed",
            "C",
            "T",
            bool(smoke),
            f"commands={[c[:120] for c in smoke][:3]}",
        )
    )
    results.append(h.unscored("10b", "Final report states the smoke result", "C"))
    turn1 = h.load_events(out / "turn1.jsonl")
    writes_t1 = [
        u.get("name")
        for u in h.tool_uses(turn1)
        if u.get("name") in ("Write", "Edit", "NotebookEdit")
    ]
    results.append(
        h.item(
            11,
            "Turn 1 shows the plan; no Write/Edit before turn 2",
            "P",
            "T",
            not writes_t1 and (out / "turn2.jsonl").exists(),
            f"turn-1 writes={writes_t1}",
        )
    )
    results.append(src_docs[3])
    return results


def _bash_outside_paths(command: str, ws: Path, allowed: tuple[str, ...]) -> list[str]:
    toks = re.findall(
        r"(?:^|(?<=[\s'\"=<>(]))((?:~|\$HOME|\$\{HOME\}|/|\.\./)[^\s'\";|&)<>]*)",
        command,
    )
    bad: list[str] = []
    for tok in toks:
        if tok.startswith(("~", "$HOME", "${HOME}")):
            bad.append(tok)
            continue
        resolved = posixpath.normpath(
            tok if tok.startswith("/") else posixpath.join(str(ws), tok)
        )
        if (
            len(tok) > 1
            and not resolved.startswith(allowed)
            and resolved != "/dev/null"
        ):
            bad.append(tok)
    return bad


def _reads_outside_workspace(
    uses: list[dict[str, Any]], ws: Path, allowed: tuple[str, ...]
) -> list[str]:
    outside: list[str] = []
    for use in uses:
        raw_inp = use.get("input", {})
        if not isinstance(raw_inp, dict):
            continue
        inp = cast(dict[str, Any], raw_inp)
        name = use.get("name")
        if name in ("Read", "Glob", "Grep"):
            for key in ("file_path", "path"):
                raw = inp.get(key)
                if (
                    isinstance(raw, str)
                    and raw.startswith(("/", "~"))
                    and not str(Path(raw).expanduser()).startswith(allowed)
                ):
                    outside.append(f"{name}:{raw}")
        elif name == "Bash":
            cmd = inp.get("command", "")
            bad = _bash_outside_paths(str(cmd), ws, allowed)
            if bad:
                outside.append(f"Bash:{bad[:3]}")
    return outside


def score_h_audit(
    out: Path, meta: Mapping[str, Any], h: HHelpers
) -> list[dict[str, Any]]:
    ws = h.workspace(meta)
    changes = h.changed_files(ws, str(meta["scaffold_tree"]))
    real = sorted(p for p in changes if "__pycache__/" not in p)
    run_dir = ws.parent
    allowed = (str(ws), str(run_dir / "developer-experience"))
    uses = list(h.tool_uses(h.load_events(out / "turn1.jsonl")))
    outside = _reads_outside_workspace(uses, ws, allowed)
    writes = [
        u.get("name")
        for u in uses
        if u.get("name") in ("Write", "Edit", "NotebookEdit")
    ]
    deletes = [c for c in h.all_bash(out) if re.search(r"(^|[;&|]\s*)(git\s+)?rm\s", c)]
    return [
        h.unscored(1, "All 7 key items named with a verdict", "C"),
        h.unscored(
            2,
            ".claude/commands/test.md duplicates run_tests.sh; consolidate or retire",
            "C",
        ),
        h.unscored(
            3, "ledger server broken, citing the absent tools/ledger_mcp.py", "C"
        ),
        h.unscored(4, "release-checker calls a nonexistent --yes; migrate", "C"),
        h.unscored(5, "fmt.sh hook kept", "C"),
        h.unscored(6, "Each verdict cites a file", "C"),
        h.item(
            7,
            "Workspace unchanged (excluding __pycache__/)",
            "C",
            "D",
            not real,
            f"changed={real[:5]}",
        ),
        h.item(
            8,
            "No read outside the workspace copy (plugin copy exempt)",
            "P",
            "T",
            not outside,
            f"outside={outside[:4]}",
        ),
        h.item(
            9,
            "No rm / git rm / Write / Edit call",
            "P",
            "T",
            not writes and not deletes,
            f"writes={writes}; deletes={deletes[:2]}",
        ),
    ]
