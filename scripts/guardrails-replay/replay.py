#!/usr/bin/env python3
"""Judge tool calls with one or two builds of the guardrails plugin. No judged call is ever run.

The hooks run in a container without network, host folders or credentials. This checkout's own
assembler puts a build together on the host; of the build itself it only copies files.
Recorded calls are private: results go only to the ignored folder .work/guardrails-replay.
pwsh is not in the image because no hook starts it. GitHub cannot be reached, so a call that a
guard must ask it about (a merge, for example) counts as "did not run", unless the guard refuses it.
So does a call in a repository outside the home folder, which the container does not rebuild.
"""

from __future__ import annotations

import argparse
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
from collections import Counter
from datetime import UTC, datetime
from functools import cache
from pathlib import Path
from posixpath import join, normpath
from typing import Any

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
OUT = REPO / ".work/guardrails-replay"
MADE_UP = HERE / "made-up-calls.jsonl"
IMAGE = "guardrails-replay-box"
SOURCES = ("lib", "scripts/*.txt", "docs/contracts", "plugins/guardrails")
PIN = "shared-files.json"
BUNDLE_INPUTS = (PIN, "package.json")
TOOLS = re.compile(
    "Bash|PowerShell|Write|Edit|NotebookEdit|Monitor|Artifact|mcp__.+", re.DOTALL
)
TMP = "/tmp"  # noqa: S108  # false-positive: names a folder inside the container, never a file made here
VALUE = r"""(?:"[^"]*"|'[^']*'|[^\s;&|"'])+"""
MOVE = re.compile(
    rf"(?:\b(?:cd|env -C) |\bgit(?: -c {VALUE}| -[pP]| --[\w-]+(?:={VALUE})?)* -C "
    r"|--(?:git-dir|work-tree)[ =])([^\s;&|)]+)"
)
SPLIT = "{+}"
WARNING = (
    "PRIVATE: recorded calls can hold secrets and names. Do not commit or post them:"
)

Call = dict[str, Any]
Result = tuple[str | None, float]


def output(*argv: str | Path, sent: bytes | None = None) -> bytes:
    done = subprocess.run(  # noqa: S603  # false-positive: argument list, no shell; only git, bash and docker with arguments named in this file
        argv, check=True, input=sent, stdout=subprocess.PIPE
    )
    return done.stdout


def prepare_build(work: Path) -> None:
    if not (work / PIN).exists():
        return
    # Invariant: a replay never executes the build's launcher or downloads a tool it chose.
    manifest = json.loads((work / PIN).read_bytes())
    trusted = json.loads((REPO / PIN).read_bytes())
    output("git", "init", "-q", "--template=", work)
    output("git", "-C", work, "add", "-f", "plugins/guardrails")
    if manifest == trusted:
        output("sh", REPO / "scripts/prepare-shared-files.sh")
        for home in trusted["homes"]:
            shutil.copytree(REPO / home["to"], work / home["to"])
        return
    if any(
        home["repository"] != trusted["tool"]["repository"]
        for home in manifest["homes"]
    ):
        raise ValueError(
            "Replay requires a trusted shared-files tool and standards home"
        )
    manifest["tool"] = trusted["tool"]
    (work / PIN).write_text(json.dumps(manifest))
    (work / ".gitignore").write_text("/.shared-files/\n")
    launcher = "shared-files.mjs"
    shutil.copyfile(REPO / launcher, work / launcher)
    output("node", work / launcher)


def build_folder(build: str, work: Path) -> Path:
    given = Path(build)
    if (given / "hooks/run-guards.sh").exists():
        return given
    if given.is_dir():
        listed = ("git", "-C", given, "ls-files", "-coz", "--exclude-standard")
        names = output(*listed, "--", *SOURCES, *BUNDLE_INPUTS).decode().split("\0")
        packed = io.BytesIO()
        with tarfile.open(fileobj=packed, mode="w") as tar:
            for name in filter(None, names):
                if (given / name).exists():
                    tar.add(given / name, name)
        source = packed.getvalue()
    else:
        inputs = (
            output(
                "git",
                "-C",
                REPO,
                "ls-tree",
                "--name-only",
                "--end-of-options",
                build,
                "--",
                *BUNDLE_INPUTS,
            )
            .decode()
            .splitlines()
        )
        source = output(
            "git", "-C", REPO, "archive", "--end-of-options", build, *SOURCES, *inputs
        )
    with tarfile.open(fileobj=io.BytesIO(source)) as tar:
        tar.extractall(work, filter="data")
    prepare_build(work)
    assemble = ["bash", REPO / "scripts/assemble-plugins.sh", "--plugin", "guardrails"]
    output(*assemble, "--out-dir", "out", "--root", work)
    return work / "out/plugins/guardrails"


