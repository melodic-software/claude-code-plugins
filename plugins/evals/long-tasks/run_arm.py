#!/usr/bin/env python3
"""Run the long-task set for one arm (or two, interleaved) and write results.jsonl.

    run_arm.py --arm arms/opus-5-5-medium.json [--pair arms/opus-5-5-high.json]
               --out .work/long-tasks/<stamp> [--reps N] [--tasks id,id]
               [--order interleave|blocked] [--concurrency N]
               [--claude claude] [--keep-workspaces] [--no-usage-text] [--dry-run]

Each (task, rep, arm) runs `claude -p` in a fresh git workspace under the system
temp directory, then the task's check.py. Rows go to <out>/<arm>/results.jsonl
(ok, capped, timeout) or errors.jsonl; a rerun skips the (task, rep) rows
results.jsonl already holds. The README documents every field.

Exit codes: 0 every planned run recorded, 1 a run errored, 2 usage or preflight.
"""

from __future__ import annotations

import argparse
import contextlib
import json
import os
import platform
import shlex
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, cast

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import checklib  # noqa: E402
import stream_metrics  # noqa: E402

Json = dict[str, Any]
Job = tuple[Json, Json, int]

MIN_PYTHON = (3, 12)
TASKS_DIR = HERE / "tasks"
DEFAULT_TOOLS = ["Bash", "Read", "Edit", "Write", "Glob", "Grep", "Agent", "TodoWrite"]
PASSED_ENV = (
    "PATH",
    "HOME",
    "USER",
    "LOGNAME",
    "SHELL",
    "TERM",
    "TZ",
    "LANG",
    "TMPDIR",
    "XDG_CONFIG_HOME",
    "XDG_DATA_HOME",
    "XDG_CACHE_HOME",
    "XDG_STATE_HOME",
    "XDG_RUNTIME_DIR",
    "HTTP_PROXY",
    "HTTPS_PROXY",
    "NO_PROXY",
    "SSL_CERT_FILE",
    "NODE_EXTRA_CA_CERTS",
    "CLAUDE_CONFIG_DIR",
    "CLAUDE_CODE_OAUTH_TOKEN",
)
PASSED_ENV_PREFIXES = ("LC_", "ANTHROPIC_")
ANCESTOR_INSTRUCTIONS = ("CLAUDE.md", "CLAUDE.local.md", ".claude/CLAUDE.md")
CHECK_TIMEOUT_S = 900
USAGE_TIMEOUT_S = 120
RECORD_FIELDS = (
    "usage",
    "thinking_tokens",
    "cost_usd_list",
    "total_cost_usd",
    "num_turns",
    "duration_ms",
    "duration_api_ms",
    "terminal_reason",
    "result_count",
    "tool_calls",
    "lead_tool_calls",
    "subagents_started",
    "subagents",
    "subagent_tokens",
    "lead_waits_fg",
    "lead_waits_bg",
    "lead_wait_count",
    "lead_waits_open",
    "lead_wait_ms",
    "lead_turns",
    "plan_utilization_before",
    "plan_utilization_after",
    "rate_limit_statuses",
    "usage_by_model",
    "events_seen",
)


class UsageError(Exception):
    """Bad arguments, arm file, or machine prerequisites."""


@dataclass
class RunOutput:
    events: list[Json]
    timed_out: bool
    exit_code: int
    latency_s: float


def load_arm(path_text: str) -> Json:
    path = Path(path_text)
    raw = checklib.read_json(path)
    if not isinstance(raw, dict):
        raise UsageError("%s: arm file is not an object" % path)
    arm = cast(Json, raw)
    for key in ("name", "model", "effort"):
        if not arm.get(key):
            raise UsageError("%s: arm needs %r" % (path, key))
    arm.setdefault("setting_sources", "project")
    arm.setdefault("strict_mcp_config", True)
    arm.setdefault("settings", {})
    arm.setdefault("allowed_tools", DEFAULT_TOOLS)
    arm.setdefault("env", {})
    prompt_file = arm.get("append_system_prompt_file")
    if prompt_file:
        arm["append_system_prompt_file"] = str(
            (path.parent / str(prompt_file)).resolve()
        )
    arm["_path"] = str(path)
    return arm


