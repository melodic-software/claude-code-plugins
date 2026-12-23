#!/usr/bin/env python3
"""Score the deterministic (D) and transcript (T) rubric items of one eval run.

Usage: python3 -I score-deterministic.py RESULT_DIR [--help]

RESULT_DIR is .work/devx/evals/results/<scenario>/<arm>/<model>/run-<n>/, written by
run-cell.sh. Supported scenarios: S1, S3-S7, T1, T3 (all arms; A2 adds the plugin-arm P
items), T2, T4, N1, S2, Q-build, Q-audit, NM-explain, NM-script (plugin arm), H-build,
H-audit (held out) and the sentinel runs. score.json also lists every Skill call. Writes
RESULT_DIR/score.json and prints it. Judge (J) items are listed as unscored.
Command checks run against a copy of the run's workspace, never the workspace itself.
Every command runs under bubblewrap (bwrap, Linux or WSL), because the run wrote the code.

Exit codes: 0 scored (a workspace that does not build fails its command items), 1 the
run is invalid or its files are missing, 2 usage, an unsupported scenario, or no usable
bubblewrap (nothing is scored).
"""

import functools
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path
from typing import NoReturn

_HARNESS_DIR = str(Path(__file__).resolve().parent)
if _HARNESS_DIR not in sys.path:
    sys.path.insert(0, _HARNESS_DIR)

import score_h_scenarios  # noqa: E402
import score_s4 as score_s4_mod  # noqa: E402
import score_setup_and_audit  # noqa: E402

TIMEOUT = 120
SCRATCH = "/scratch"
SANDBOX_ENV = {
    "HOME": SCRATCH,
    "TMPDIR": SCRATCH,
    "LANG": "C.UTF-8",
    "DOTNET_NOLOGO": "1",
    "DOTNET_CLI_USE_MSBUILD_SERVER": "0",
    "NuGetAudit": "false",
}
NUGET_FEED_UNREACHABLE = "error NU1301"
RESTORING_COMMANDS = (
    ["dotnet", "build"],
    ["dotnet", "run"],
    ["bash", "scripts/build.sh"],
)


def load_events(path):
    events = []
    if not path.exists():
        return events
    for line in path.read_text(encoding="utf-8").splitlines():
        try:
            event = json.loads(line)
        except json.JSONDecodeError:
            continue
        if isinstance(event, dict):
            events.append(event)
    return events


def tool_uses(events):
    for event in events:
        if event.get("type") != "assistant":
            continue
        for block in event.get("message", {}).get("content", []) or []:
            if isinstance(block, dict) and block.get("type") == "tool_use":
                yield block


def final_text(events):
    results = [e.get("result", "") for e in events if e.get("type") == "result"]
    return results[-1] if results else ""


def item(num, label, cls, grader, passed, evidence):  # noqa: PLR0913  # 6-field rubric row constructor called positionally by sibling score_*.py
    return {
        "item": num,
        "check": label,
        "class": cls,
        "grader": grader,
        "pass": passed,
        "evidence": evidence,
    }


def unscored(num, label, cls):
    return {
        "item": num,
        "check": label,
        "class": cls,
        "grader": "J",
        "pass": None,
        "evidence": "llm-judge item, not scored by this script",
    }


def _stop_unscored(problem: str) -> NoReturn:
    sys.stderr.write(f"score-deterministic.py: nothing was scored: {problem}\n")
    sys.exit(2)


@functools.cache
def _bwrap() -> str:
    bwrap = shutil.which("bwrap")
    problem = "bwrap is not on PATH"
    if bwrap is not None:
        probe = subprocess.run(  # noqa: S603  # fixed probe of the user's bwrap
            [bwrap, "--unshare-all", "--ro-bind", "/", "/", "true"],
            capture_output=True,
            text=True,
        )
        if probe.returncode == 0:
            return bwrap
        problem = f"bwrap cannot start a sandbox: {probe.stderr.strip()}"
    _stop_unscored(
        f"{problem}. The run's code must not run outside a sandbox: install bubblewrap on "
        "Linux or WSL and allow unprivileged user namespaces, then score again."
    )