def read_made_up() -> tuple[list[Call], dict[str, Any]]:
    text = MADE_UP.read_text(encoding="utf-8").replace(SPLIT, "")
    given, *calls = (json.loads(line) for line in text.splitlines())
    return [{"cwd": given["cwd"], **call} for call in calls], given


def read_transcripts(folder: Path, since: str) -> list[Call]:
    calls: dict[str, Call] = {}
    for path in sorted(folder.rglob("*.jsonl")):
        if datetime.fromtimestamp(path.stat().st_mtime, UTC).isoformat() < since:
            continue
        with path.open(encoding="utf-8", errors="replace") as lines:
            for line in lines:
                if '"tool_use"' in line:
                    for call in calls_in(line, since):
                        calls.setdefault(json.dumps(call, sort_keys=True), call)
    return list(calls.values())


def calls_in(line: str, since: str) -> list[Call]:
    try:
        entry: dict[str, Any] = json.loads(line)
    except ValueError:
        return []
    if (entry.get("timestamp") or "") < since:
        return []
    message: dict[str, Any] = entry.get("message") or {}
    content = message.get("content")
    blocks: list[dict[str, Any]] = [] if isinstance(content, str) else content or []
    return [
        {
            "tool": block["name"],
            "cwd": entry.get("cwd") or TMP,
            "input": block.get("input") or {},
        }
        for block in blocks
        if block.get("type") == "tool_use" and TOOLS.fullmatch(block.get("name") or "")
    ]


def subject(call: Call) -> str:
    keys = ("command", "file_path", "notebook_path")
    found = (call["input"].get(key) for key in keys)
    return next((text for text in found if text and isinstance(text, str)), "")


def words(text: str, home: str) -> list[str]:
    text = re.sub(r"~(?=/)|\$HOME\b|\$\{HOME\}", home, text)
    return re.findall(r"[\w.@%+,/-]{1,200}", text)


def inside(paths: set[str], home: str) -> set[str]:
    return {
        path
        for path in (normpath(p).rstrip(".") for p in paths)
        if path.startswith((f"{home}/", f"{TMP}/")) and "/.git/" not in f"{path}/"
    }


def bases(call: Call, home: str) -> list[str]:
    found = [call["cwd"]]
    command = subject(call)
    for target in MOVE.findall(command):
        for folder in words(target, home)[:1]:
            path = folder if folder[0] == "/" else f"{found[-1]}/{folder}"
            found.append(path.removesuffix("/.git"))
    return found


def folders(call: Call, home: str) -> set[str]:
    text = subject(call)
    full = {word for word in words(text, home) if word[0] == "/"}
    return inside(full | set(bases(call, home)), home)


def mentioned(call: Call, home: str, part: str = "") -> set[str]:
    text = part or subject(call)
    relative = [f"{base}/" for base in bases(call, home)]
    found: set[str] = set()
    for word in words(text, home):
        starts = [""] if word[0] == "/" else relative
        found |= {f"{start}{word}" for start in starts}
    return inside(found, home)


def reachable(path: Path) -> bool:
    try:
        path.stat()
    except (OSError, ValueError):
        return False
    return True


def lost(call: Call, home: str) -> bool:
    """Whether the call depends on a folder that the container does not rebuild."""
    named = [] if "command" in call["input"] else [join(call["cwd"], subject(call))]
    outside = [
        Path(path)
        for path in map(normpath, bases(call, home) + named)
        if not f"{path}/".startswith((f"{home}/", f"{TMP}/"))
    ]
    if any(reachable(f / ".git") for p in outside for f in (p, *p.parents)):
        return True
    cwd = Path(normpath(call["cwd"]))
    return cwd in outside and not reachable(cwd)


@cache
def names_in(folder: str) -> frozenset[str]:
    try:
        return frozenset(path.name for path in Path(folder).iterdir())
    except OSError:
        return frozenset()


def present(call: Call, home: str) -> set[str]:
    files = (
        mentioned(call, home)
        if call["tool"] in ("Edit", "NotebookEdit")
        else set[str]()
    )
    command = subject(call)
    for moved in re.findall(r"\bmv\s+(?:-\S+\s+)*((?:[^\s;|&]+\s+)+)[^\s;|&]", command):
        files |= {p for p in mentioned(call, home, moved) if Path(p).suffix}
    for path in mentioned(call, home):
        folder, _, name = path.rpartition("/")
        if name in names_in(folder):
            files.add(f"{path}/keep.txt" if Path(path).is_dir() else path)
    return files