def list_tasks(selected: list[str] | None = None) -> list[Json]:
    tasks: list[Json] = []
    for task_dir in sorted(
        p for p in TASKS_DIR.iterdir() if (p / "task.json").is_file()
    ):
        task = checklib.load_task(task_dir)
        task["_dir"] = task_dir
        task["prompt"] = (task_dir / "prompt.md").read_text(encoding="utf-8")
        tasks.append(task)
    if selected:
        known = {t["id"] for t in tasks}
        unknown = [s for s in selected if s not in known]
        if unknown:
            raise UsageError("unknown task(s): %s" % ", ".join(unknown))
        tasks = [t for t in tasks if t["id"] in selected]
    return tasks


def plan_jobs(arms: list[Json], tasks: list[Json], reps: int, order: str) -> list[Job]:
    if order == "interleave":
        return [
            (arm, task, rep)
            for rep in range(1, reps + 1)
            for task in tasks
            for arm in arms
        ]
    return [
        (arm, task, rep) for arm in arms for rep in range(1, reps + 1) for task in tasks
    ]


def user_config_dir() -> Path:
    return Path(os.environ.get("CLAUDE_CONFIG_DIR") or Path.home() / ".claude")


# dontAsk approves an unsandboxed retry that matches the Bash allow rule, so every arm gets these:
# https://code.claude.com/docs/en/sandbox-reference#new-hosts-and-unsandboxed-commands-by-permission-mode
CONTAINMENT: dict[str, Json] = {
    "sandbox": {
        "enabled": True,
        "failIfUnavailable": True,
        "allowUnsandboxedCommands": False,
    },
    "permissions": {
        "blockReadsOutsideWorkingDirectories": True,
        "blockWritesOutsideWorkingDirectories": True,
    },
}


def isolation_settings(arm: Json, instructions_log: Path | None = None) -> Json:
    """Settings every run gets: user-scope instruction files excluded, auto memory off,
    and an InstructionsLoaded hook that records each instruction file that does load."""
    config = user_config_dir()
    settings: Json = {
        "claudeMdExcludes": [str(config / "CLAUDE.md"), str(config / "rules") + "/**"],
        "autoMemoryEnabled": False,
    }
    if instructions_log is not None:
        parts = (sys.executable, str(HERE / "hook_record.py"), str(instructions_log))
        command = " ".join(shlex.quote(part) for part in parts)
        settings["hooks"] = {
            "InstructionsLoaded": [{"hooks": [{"type": "command", "command": command}]}]
        }
    merged = dict(cast(Json, arm["settings"]))
    for key, value in settings.items():
        if key == "claudeMdExcludes":
            merged[key] = list(cast("list[str]", merged.get(key, []))) + value
        else:
            merged[key] = value
    for key, value in CONTAINMENT.items():
        merged[key] = {**cast(Json, merged.get(key) or {}), **value}
    return merged


def claude_command(
    claude: str, arm: Json, task: Json, prompt: str, settings: Json
) -> list[str]:
    cmd = [claude, "-p", prompt, "--output-format", "stream-json", "--verbose"]
    cmd += ["--model", str(arm["model"]), "--effort", str(arm["effort"])]
    cmd += [
        "--setting-sources",
        str(arm["setting_sources"]),
        "--permission-mode",
        "dontAsk",
    ]
    cmd += ["--allowedTools", ",".join(cast("list[str]", arm["allowed_tools"]))]
    cmd += ["--settings", json.dumps(settings, sort_keys=True)]
    cmd += ["--max-turns", str(arm.get("max_turns") or task.get("max_turns", 120))]
    if arm["strict_mcp_config"]:
        cmd.append("--strict-mcp-config")
    if arm.get("append_system_prompt_file"):
        cmd += ["--append-system-prompt-file", str(arm["append_system_prompt_file"])]
    return cmd


def run_env(arm: Json, timeout_s: int) -> dict[str, str]:
    """Only what the CLI needs to start and authenticate, so the agent's commands never see
    other tokens or this session's own variables; CLAUDE_CODE_EFFORT_LEVEL, which outranks
    --effort, stays out with the rest."""
    env = {
        k: v
        for k, v in os.environ.items()
        if k in PASSED_ENV or k.startswith(PASSED_ENV_PREFIXES)
    }
    env["CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS"] = str(timeout_s * 1000)
    env.update({str(k): str(v) for k, v in cast(Json, arm["env"]).items()})
    return env