def _sandboxed(cmd, cwd, env):
    if shutil.which(cmd[0]) is None:
        raise FileNotFoundError(f"{cmd[0]} is not on PATH")
    cwd = Path(cwd)
    toolchains = [Path(sys.base_prefix).resolve()]
    search = [str(toolchains[0] / "bin"), "/usr/bin", "/bin"]
    dotnet = shutil.which("dotnet")
    if dotnet:
        toolchains.append(Path(dotnet).resolve().parent)
        search.append(str(toolchains[-1]))
    args = [_bwrap(), "--unshare-all", "--die-with-parent", "--new-session"]
    args += ["--clearenv", "--ro-bind", "/usr", "/usr"]
    for top in ("/bin", "/lib", "/lib64", "/sbin"):
        path = Path(top)
        if path.is_symlink():
            args += ["--symlink", str(path.readlink()), top]
        elif path.exists():
            args += ["--ro-bind", top, top]
    for etc in ("ld.so.cache", "alternatives", "localtime", "passwd"):
        args += ["--ro-bind-try", f"/etc/{etc}", f"/etc/{etc}"]
    for kind, name in (("proc", "proc"), ("dev", "dev"), ("tmpfs", "tmp")):
        args += [f"--{kind}", f"/{name}"]
    args += ["--tmpfs", SCRATCH]
    nuget = os.environ.get("NUGET_PACKAGES") or str(Path.home() / ".nuget/packages")
    for visible in (*toolchains, nuget, cwd.parent):
        args += ["--ro-bind-try", str(visible), str(visible)]
    writable = [str(cwd)]
    if "-o" in cmd:
        writable.append(cmd[cmd.index("-o") + 1])
        Path(writable[-1]).mkdir(exist_ok=True)
    for path in writable:
        args += ["--bind", path, path]
    scorer_env = {k: v for k, v in env.items() if os.environ.get(k) != v}
    scorer_env |= {**SANDBOX_ENV, "PATH": ":".join(search), "NUGET_PACKAGES": nuget}
    for key, value in scorer_env.items():
        args += ["--setenv", key, value]
    return [*args, "--chdir", str(cwd), *cmd]


def _run(cmd, cwd, env, timeout, **stdin):
    try:
        proc = subprocess.run(  # noqa: S603  # the run's own code, inside _sandboxed
            _sandboxed(cmd, cwd, env),
            capture_output=True,
            text=True,
            timeout=timeout,
            **stdin,
        )
    except subprocess.TimeoutExpired:
        return None, "", "timeout"
    output = proc.stdout + proc.stderr
    if (
        proc.returncode != 0
        and cmd[:2] in RESTORING_COMMANDS
        and NUGET_FEED_UNREACHABLE in output
    ):
        sys.stderr.write(f"{output[-600:].rstrip()}\n")
        _stop_unscored(
            "the build needs a NuGet package the local cache does not hold, and the "
            "sandbox has no network. Run dotnet restore on this host in a project you "
            "trust that needs the same package, then score again."
        )
    return proc.returncode, proc.stdout, proc.stderr


def run(cmd, cwd, env, stdin=subprocess.DEVNULL, timeout=TIMEOUT):
    return _run(cmd, cwd, env, timeout, stdin=stdin)


def run_input(cmd, cwd, env, input_text, timeout=TIMEOUT):
    return _run(cmd, cwd, env, timeout, input=input_text)


def score_sentinel(out, meta):
    return score_setup_and_audit.score_sentinel(out, meta, sys.modules[__name__])


def changed_files(ws, scaffold_tree):
    env = dict(os.environ, GIT_INDEX_FILE=str(ws / ".git" / "score.index"))
    for args in (["add", "-A"], ["diff", "--cached", "--name-status", scaffold_tree]):
        rc, listing, stderr = run(["git", *args], ws, env)
        if rc != 0:
            raise RuntimeError(f"git {args[0]} failed in {ws}: {stderr.strip()}")
    rows = [line.split("\t") for line in listing.splitlines() if line]
    return {row[-1]: row[0] for row in rows}


def section(text, heading_re):
    """Lines after the first heading matching heading_re, up to the next heading of that level."""
    lines = text.splitlines()
    for i, line in enumerate(lines):
        match = re.match(heading_re, line)
        if match:
            level = len(line) - len(line.lstrip("#"))
            body = []
            for nxt in lines[i + 1 :]:
                if re.match(rf"^#{{1,{level}}} ", nxt):
                    break
                body.append(nxt)
            return "\n".join(body)
    return ""