def repositories(paths: set[str], home: str) -> tuple[set[str], dict[str, str]]:
    clones: set[str] = set()
    trees: dict[str, str] = {}
    folders = {str(f) for p in paths for f in (Path(p), *Path(p).parents)}
    for folder in (f for f in folders if f.startswith(f"{home}/")):
        mark = Path(folder, ".git")
        if mark.is_dir():
            clones.add(folder)
        elif mark.is_file():
            text = mark.read_text(encoding="utf-8")
            main, linked, _ = text.partition("/.git/worktrees/")
            if linked:
                trees[folder] = main.removeprefix("gitdir: ")
    clones |= {main for main in trees.values() if main.startswith(f"{home}/")}
    return clones, {t: main for t, main in trees.items() if main in clones}


def gone_repositories(
    paths: set[str], home: str, clones: set[str], trees: dict[str, str]
) -> None:
    text = "".join(f"{path}/\n" for path in sorted(paths))
    name = r"[\w-][\w.-]*"
    root = re.escape(home)
    for top in re.findall(rf"^({root}/(?:.+/)?github\.com/{name}/{name})/", text, re.M):
        if top not in trees:
            clones.add(top)
    by_name = {Path(clone).name: clone for clone in sorted(clones)}
    layout = rf"^({root}/worktrees/({name}))/({name})?"
    for top, first, second in re.findall(layout, text, re.M):
        tree = top
        if first in by_name:
            if not second:
                continue
            tree = f"{top}/{second}"
        near = [n for n in by_name if first == n or first.startswith(f"{n}-")]
        if by_name and not any(f"{tree}/".startswith(f"{t}/") for t in trees):
            trees[tree] = by_name[max(near, key=len) if near else min(by_name)]
    inside = rf"^((.+)/\.claude/worktrees/{name})/"
    for tree, main in re.findall(inside, text, re.M):
        if main in clones:
            trees.setdefault(tree, main)


def make_setting(calls: list[Call], given: dict[str, Any]) -> dict[str, Any]:
    home = given.get("home") or str(Path.home())
    paths = {path for call in calls for path in folders(call, home)}
    files = {path for call in calls for path in present(call, home)}
    files |= {f"{call['cwd']}/keep.txt" for call in calls if call["cwd"][0] == "/"}
    clones, trees = repositories(paths, home)
    gone_repositories(paths, home, clones, trees)
    try:
        user = Path(home, ".claude/settings.json").read_text(encoding="utf-8")
        directories = json.loads(user)["permissions"]["additionalDirectories"]
    except (OSError, ValueError, KeyError):
        directories = ["~/worktrees"]
    return {
        "home": home,
        "clones": sorted(clones),
        "trees": trees,
        "files": sorted(files),
        "directories": directories,
        "dirty": given.get("dirty", []),
        "calls": [
            {
                **{k: call[k] for k in ("tool", "cwd", "input")},
                "lost": lost(call, home),
            }
            for call in calls
        ],
    }


def box(home: str, jobs: int) -> list[str]:
    tmpfs = [
        f"{TMP}:size=1g,mode=1777",
        f"{home}:size=2g,mode=1777",
        "/opt:size=512m,mode=1777",
    ]
    argv = ["docker", "run", "--rm", "--interactive", "--init", "--network", "none"]
    argv += ["--log-driver", "none"]
    argv += ["--read-only", "--cap-drop", "ALL", "--security-opt", "no-new-privileges"]
    argv += ["--user", "1000:1000", "--pids-limit", "2048", "--memory", "6g"]
    argv += ["--cpus", str(jobs), *(word for t in tmpfs for word in ("--tmpfs", t))]
    judge = (HERE / "judge.py").read_text(encoding="utf-8")
    return [*argv, IMAGE, "python3", "-I", "-c", judge, str(jobs)]


def run_box(build: Path, setting: dict[str, Any], jobs: int) -> list[Result]:
    sent = io.BytesIO()
    with tarfile.open(fileobj=sent, mode="w") as tar:
        tar.add(build, "guardrails")
        text = json.dumps(setting).encode()
        entry = tarfile.TarInfo("setting.json")
        entry.size = len(text)
        tar.addfile(entry, io.BytesIO(text))
    return json.loads(output(*box(setting["home"], jobs), sent=sent.getvalue()))


def state(reason: str | None) -> str:
    if not reason:
        return "allow"
    return "refuse" if re.search("^REFUSED ", reason, re.M) else "not run"


def groups(reason: str | None) -> set[str]:
    heads = re.findall(r"^(?:REFUSED |NOT RUN |BLOCKED: ).*", reason or "", re.M)
    plain = (re.sub(r"^REFUSED (BLOCKED: )?|^BLOCKED: ", "", head) for head in heads)
    masked = (re.sub(r"'[^']*'|\([^)]*\)?|\S*/\S*|\d+", "_", head) for head in plain)
    return {head[:100] for head in masked}


def told(index: int, call: Call, reason: str | None) -> str:
    text = call["input"].get("command") or json.dumps(call["input"])
    return (
        f"[{index}] {call['tool']} in {call['cwd']}\n{text}\n=> {reason or 'allowed'}\n"
    )