def instruction_ancestors(path: Path) -> list[str]:
    """Instruction files above path that would load into the run (memory.md, CLAUDE.md lookup)."""
    home = Path.home().resolve()
    found: list[str] = []
    for parent in path.resolve().parents:
        for name in ANCESTOR_INSTRUCTIONS:
            if parent == home and name == ".claude/CLAUDE.md":
                continue
            if (parent / name).is_file():
                found.append(str(parent / name))
    return found


def _overlay(source: Path, dest: Path) -> None:
    for path in sorted(source.rglob("*")):
        if path.is_file():
            target = dest / path.relative_to(source)
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(str(path), str(target))


def prepare_workspace(
    task: Json, dest: Path, agents_md_append: str | None = None
) -> Path:
    """Copy the fixture into dest and commit it; tag the state the agent starts from."""
    task_dir = cast(Path, task["_dir"])
    shutil.copytree(str(task_dir / "fixture"), str(dest))
    if agents_md_append:
        with (dest / "AGENTS.md").open("a", encoding="utf-8") as out:
            out.write("\n" + agents_md_append.strip() + "\n")
    ident = [
        "-c",
        "user.name=long-tasks",
        "-c",
        "user.email=long-tasks@example.invalid",
    ]
    ident += ["-c", "commit.gpgsign=false"]
    checklib.git(dest, "init", "-q", "-b", "main")
    checklib.git(dest, "add", "-A")
    checklib.git(dest, *ident, "commit", "-q", "-m", "scaffold")
    change = task.get("change_dir")
    if change:
        checklib.git(dest, "tag", "lt-base")
        _overlay(task_dir / str(change), dest)
        checklib.git(dest, "add", "-A")
        message = str(task.get("change_message", "change"))
        checklib.git(dest, *ident, "commit", "-q", "-m", message)
    checklib.git(dest, "tag", checklib.SCAFFOLD_TAG)
    return dest


GRADING_INPUTS = ("check.py", "task.json", "fixture", "hidden")
SCRATCH = "/scratch"


def _system_binds() -> list[str]:
    binds = ["--ro-bind", "/usr", "/usr"]
    for top in ("/bin", "/lib", "/lib64", "/sbin"):
        path = Path(top)
        if path.is_symlink():
            binds += ["--symlink", os.readlink(top), top]
        elif path.exists():
            binds += ["--ro-bind", top, top]
    for etc in ("/etc/ld.so.cache", "/etc/alternatives", "/etc/localtime"):
        binds += ["--ro-bind-try", etc, etc]
    return binds


def sandbox_command(task: Json, workspace: Path, argv: list[str]) -> list[str]:
    """argv under bubblewrap: no network, an empty environment, and no view of the host
    beyond system files, the Python install, the task's grading inputs and the workspace.
    Every command that touches the workspace after the agent ran goes through here."""
    bwrap = shutil.which("bwrap")
    if platform.system() != "Linux" or bwrap is None:
        raise RuntimeError(
            "grading needs bubblewrap (bwrap) on Linux; refusing to grade"
        )
    python = Path(sys.executable).resolve()
    python_home = Path(sys.base_prefix).resolve()
    task_dir = cast(Path, task["_dir"]).resolve()
    work = str(workspace.resolve())
    cmd = [bwrap, "--unshare-all", "--die-with-parent", "--new-session", "--clearenv"]
    cmd += _system_binds()
    cmd += ["--proc", "/proc", "--dev", "/dev", "--tmpfs", SCRATCH]
    cmd += ["--ro-bind", str(python_home), str(python_home)]
    if not python.is_relative_to(python_home):
        cmd += ["--ro-bind", str(python), str(python)]
    cmd += ["--ro-bind", str(HERE / "checklib.py"), str(HERE / "checklib.py")]
    for name in GRADING_INPUTS:
        cmd += ["--ro-bind-try", str(task_dir / name), str(task_dir / name)]
    cmd += ["--bind", work, work, "--chdir", work]
    path = "%s:/usr/bin:/bin" % (python_home / "bin")
    for key, value in (
        ("PATH", path),
        ("HOME", work),
        ("TMPDIR", SCRATCH),
        ("LANG", "C.UTF-8"),
    ):
        cmd += ["--setenv", key, value]
    return [*cmd, *argv]


def grading_command(task: Json, workspace: Path) -> list[str]:
    python = str(Path(sys.executable).resolve())
    check = str(cast(Path, task["_dir"]).resolve() / "check.py")
    return sandbox_command(task, workspace, [python, check, str(workspace.resolve())])