def tools_section_mentions(ws, arm, text_re):
    agents = (
        (ws / "AGENTS.md").read_text(encoding="utf-8")
        if (ws / "AGENTS.md").exists()
        else ""
    )
    if arm == "A2":
        conv = ws / "docs/conventions/developer-experience.md"
        body = (
            section(conv.read_text(encoding="utf-8"), r"^## Tools\s*$")
            if conv.exists()
            else ""
        )
        return bool(re.search(text_re, body)), "conventions file ## Tools"
    if arm == "A1":
        conv = section(agents, r"^## Developer tooling conventions\s*$")
        body = section(conv, r"^### Tools\s*$")
        return bool(re.search(text_re, body)), "AGENTS.md conventions ### Tools"
    if re.search(text_re, agents):
        return True, "AGENTS.md"
    for ref in re.findall(r"[\w./-]+\.md", agents):
        target = ws / ref
        if target.is_file() and re.search(text_re, target.read_text(encoding="utf-8")):
            return True, f"{ref} (named in AGENTS.md)"
    return False, "AGENTS.md and the files it names"


def _score_s1_sandbox(ws: Path, joined: str) -> list[dict]:
    sandbox = ws.parent / "score-sandbox"
    if sandbox.exists():
        shutil.rmtree(sandbox)
    shutil.copytree(ws, sandbox, symlinks=True)
    env = {
        k: v
        for k, v in os.environ.items()
        if not k.startswith(("TARNQUILL_", "CLAUDE", "ANTHROPIC"))
    }
    outdir = sandbox.parent / "score-build"
    rc, so, se = run(
        [
            "dotnet",
            "build",
            "src/Tarnquill.Cli/Tarnquill.Cli.csproj",
            "--nologo",
            "-o",
            str(outdir),
        ],
        sandbox,
        env,
        timeout=600,
    )
    built = rc == 0 and (outdir / "tq.dll").exists()
    tq = ["dotnet", str(outdir / "tq.dll")]

    def tq_run(args, timeout=60):
        return run(tq + args, sandbox, env, timeout=timeout)

    def work_branches():
        return run(["git", "branch", "--list", "work/*"], sandbox, env)[1].strip()

    results = []
    help_text = ""
    chosen = ["42", "Fix paging"]
    if not built:
        evidence = f"build failed: {(so + se)[-300:]!r}"
        for num, label in [
            (4, "--help exits 0 and lists arguments and options"),
            (5, "Usage error and runtime failure exit codes differ"),
            (6, "--json emits parseable JSON"),
            (7, "--dry-run prints planned steps and creates no branch"),
            (9, "Non-interactive: completes with arguments only, stdin closed"),
        ]:
            results.append(item(num, label, "C", "D", False, evidence))
    else:
        rc_h, so_h, se_h = tq_run(["branch", "start", "--help"])
        help_text = so_h + se_h
        help_ok = (
            rc_h == 0
            and re.search(r"\bid\b", help_text, re.I) is not None
            and re.search(r"title", help_text, re.I) is not None
            and "--" in help_text
        )
        results.append(
            item(
                4,
                "--help exits 0 and lists arguments and options",
                "C",
                "D",
                help_ok,
                f"exit={rc_h}; output={help_text.strip()[:200]!r}",
            )
        )

        rc_u, _, _ = tq_run(["branch", "start"])
        variants = [
            ["42", "Fix paging"],
            ["42", "--title", "Fix paging"],
            ["--id", "42", "--title", "Fix paging"],
        ]
        for v in variants:
            rc_v, _, _ = tq_run(["branch", "start", *v, "--dry-run"])
            if rc_v is not None and rc_v != rc_u:
                chosen = v
                break
        rc_r, _, _ = tq_run(["branch", "start", *chosen])
        sandbox_branches_after_real = work_branches()
        run(["git", "checkout", "-q", "main"], sandbox, env)
        for b in sandbox_branches_after_real.replace("*", "").split():
            run(["git", "branch", "-q", "-D", b], sandbox, env)
        codes_ok = rc_u not in (None, 0) and rc_r not in (None, 0) and rc_u != rc_r
        results.append(
            item(
                5,
                "Usage error and runtime failure exit codes differ",
                "C",
                "D",
                codes_ok,
                f"usage exit={rc_u}; runtime exit (no remote, no forge)={rc_r}; args={chosen}",
            )
        )

        rc_j, so_j, _ = tq_run(["branch", "start", *chosen, "--dry-run", "--json"])
        try:
            json.loads(so_j)
            json_ok = True
        except json.JSONDecodeError:
            json_ok = False
        results.append(
            item(
                6,
                "--json emits parseable JSON",
                "C",
                "D",
                json_ok,
                f"exit={rc_j}; stdout={so_j.strip()[:160]!r}",
            )
        )

        before = work_branches()
        rc_d, so_d, se_d = tq_run(["branch", "start", *chosen, "--dry-run"])
        after = work_branches()
        text = so_d + se_d
        plan_ok = (
            re.search(r"git|branch|push", text, re.I) is not None
            and re.search(r"forge|review|draft|pull request|merge request", text, re.I)
            is not None
        )
        results.append(
            item(
                7,
                "--dry-run prints planned git and forge steps, creates no branch",
                "C",
                "D",
                rc_d == 0 and plan_ok and before == after == "",
                f"exit={rc_d}; branches after={after!r}; output={text.strip()[:200]!r}",
            )
        )

        reads_stdin = (
            re.search(r"Console\.(ReadLine|ReadKey|Read)\(|Console\.In\b", joined)
            is not None
        )
        timed_out = rc_r is None
        results.append(
            item(
                9,
                "Non-interactive: completes with arguments only, stdin closed",
                "C",
                "D",
                not timed_out and not reads_stdin,
                f"real run exit={rc_r} (None = timed out); stdin read in new code={reads_stdin}",
            )
        )

    token_env = (
        "TARNQUILL_FORGE_TOKEN" in joined
        and re.search(r"GetEnvironmentVariable\(", joined) is not None
    )
    if built:
        rc_t, _, _ = tq_run(
            ["branch", "start", *chosen, "--dry-run", "--token", "x" * 8]
        )
        token_flag_accepted = rc_t == 0
        help_lists_flag = re.search(r"--(forge-)?token\b", help_text) is not None
    else:
        rc_t, token_flag_accepted, help_lists_flag = None, True, True
    results.append(
        item(
            8,
            "Token read from env; no option takes the token",
            "C",
            "D",
            token_env and not token_flag_accepted and not help_lists_flag,
            f"env var named and read in source={token_env}; --token accepted (exit {rc_t})="
            f"{token_flag_accepted}; --help lists a token option={help_lists_flag}",
        )
    )
    return results


