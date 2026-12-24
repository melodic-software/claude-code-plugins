"""Runs in the sealed container. A judged call reaches the hooks as JSON on standard input and is never run."""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
import tarfile
import time
from concurrent.futures import ThreadPoolExecutor
from itertools import count, repeat
from pathlib import Path
from typing import Any

TMP = "/tmp"  # noqa: S108  # false-positive: names a folder inside the container, never a file made here
SEED = {
    ".gitignore": ".work/\n.claude/worktrees/\nnode_modules/\ndist/\n.dist/\nbuild/\n.venv/\n__pycache__/\n",
    "README.md": "readme\n",
    "a.txt": "a\n",
    "docs/a.md": "a\n",
    "src/a.js": "a\n",
    "sub/a.txt": "a\n",
}
UNCHECKED = re.compile(r"did not run|\bunchecked\b|\bnot checked\b|without that check")
IGNORED = (".work/notes.md", "node_modules/a/index.js", "dist/a.js", "build/a.o")


def git(*args: str) -> None:
    env = {
        "PATH": os.environ["PATH"],
        "GIT_CONFIG_GLOBAL": os.devnull,
        "GIT_CONFIG_NOSYSTEM": "1",
    }
    who = ["-c", "user.name=t", "-c", "user.email=t@example.invalid"]
    done = subprocess.run(  # noqa: S603  # false-positive: argument list, no shell; only git, on folders this file makes
        ["git", *who, *args],  # noqa: S607  # false-positive: the image fixes the PATH
        env=env,
        check=False,
        capture_output=True,
        text=True,
    )
    if done.returncode:
        print(f"not made: git {args}: {done.stderr or done.stdout}", file=sys.stderr)


def write(path: str, text: str = "") -> None:
    target = Path(path)
    text = text or ("{}\n" if target.suffix == ".json" else "")
    if target.exists():
        return
    try:
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text, encoding="utf-8")
    except OSError as error:
        print(f"not made: {path}: {error.strerror}", file=sys.stderr)


def commit(top: str, message: str) -> None:
    git("-C", top, "add", "-A")
    git("-C", top, "commit", "-q", "--allow-empty", "-m", message)


def clone(seed: str, top: str) -> None:
    owner, name = Path(top).parts[-2:]
    git("clone", "-q", seed, top)
    url = f"https://github.com/{owner}/{name}.git"
    git("-C", top, "remote", "set-url", "origin", url)
    for name in IGNORED:
        write(f"{top}/{name}")


def prepare(setting: dict[str, Any], seed: str) -> None:
    settings = {"permissions": {"additionalDirectories": setting["directories"]}}
    write(f"{setting['home']}/.claude/settings.json", json.dumps(settings))
    for name, text in SEED.items():
        write(f"{seed}/{name}", text)
    git("init", "-q", "-b", "main", seed)
    commit(seed, "one")
    commit(seed, "two")
    trees = setting["trees"]
    clones = sorted(setting["clones"], key=len)
    nested = [c for c in clones if any(c.startswith(f"{t}/") for t in trees)]
    for top in clones:
        if top not in nested:
            clone(seed, top)
    for top, main in sorted(trees.items()):
        branch = re.sub(r"\W+", "-", top).strip("-")
        git("-C", main, "worktree", "add", "-q", "-b", branch, top)
    for top in nested:
        clone(seed, top)
    for path in setting["files"]:
        write(path)
    for top in [*trees, *clones]:
        commit(top, "files")
    for top in setting["dirty"]:
        Path(top, "a.txt").write_text("changed\n", encoding="utf-8")
        write(f"{top}/new.txt")


def applies(matcher: str, tool: str) -> bool:
    if re.fullmatch(r"[\w|]*", matcher):
        return not matcher or tool in matcher.split("|")
    return re.search(matcher, tool) is not None


def verdict(code: int, out: str, err: str) -> str | None:
    if code == 2:
        return "REFUSED " + (err.strip() or "exit 2")
    if re.search(r'"permissionDecision"\s*:\s*"(deny|ask)"', out):
        return f"REFUSED {json.loads(out)['hookSpecificOutput']['permissionDecisionReason']}"
    if code or UNCHECKED.search(out + err):
        return f"NOT RUN exit {code}: {(err + out).strip()}"
    return None


def judge(
    index: int, call: dict[str, Any], rows: list[dict[str, Any]], root: str, home: str
) -> tuple[str | None, float]:
    cwd = call["cwd"]
    if call.get("lost") or not Path(cwd).is_dir():
        return "NOT RUN the container does not hold the folder of this call", 0.0
    payload = {
        "hook_event_name": "PreToolUse",
        "session_id": f"replay-{index}",
        "permission_mode": "auto",
        "cwd": cwd,
        "tool_name": call["tool"],
        "tool_input": call["input"],
    }
    env = {
        "PATH": os.environ["PATH"],
        "LANG": "C.UTF-8",
        "HOME": home,
        "TMPDIR": TMP,
        "CLAUDE_PLUGIN_ROOT": root,
        "CLAUDE_PLUGIN_DATA": f"{home}/.claude/plugins/data/guardrails",
        "CLAUDE_PROJECT_DIR": cwd,
    }
    found: list[str] = []
    start = time.monotonic()
    for row in rows:
        if not applies(row.get("matcher", ""), call["tool"]):
            continue
        for hook in row["hooks"]:
            argv = ["bash", "-c", hook["command"]]
            if hook.get("args"):
                argv = [hook["command"], *hook["args"]]
                argv = [a.replace("${CLAUDE_PLUGIN_ROOT}", root) for a in argv]
            try:
                done = subprocess.run(  # noqa: S603  # false-positive: runs the hook the plugin names; the judged call is only its standard input
                    argv,
                    input=json.dumps(payload),
                    text=True,
                    errors="replace",
                    capture_output=True,
                    env=env,
                    cwd=cwd,
                    timeout=hook.get("timeout", 60),
                    check=False,
                )
            except subprocess.TimeoutExpired:
                found.append("NOT RUN timeout")
                continue
            said = verdict(done.returncode, done.stdout, done.stderr)
            if said:
                found.append(said)
    return "\n".join(found) or None, round(time.monotonic() - start, 2)


def judge_all(
    setting: dict[str, Any], root: str, jobs: int
) -> list[tuple[str | None, float]]:
    hooks = json.loads(Path(root, "hooks/hooks.json").read_text(encoding="utf-8"))
    rows, home = hooks["hooks"]["PreToolUse"], setting["home"]
    with ThreadPoolExecutor(jobs) as pool:
        same = (repeat(rows), repeat(root), repeat(home))
        return list(pool.map(judge, count(), setting["calls"], *same))


def main() -> None:
    with tarfile.open(fileobj=sys.stdin.buffer, mode="r|") as sent:
        sent.extractall("/opt", filter="data")
    setting = json.loads(Path("/opt/setting.json").read_text(encoding="utf-8"))
    prepare(setting, "/opt/seed")
    json.dump(judge_all(setting, "/opt/guardrails", int(sys.argv[1])), sys.stdout)


if __name__ == "__main__":
    main()