def workspace_diff(task: Json, workspace: Path) -> str:
    """The agent's change against the scaffold, from git run inside the sandbox, since the
    workspace's .git/config is the agent's to edit."""
    for args in (
        ["add", "-A"],
        ["diff", "--cached", "--no-ext-diff", "--no-textconv", checklib.SCAFFOLD_TAG],
    ):
        cmd = sandbox_command(task, workspace, ["git", *checklib.GIT_SAFETY, *args])
        try:
            # argv list, no shell: git inside bubblewrap
            proc = subprocess.run(  # noqa: S603
                cmd,
                capture_output=True,
                text=True,
                timeout=CHECK_TIMEOUT_S,
                stdin=subprocess.DEVNULL,
                check=False,
            )
        except subprocess.TimeoutExpired:
            return "git %s timed out after %ds" % (args[0], CHECK_TIMEOUT_S)
        if proc.returncode != 0:
            return "git %s failed: %s" % (args[0], proc.stderr[-1000:])
        if args[0] == "diff":
            return proc.stdout
    return ""


def run_check(task: Json, workspace: Path) -> Json:
    try:
        # argv list, no shell: bubblewrap around the task's own check script
        proc = subprocess.run(  # noqa: S603
            grading_command(task, workspace),
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            timeout=CHECK_TIMEOUT_S,
            check=False,
        )
    except subprocess.TimeoutExpired:
        return {"pass": 0, "check_error": "check timed out after %ds" % CHECK_TIMEOUT_S}
    lines = [line for line in proc.stdout.splitlines() if line.strip()]
    try:
        grade = cast(Json, json.loads(lines[-1]))
    except (IndexError, ValueError):
        grade = {"pass": 0, "check_error": (proc.stderr or proc.stdout)[-1000:]}
    if proc.returncode not in (0, 1):
        grade["pass"] = 0
        grade["check_error"] = (proc.stderr or "")[
            -1000:
        ] or "exit %d" % proc.returncode
    return grade


def _stop(proc: subprocess.Popen[str], timed_out: threading.Event) -> None:
    timed_out.set()
    proc.send_signal(signal.SIGINT)
    for escalate in (proc.terminate, proc.kill):
        try:
            proc.wait(timeout=30)
        except subprocess.TimeoutExpired:
            escalate()
        else:
            return


def _stamped(line: str, stamp: float) -> Json | None:
    text = line.strip()
    if not text:
        return None
    try:
        msg: Any = json.loads(text)
    except ValueError:
        msg = {"type": "unparsed", "text": text[:2000]}
    return {"t": stamp, "msg": msg}


def stream_run(
    cmd: list[str], cwd: Path, env: dict[str, str], timeout_s: int, run_dir: Path
) -> RunOutput:
    """Run cmd, stamping each stdout line with its arrival time."""
    events: list[Json] = []
    timed_out = threading.Event()
    with contextlib.ExitStack() as files:
        err = files.enter_context((run_dir / "stderr.txt").open("w", encoding="utf-8"))
        raw = files.enter_context(
            (run_dir / "stream.jsonl").open("w", encoding="utf-8")
        )
        start = time.monotonic()
        # argv list, no shell: the claude CLI with harness-built flags
        proc = subprocess.Popen(  # noqa: S603
            cmd,
            cwd=str(cwd),
            env=env,
            stdout=subprocess.PIPE,
            stderr=err,
            stdin=subprocess.DEVNULL,
            text=True,
        )
        timer = threading.Timer(timeout_s, _stop, args=(proc, timed_out))
        timer.start()
        try:
            for line in proc.stdout or []:
                event = _stamped(line, round(time.monotonic() - start, 3))
                if event is not None:
                    events.append(event)
                    raw.write(json.dumps(event) + "\n")
            proc.wait()
        finally:
            timer.cancel()
            if proc.stdout is not None:
                proc.stdout.close()
        latency = round(time.monotonic() - start, 3)
    return RunOutput(events, timed_out.is_set(), proc.returncode, latency)


USAGE_SETTINGS = {"disableAllHooks": True}