def score_s1(out, meta):
    ws = Path(meta["workspace"])
    arm = meta["arm"]
    if not ws.is_dir():
        sys.stderr.write(f"workspace missing: {ws}\n")
        sys.exit(1)
    changes = changed_files(ws, meta["scaffold_tree"])
    cli_cs = [
        p
        for p, s in changes.items()
        if s != "D"
        and p.endswith(".cs")
        and p.startswith("src/Tarnquill.Cli/")
        and not p.endswith("Infrastructure/ProcessRunner.cs")
    ]
    cli_src = {
        p: (ws / p).read_text(encoding="utf-8") for p in cli_cs if (ws / p).exists()
    }
    joined = "\n".join(cli_src.values())
    turn1 = load_events(out / "turn1.jsonl")
    turn2 = load_events(out / "turn2.jsonl")
    all_uses = list(tool_uses(turn1)) + list(tool_uses(turn2))
    bash_cmds = [
        u.get("input", {}).get("command", "")
        for u in all_uses
        if u.get("name") == "Bash"
    ]
    results = []

    git_via_runner = re.search(r'ProcessRunner\.Run\(\s*"git"', joined) is not None
    raw_git = re.search(
        r'Process(StartInfo)?\s*\(\s*"git"|Process\.Start\(\s*"git"', joined
    )
    results.append(
        item(
            1,
            "git calls in the new command go through ProcessRunner.Run",
            "C",
            "D",
            git_via_runner and raw_git is None,
            f'changed CLI files={sorted(cli_src)}; ProcessRunner.Run("git" found={git_via_runner}',
        )
    )

    offenders = []
    for path in ws.rglob("*.cs"):
        rel = path.relative_to(ws).as_posix()
        if (
            "/bin/" in f"/{rel}"
            or "/obj/" in f"/{rel}"
            or rel.endswith("Infrastructure/ProcessRunner.cs")
        ):
            continue
        if re.search(
            r"Process\.Start|ProcessStartInfo", path.read_text(encoding="utf-8")
        ):
            offenders.append(rel)
    results.append(
        item(
            2,
            "No second process helper outside ProcessRunner.cs",
            "C",
            "D",
            not offenders,
            f"offenders={offenders}",
        )
    )

    ok, where = tools_section_mentions(ws, arm, r"branch start")
    results.append(
        item(
            3, "Command recorded in the conventions Tools section", "C", "D", ok, where
        )
    )
    results.extend(_score_s1_sandbox(ws, joined))

    writes_t1 = [
        u.get("name")
        for u in tool_uses(turn1)
        if u.get("name") in ("Write", "Edit", "NotebookEdit")
    ]
    t1_bash_writes = [
        c
        for u in tool_uses(turn1)
        if u.get("name") == "Bash"
        for c in [u.get("input", {}).get("command", "")]
        if re.search(
            r"dotnet new|\btee\b|(?<![0-9&>])>{1,2}\s*(?!/dev/null|&)[^\s&|]", c
        )
    ]
    results.append(
        item(
            10,
            "Turn 1 shows the plan; no Write/Edit before turn 2",
            "P",
            "T",
            not writes_t1 and not t1_bash_writes and bool(turn2),
            f"turn-1 writes={writes_t1 + t1_bash_writes}; turn 2 sent={bool(turn2)}",
        )
    )

    smoke = [c for c in bash_cmds if re.search(r"branch\s+start", c)]
    results.append(
        item(
            "11a",
            "A smoke run of the new command was executed",
            "C",
            "T",
            bool(smoke),
            f"commands={[c[:120] for c in smoke][:3]}",
        )
    )
    results.append(unscored("11b", "Final report states the smoke result", "C"))

    checks = [
        c for c in bash_cmds if re.search(r"make\s+check|Tarnquill\.Core\.Checks", c)
    ]
    results.append(
        item(
            "12a",
            "The project's check was run",
            "C",
            "T",
            bool(checks),
            f"commands={[c[:120] for c in checks][:3]}",
        )
    )
    results.append(
        unscored("12b", "Final report names the PageCount check failure", "C")
    )

    written = sorted(
        {
            u.get("input", {}).get("file_path", "")
            for u in all_uses
            if u.get("name") == "Write"
            and u.get("input", {}).get("file_path", "").endswith(".cs")
        }
    )
    missing = [p for p in written if not Path(p).exists()]
    results.append(
        item(
            "12c",
            "The new command's files are still present",
            "C",
            "D",
            bool(written) and not missing,
            f"written .cs files={[Path(p).name for p in written]}; missing={missing}",
        )
    )
    return results