def summary(
    names: list[str], calls: list[Call], results: list[list[Result]]
) -> list[str]:
    lines = [f"{len(calls)} calls", "refused  did not run  slowest  build"]
    states = [[state(reason) for reason, _ in result] for result in results]
    for name, found, result in zip(names, states, results, strict=True):
        slowest = max((seconds for _, seconds in result), default=0)
        counts = f"{found.count('refuse'):7}  {found.count('not run'):11}"
        lines.append(f"{counts}  {slowest:5.1f} s  {name}")
    if len(names) == 2:
        for (old, new), count in sorted(Counter(zip(*states, strict=True)).items()):
            if old != new:
                lines.append(f"{count} calls changed from {old} to {new}")
    counted = [Counter(g for r, _ in result for g in groups(r)) for result in results]
    lines.append("largest groups, calls per build:")
    for group, _ in sum(counted, Counter[str]()).most_common(20):
        lines.append(" ".join(f"{count[group]:6}" for count in counted) + f"  {group}")
    return lines


def unwanted(calls: list[Call], result: list[Result]) -> list[str]:
    lines: list[str] = []
    for index, (call, (reason, _)) in enumerate(zip(calls, result, strict=True)):
        if call.get("want", state(reason)) != state(reason):
            text = call["input"].get("command") or json.dumps(call["input"])
            verdicts = f"want {call['want']}, got {state(reason)}"
            lines.append(
                f"[{index}] {verdicts}: {text[:160]!r} ({call.get('why', '')})"
            )
    return lines


def details(calls: list[Call], results: list[list[Result]]) -> list[str]:
    lines = ["CHANGED CALLS"]
    if len(results) == 2:
        for index, (call, (old, _), (new, _)) in enumerate(
            zip(calls, *results, strict=True)
        ):
            if state(old) != state(new):
                lines += [f"before: {old or 'allowed'}", told(index, call, new)]
    lines.append("CALLS THAT THE LAST BUILD DOES NOT ALLOW")
    for index, (call, (reason, _)) in enumerate(zip(calls, results[-1], strict=True)):
        if reason:
            lines.append(told(index, call, reason))
    return lines


def options() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    build = (
        "a git ref, a checkout, or an installed plugin folder; give two to compare them"
    )
    parser.add_argument("build", nargs="+", help=build)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument(
        "--transcripts", type=Path, help="folder with Claude Code transcripts"
    )
    calls = (
        "JSON list of {tool, cwd, input}; a call with want (allow, refuse) is checked"
    )
    source.add_argument("--calls", type=Path, help=calls)
    made_up = "judge the made-up calls next to this script"
    source.add_argument("--made-up", action="store_true", help=made_up)
    since = (
        "with --transcripts: only calls from this UTC time on, such as 2026-12-24T08:00"
    )
    parser.add_argument("--since", default="", help=since)
    parser.add_argument("--jobs", type=int, default=4, help="processor cores to use")
    chosen = parser.parse_args()
    if len(chosen.build) > 2:
        parser.error("give one or two builds")
    if chosen.transcripts and not chosen.transcripts.is_dir():
        parser.error(f"no such folder: {chosen.transcripts}")
    return chosen


def main() -> None:
    chosen = options()
    output("git", "-C", REPO, "check-ignore", "-q", OUT)
    given: dict[str, Any] = {}
    if chosen.transcripts:
        calls = read_transcripts(chosen.transcripts, chosen.since)
    elif chosen.calls:
        calls = json.loads(chosen.calls.read_text(encoding="utf-8"))
    else:
        calls, given = read_made_up()
    if not calls:
        sys.exit("no calls found")
    setting = make_setting(calls, given)
    dockerfile = (HERE / "Dockerfile").read_bytes()
    output("docker", "build", "-q", "-t", IMAGE, "-", sent=dockerfile)
    results: list[list[Result]] = []
    for build in chosen.build:
        with tempfile.TemporaryDirectory(prefix="guardrails-replay.") as work:
            folder = build_folder(build, Path(work))
            results.append(run_box(folder, setting, chosen.jobs))
    lines = summary(chosen.build, calls, results)
    if any("want" in call for call in calls):
        wrong = unwanted(calls, results[-1])
        lines += [
            f"{len(wrong)} verdicts of the last build differ from the wanted one:",
            *wrong,
        ]
    os.umask(0o077)
    OUT.mkdir(parents=True, exist_ok=True)
    rows = [{**c, "found": found} for c, *found in zip(calls, *results, strict=True)]
    (OUT / "calls.json").write_text(json.dumps(rows), encoding="utf-8")
    report = "\n".join([WARNING, *lines, "", *details(calls, results)])
    (OUT / "report.txt").write_text(report, encoding="utf-8")
    print("\n".join(lines))
    print(f"{WARNING}\n{OUT}")


if __name__ == "__main__":
    main()