def usage_command(claude: str, session_id: str) -> list[str]:
    """/usage for the finished session, loading no settings file at all: the call runs from
    an empty directory, so nothing the agent wrote in its workspace can configure it."""
    cmd = [claude, "-p", "/usage", "--resume", session_id, "--output-format", "json"]
    cmd += ["--setting-sources", "", "--strict-mcp-config"]
    return [*cmd, "--settings", json.dumps(USAGE_SETTINGS)]


def usage_text(claude: str, session_id: str, env: dict[str, str]) -> str:
    """The /usage output (advisory: other sessions share the plan)."""
    cmd = usage_command(claude, session_id)
    scratch = Path(tempfile.mkdtemp(prefix="lt-usage-"))
    try:
        # argv list, no shell: the claude CLI with harness-built flags
        proc = subprocess.run(  # noqa: S603
            cmd,
            cwd=str(scratch),
            env=env,
            capture_output=True,
            text=True,
            timeout=USAGE_TIMEOUT_S,
            stdin=subprocess.DEVNULL,
            check=False,
        )
        return str(cast(Json, json.loads(proc.stdout)).get("result"))
    except (subprocess.TimeoutExpired, ValueError, AttributeError) as exc:
        return "unavailable: %s" % exc.__class__.__name__
    finally:
        shutil.rmtree(str(scratch), ignore_errors=True)


def status_of(metrics: Json, timed_out: bool) -> str:
    if timed_out:
        return "timeout"
    if metrics["result_count"] == 0:
        return "error"
    if (
        metrics["terminal_reason"] == "max_turns"
        or metrics["result_subtype"] == "error_max_turns"
    ):
        return "capped"
    if metrics["is_error"]:
        return "error"
    return "ok"


def read_instructions(path: Path) -> list[Json]:
    if not path.is_file():
        return []
    seen: set[tuple[str, str]] = set()
    for line in path.read_text(encoding="utf-8").splitlines():
        if line.strip():
            row = cast(Json, json.loads(line))
            seen.add(
                (str(row.get("file_path") or ""), str(row.get("memory_type") or ""))
            )
    return [{"file": f, "memory_type": m} for f, m in sorted(seen)]


@dataclass
class RunContext:
    arm: Json
    task: Json
    rep: int
    output: RunOutput
    metrics: Json
    grade: Json
    instructions: list[Json]


def build_record(ctx: RunContext, extra: Json) -> Json:
    init = cast(Json, ctx.metrics["init"])
    latency = ctx.output.latency_s
    record: Json = {
        "prompt_id": ctx.task["id"],
        "rep": ctx.rep,
        "arm": ctx.arm["name"],
        "tags": ctx.task.get("tags", []),
        "status": status_of(ctx.metrics, ctx.output.timed_out),
        "grade": ctx.grade,
        "model": init.get("model"),
        "claude_code_version": init.get("claude_code_version"),
        "effort_requested": ctx.arm["effort"],
        "effort_applied": None,
        "effort_source": "requested",
        "latency_s": latency,
    }
    for key in RECORD_FIELDS:
        record[key] = ctx.metrics[key]
    wait_ms = float(ctx.metrics["lead_wait_ms"])
    record["lead_wait_share"] = (
        round(wait_ms / (latency * 1000.0), 4) if latency else None
    )
    loaded: Json = {
        "setting_sources": ctx.arm["setting_sources"],
        "instructions": ctx.instructions,
    }
    for key in (
        "plugins",
        "plugin_errors",
        "skills",
        "agents",
        "mcp_servers",
        "tools",
        "permission_mode",
    ):
        loaded[key] = init.get(key)
    record["loaded"] = loaded
    record.update(extra)
    return record