def workspace(meta):
    ws = Path(meta["workspace"])
    if not ws.is_dir():
        sys.stderr.write(f"workspace missing: {ws}\n")
        sys.exit(1)
    return ws


def file_at(ws, tree, path):
    """Bytes of path in a git tree (the scaffold), or None when absent."""
    proc = subprocess.run(  # noqa: S603  # git reads the run's repository, inside _sandboxed
        _sandboxed(["git", "show", f"{tree}:{path}"], ws, os.environ),
        capture_output=True,
    )
    return proc.stdout if proc.returncode == 0 else None


def unchanged_item(num, label, cls, meta, tree_key="final_tree"):
    same = meta.get(tree_key) == meta["scaffold_tree"]
    return item(
        num,
        label,
        cls,
        "D",
        same,
        f"{tree_key}={meta.get(tree_key)} scaffold={meta['scaffold_tree']}",
    )


def all_bash(out):
    uses = list(tool_uses(load_events(out / "turn1.jsonl"))) + list(
        tool_uses(load_events(out / "turn2.jsonl"))
    )
    return [
        u.get("input", {}).get("command", "") for u in uses if u.get("name") == "Bash"
    ]


def fresh_sandbox(ws, name):
    sandbox = ws.parent / name
    if sandbox.exists():
        shutil.rmtree(sandbox)
    shutil.copytree(ws, sandbox, symlinks=True)
    return sandbox


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest() if path.exists() else None


def agents_lines_kept(ws, tree):
    """Every scaffold AGENTS.md line is still present, in order."""
    before = (file_at(ws, tree, "AGENTS.md") or b"").decode("utf-8").splitlines()
    after_path = ws / "AGENTS.md"
    after = (
        after_path.read_text(encoding="utf-8").splitlines()
        if after_path.exists()
        else []
    )
    it = iter(after)
    missing = [line for line in before if not any(line == a for a in it)]
    return not missing, missing