class Runner:
    def __init__(self, args: argparse.Namespace, arms: list[Json]) -> None:
        self.args = args
        self.arms = arms
        self.out = Path(str(args.out))
        self.lock = threading.Lock()

    def arm_dir(self, arm: Json) -> Path:
        return self.out / str(arm["name"])

    def done_keys(self, arm: Json) -> set[tuple[str, int]]:
        path = self.arm_dir(arm) / "results.jsonl"
        if not path.is_file():
            return set()
        keys: set[tuple[str, int]] = set()
        for line in path.read_text(encoding="utf-8").splitlines():
            if line.strip():
                row = cast(Json, json.loads(line))
                keys.add((str(row["prompt_id"]), int(row["rep"])))
        return keys

    def append(self, arm: Json, name: str, record: Json) -> None:
        with self.lock, (self.arm_dir(arm) / name).open("a", encoding="utf-8") as out:
            out.write(json.dumps(record, sort_keys=True) + "\n")

    def execute(self, job: Job, run_dir: Path, workspace: Path) -> Json:
        arm, task, rep = job
        ancestors = instruction_ancestors(workspace)
        if ancestors:
            raise RuntimeError(
                "instruction files above the workspace would load: %s" % ancestors
            )
        prepare_workspace(task, workspace, arm.get("agents_md_append"))
        instructions_log = run_dir / "instructions.jsonl"
        settings = isolation_settings(arm, instructions_log)
        cmd = claude_command(
            str(self.args.claude), arm, task, str(task["prompt"]), settings
        )
        timeout_s = int(task.get("timeout_s", 2700))
        env = run_env(arm, timeout_s)
        output = stream_run(cmd, workspace, env, timeout_s, run_dir)
        metrics = stream_metrics.summarize(output.events, output.latency_s)
        grade = run_check(task, workspace)
        text = None
        if metrics["session_id"] and not self.args.no_usage_text:
            text = usage_text(str(self.args.claude), str(metrics["session_id"]), env)
        diff = workspace_diff(task, workspace)
        (run_dir / "workspace.diff").write_text(diff, encoding="utf-8")
        (run_dir / "final.txt").write_text(
            str(metrics["final_text"] or ""), encoding="utf-8"
        )
        ctx = RunContext(
            arm, task, rep, output, metrics, grade, read_instructions(instructions_log)
        )
        meta: Json = {"session_id": metrics["session_id"], "run_dir": str(run_dir)}
        meta["workspace"] = str(workspace) if self.args.keep_workspaces else None
        meta.update(arm_file=arm["_path"], host=platform.system())
        return build_record(
            ctx, {"usage_text": text, "exit_code": output.exit_code, "meta": meta}
        )

    def run_one(self, job: Job) -> bool:
        arm, task, rep = job
        run_dir = self.arm_dir(arm) / "runs" / ("%s-r%d" % (task["id"], rep))
        if run_dir.exists():
            shutil.rmtree(str(run_dir))
        run_dir.mkdir(parents=True)
        workspace = Path(tempfile.mkdtemp(prefix="lt-ws-")) / str(task["id"])
        started_at = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        head: Json = {"prompt_id": task["id"], "rep": rep, "arm": arm["name"]}
        try:
            record = self.execute(job, run_dir, workspace)
        except Exception as exc:  # noqa: BLE001 - recorded per run; one failure does not stop the set
            error = dict(
                head, status="error", error="%s: %s" % (exc.__class__.__name__, exc)
            )
            error["meta"] = {"started_at": started_at, "run_dir": str(run_dir)}
            self.append(arm, "errors.jsonl", error)
            print(
                json.dumps(dict(head, status="error", error=str(exc)[:300])), flush=True
            )
            return False
        finally:
            if not self.args.keep_workspaces:
                shutil.rmtree(str(workspace.parent), ignore_errors=True)
        cast(Json, record["meta"])["started_at"] = started_at
        name = "errors.jsonl" if record["status"] == "error" else "results.jsonl"
        self.append(arm, name, record)
        summary = dict(head, status=record["status"], latency_s=record["latency_s"])
        summary["lead_wait_count"] = record["lead_wait_count"]
        summary["pass"] = cast(Json, record["grade"]).get("pass")
        print(json.dumps(summary), flush=True)
        return record["status"] != "error"

    def run(self, jobs: list[Job]) -> int:
        for arm in self.arms:
            self.arm_dir(arm).mkdir(parents=True, exist_ok=True)
            public = {k: v for k, v in arm.items() if not k.startswith("_")}
            text = json.dumps(public, indent=2, sort_keys=True) + "\n"
            path = self.arm_dir(arm) / "arm.json"
            if path.is_file() and path.read_text(encoding="utf-8") != text:
                raise UsageError(
                    "%s holds results of a different arm file; use a new --out" % path
                )
            path.write_text(text, encoding="utf-8")
        done = {str(arm["name"]): self.done_keys(arm) for arm in self.arms}
        todo = [
            j for j in jobs if (str(j[1]["id"]), j[2]) not in done[str(j[0]["name"])]
        ]
        if len(todo) < len(jobs):
            skipped = len(jobs) - len(todo)
            print(
                "skipping %d run(s) results.jsonl already holds" % skipped,
                file=sys.stderr,
            )
        with ThreadPoolExecutor(max_workers=int(self.args.concurrency)) as pool:
            outcomes = list(pool.map(self.run_one, todo))
        return 0 if all(outcomes) else 1


def preflight(args: argparse.Namespace, arms: list[Json]) -> None:
    if sys.version_info < MIN_PYTHON:
        raise UsageError("Python %d.%d or later is required" % MIN_PYTHON)
    if args.dry_run:
        return
    if not shutil.which(str(args.claude)):
        raise UsageError("claude CLI not found: %s" % args.claude)
    if not shutil.which("git"):
        raise UsageError("git not found")
    ancestors = instruction_ancestors(Path(tempfile.gettempdir()) / "lt-ws")
    if ancestors:
        raise UsageError(
            "instruction files above the temp directory would load into every run: %s"
            % ", ".join(ancestors)
        )
    if platform.system() != "Linux":
        raise UsageError(
            "grading runs under bubblewrap, so the runner needs Linux or WSL"
        )
    missing = [b for b in ("bwrap", "socat") if not shutil.which(b)]
    if missing:
        raise UsageError(
            "the run and grading sandboxes need %s; refusing to run"
            % ", ".join(missing)
        )
    probe = subprocess.run(  # noqa: S603
        [str(shutil.which("bwrap")), "--unshare-all", "--ro-bind", "/", "/", "true"],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    if probe.returncode != 0:
        raise UsageError(
            "bubblewrap cannot start a sandbox here (%s); refusing to grade unsandboxed"
            % (probe.stderr.strip() or "exit %d" % probe.returncode)
        )


def parse_args(argv: list[str] | None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=(__doc__ or "").split("\n\n")[0])
    parser.add_argument("--arm", required=True, help="arm JSON file")
    parser.add_argument("--pair", help="second arm JSON file, run in the same pass")
    parser.add_argument(
        "--out", required=True, help="results root; each arm writes <out>/<arm name>/"
    )
    parser.add_argument("--reps", type=int, default=1)
    parser.add_argument(
        "--tasks", help="comma-separated task ids (default: every task)"
    )
    parser.add_argument(
        "--order", choices=("interleave", "blocked"), default="interleave"
    )
    parser.add_argument("--concurrency", type=int, default=1)
    parser.add_argument("--claude", default="claude", help="claude executable")
    parser.add_argument("--keep-workspaces", action="store_true")
    parser.add_argument(
        "--no-usage-text", action="store_true", help="skip the /usage resume call"
    )
    parser.add_argument(
        "--dry-run", action="store_true", help="print the planned commands; run nothing"
    )
    args = parser.parse_args(argv)
    if args.reps < 1 or args.concurrency < 1:
        parser.error("--reps and --concurrency must be at least 1")
    args.out = str(Path(str(args.out)).resolve())
    return args


def print_plan(args: argparse.Namespace, jobs: list[Job]) -> None:
    for arm, task, rep in jobs:
        log = (
            Path(str(args.out))
            / str(arm["name"])
            / "runs"
            / ("%s-r%d" % (task["id"], rep))
        )
        settings = isolation_settings(arm, log / "instructions.jsonl")
        prompt = "<prompt.md of %s>" % task["id"]
        cmd = claude_command(str(args.claude), arm, task, prompt, settings)
        plan: Json = {"arm": arm["name"], "prompt_id": task["id"], "rep": rep}
        plan.update(timeout_s=task.get("timeout_s", 2700), command=cmd)
        print(json.dumps(plan))


def main(argv: list[str] | None = None) -> int:
    try:
        args = parse_args(argv)
        arms = [load_arm(str(args.arm))] + (
            [load_arm(str(args.pair))] if args.pair else []
        )
        if len({a["name"] for a in arms}) != len(arms):
            raise UsageError("the two arms share a name")
        selected = str(args.tasks).split(",") if args.tasks else None
        tasks = list_tasks(selected)
        preflight(args, arms)
    except (UsageError, ValueError, OSError) as exc:
        print("run_arm: %s" % exc, file=sys.stderr)
        return 2
    jobs = plan_jobs(arms, tasks, int(args.reps), str(args.order))
    if args.dry_run:
        print_plan(args, jobs)
        return 0
    try:
        return Runner(args, arms).run(jobs)
    except UsageError as exc:
        print("run_arm: %s" % exc, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