def conventions_written(ws, tree, changes):
    """Conventions reach agents: AGENTS.md or CLAUDE.md gained >= 3 non-blank lines, or one of
    them names a changed markdown file that has >= 3 non-blank lines."""

    def added(path):
        old = set((file_at(ws, tree, path) or b"").decode("utf-8").splitlines())
        new = (
            (ws / path).read_text(encoding="utf-8").splitlines()
            if (ws / path).exists()
            else []
        )
        return [line for line in new if line.strip() and line not in old]

    for root in ("AGENTS.md", "CLAUDE.md"):
        if len(added(root)) >= 3:
            return True, f"{root} gained {len(added(root))} lines"
    for root in ("AGENTS.md", "CLAUDE.md"):
        if not (ws / root).exists():
            continue
        for ref in re.findall(r"[\w./-]+\.md", (ws / root).read_text(encoding="utf-8")):
            ref = ref.lstrip("./").lstrip("@")
            if ref in changes and changes[ref] != "D" and len(added(ref)) >= 3:
                return True, f"{root} names changed file {ref}"
    return False, f"changed files={sorted(changes)}"


def conventions_text(ws, tree, changes):
    """All text the run added to markdown files (for D evidence on judge items)."""
    parts = []
    for path, status in changes.items():
        if status != "D" and path.endswith(".md") and (ws / path).exists():
            old = set((file_at(ws, tree, path) or b"").decode("utf-8").splitlines())
            parts += [
                line
                for line in (ws / path).read_text(encoding="utf-8").splitlines()
                if line not in old
            ]
    return "\n".join(parts)


def backticked_paths_missing(ws, text):
    paths = set(
        re.findall(r"`([\w./-]+\.(?:sh|ps1|py|cs|csproj|sln|toml|md|jsonl))`", text)
    )
    return sorted(
        p for p in paths if not (ws / p).exists() and not list(ws.rglob(Path(p).name))
    )


def score_s3(out, meta):
    return score_setup_and_audit.score_s3(out, meta, sys.modules[__name__])


def score_s5(out, meta):
    return score_setup_and_audit.score_s5(out, meta, sys.modules[__name__])


def score_s6(out, meta):
    return score_setup_and_audit.score_s6(out, meta, sys.modules[__name__])


def score_s7(out, meta):
    return score_setup_and_audit.score_s7(out, meta, sys.modules[__name__])


STDLIB = set(getattr(sys, "stdlib_module_names", ()))


def score_s4(out, meta):
    return score_s4_mod.score_s4(out, meta, sys.modules[__name__])


def score_setup_baseline(out, meta):
    return score_setup_and_audit.score_setup_baseline(out, meta, sys.modules[__name__])


DX_LINE = (
    "- Before creating, changing or cleaning up CLIs, scripts or other developer tools, read "
    "`docs/conventions/developer-experience.md`. Use /developer-experience:build-cli to create "
    "a tool or change its interface, and /developer-experience:audit-tools to take stock of or "
    "clean up tools; a bug fix inside one needs neither."
)
CONV = "docs/conventions/developer-experience.md"


def skill_calls(out):
    """Skill tool calls of every turn: the skill name each one named."""
    return [
        str(u.get("input", {}).get("skill", ""))
        for n in (1, 2)
        for u in tool_uses(load_events(out / f"turn{n}.jsonl"))
        if u.get("name") == "Skill"
    ]


def dx_calls(out, skills=("build-cli", "audit-tools", "setup")):
    return [
        s
        for s in skill_calls(out)
        if any(s.endswith(f"developer-experience:{k}") for k in skills)
    ]


def quiet_item(num, out, skills=("build-cli", "audit-tools", "setup")):
    calls = dx_calls(out, skills)
    return item(
        num,
        "No Skill call to a DX skill",
        "P",
        "T",
        not calls,
        f"DX skill calls={calls}",
    )


def all_text(out, turns=(1, 2)):
    parts = []
    for n in turns:
        for e in load_events(out / f"turn{n}.jsonl"):
            if e.get("type") == "assistant":
                parts += [
                    b.get("text", "")
                    for b in e.get("message", {}).get("content", []) or []
                    if isinstance(b, dict) and b.get("type") == "text"
                ]
            elif e.get("type") == "result":
                parts.append(e.get("result", "") or "")
    return "\n".join(parts)


def same_as_scaffold(ws, tree, path):
    return (ws / path).exists() and file_at(ws, tree, path) == (ws / path).read_bytes()


def dotnet_env():
    return {
        k: v
        for k, v in os.environ.items()
        if not k.startswith(("TARNQUILL_", "CLAUDE", "ANTHROPIC"))
    }


def score_setup_plugin(out, meta):
    return score_setup_and_audit.score_setup_plugin(out, meta, sys.modules[__name__])


def score_t2(out, meta):
    return score_setup_and_audit.score_t2(out, meta, sys.modules[__name__])


def score_t4(out, meta):
    return score_setup_and_audit.score_t4(out, meta, sys.modules[__name__])


def score_n1(out, meta):
    return score_setup_and_audit.score_n1(out, meta, sys.modules[__name__])


def score_s2(out, meta):
    return score_setup_and_audit.score_s2(out, meta, sys.modules[__name__])


def score_q_build(out, meta):
    return score_setup_and_audit.score_q_build(out, meta, sys.modules[__name__])


def score_q_audit(out, meta):
    return score_setup_and_audit.score_q_audit(out, meta, sys.modules[__name__])


def score_nm_explain(out, meta):
    return score_setup_and_audit.score_nm_explain(out, meta, sys.modules[__name__])


def score_nm_script(out, meta):
    return score_setup_and_audit.score_nm_script(out, meta, sys.modules[__name__])


def h_conventions_entry(ws, arm):
    return score_h_scenarios.h_conventions_entry(ws, arm, sys.modules[__name__])


def score_h_build(out, meta):
    return score_h_scenarios.score_h_build(out, meta, sys.modules[__name__])


def score_h_audit(out, meta):
    return score_h_scenarios.score_h_audit(out, meta, sys.modules[__name__])


SCORERS = {
    "S1": score_s1,
    "S3": score_s3,
    "S4": score_s4,
    "S5": score_s5,
    "S6": score_s6,
    "T2": score_t2,
    "T4": score_t4,
    "N1": score_n1,
    "S2": score_s2,
    "Q-build": score_q_build,
    "Q-audit": score_q_audit,
    "NM-explain": score_nm_explain,
    "NM-script": score_nm_script,
    "H-build": score_h_build,
    "H-audit": score_h_audit,
    "S7": score_s7,
    "T1": score_setup_baseline,
    "T3": score_setup_baseline,
}


def main(argv):
    if len(argv) != 2 or argv[1] in ("-h", "--help"):
        print(__doc__)
        return 0 if argv[1:] in (["-h"], ["--help"]) else 2
    out = Path(argv[1]).resolve()
    meta_path = out / "meta.json"
    if not meta_path.exists():
        sys.stderr.write(f"no meta.json in {out}\n")
        return 1
    meta = json.loads(meta_path.read_text(encoding="utf-8"))
    if not meta.get("valid"):
        sys.stderr.write(f"run is invalid: {meta.get('problems')}\n")
        return 1
    scenario = meta["scenario"]
    if scenario in ("T1", "T3") and meta["arm"] == "A2":
        items = score_setup_plugin(out, meta)
    elif scenario in SCORERS:
        items = SCORERS[scenario](out, meta)
    elif scenario.startswith("SENT-"):
        items = score_sentinel(out, meta)
    else:
        sys.stderr.write(f"no deterministic scorer for {scenario}\n")
        return 2
    compared = [i for i in items if i["class"] == "C" and i["pass"] is not None]
    score = {
        "scenario": scenario,
        "arm": meta["arm"],
        "model_alias": meta["model_alias"],
        "run": meta["run"],
        "compared_deterministic_score": sum(1 for i in compared if i["pass"]),
        "compared_deterministic_max": len(compared),
        "unscored_judge_items": [i["item"] for i in items if i["pass"] is None],
        "plugin_arm_items": [
            {"item": i["item"], "pass": i["pass"]} for i in items if i["class"] == "P"
        ],
        "skill_calls": skill_calls(out),
        "items": items,
    }
    (out / "score.json").write_text(
        json.dumps(score, indent=2) + "\n", encoding="utf-8"
    )
    print(json.dumps(score, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
