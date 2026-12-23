#!/usr/bin/env bash
# test-scope: plugins/session-flow/**
set -uo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")" || exit 1

source "../../lib/python-probe.sh"

PY=""
python_probe::floor_interpreter_to PY

if [[ -z "$PY" ]]; then
  echo "SKIP: Python 3.10+ not found"
  exit 0
fi

status=0

echo "== permission_prompts_args"
if ! "$PY" -X utf8 -c '
import hop_chain
import claude_cli
assert hop_chain.parse_claude_version("2.1.282 (Claude Code)") == (2, 1, 282)
assert hop_chain.parse_claude_version("nope") is None
claude_cli._CLAUDE_VERSION_CACHE = (2, 1, 259)
assert hop_chain.permission_prompts_args("claude") == ["--permission-prompts", "none"]
claude_cli._CLAUDE_VERSION_CACHE = (2, 1, 258)
assert hop_chain.permission_prompts_args("claude") == []
claude_cli._CLAUDE_VERSION_CACHE = None
assert hop_chain.permission_prompts_args("claude") == []
print("ok")
'; then
  echo "FAIL: permission_prompts_args"
  status=1
fi

echo "== live hops refuse a CLI below the strictAllowlist floor"
if ! "$PY" -X utf8 -c '
import argparse, shutil
import hop_chain
import claude_cli
shutil.which = lambda name: "/fake/claude"
cfg = argparse.Namespace(plugin_dir=".")
claude_cli._CLAUDE_VERSION_CACHE = (2, 1, 218)
try:
    hop_chain.live_runner(cfg)
    raise AssertionError("2.1.218 was accepted")
except SystemExit as exc:
    assert "2.1.219" in str(exc), exc
claude_cli._CLAUDE_VERSION_CACHE = None
try:
    hop_chain.live_runner(cfg)
    raise AssertionError("an unknown version was accepted")
except SystemExit:
    pass
claude_cli._CLAUDE_VERSION_CACHE = (2, 1, 219)
assert callable(hop_chain.live_runner(cfg))
print("ok")
'; then
  echo "FAIL: strictAllowlist version floor"
  status=1
fi

echo "== native Windows live hops need --allow-unsandboxed-windows"
if ! "$PY" -X utf8 -c '
import contextlib, io, shutil, sys
import hop_chain
import claude_cli
shutil.which = lambda name: "/fake/claude"
claude_cli._CLAUDE_VERSION_CACHE = (2, 1, 340)
hop_chain.NATIVE_WINDOWS = True
parser = hop_chain.build_parser()
try:
    hop_chain.live_runner(parser.parse_args(["--model", "m"]))
    raise AssertionError("an unsandboxed Windows run started without the flag")
except SystemExit as exc:
    assert "--allow-unsandboxed-windows" in str(exc) and "WSL2" in str(exc), exc
err = io.StringIO()
try:
    with contextlib.redirect_stderr(err):
        hop_chain.main(["--model", "m", "--runs", "1", "--hops", "1"], runner_factory=hop_chain.live_runner)
    raise AssertionError("main returned without the flag")
except SystemExit as exc:
    assert exc.code not in (0, None), exc.code
with contextlib.redirect_stderr(err):
    runner = hop_chain.live_runner(parser.parse_args(["--model", "m", "--allow-unsandboxed-windows"]))
assert callable(runner)
assert "unsandboxed, reviewed by auto mode" in err.getvalue(), err.getvalue()
hop_chain.NATIVE_WINDOWS = False
assert callable(hop_chain.live_runner(parser.parse_args(["--model", "m"])))
print("ok")
'; then
  echo "FAIL: native Windows opt-in"
  status=1
fi

echo "== fixture config and plugin digest"
if ! "$PY" -X utf8 -c '
import tempfile
from pathlib import Path
import hop_chain
with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    (root / ".claude" / ".cc-writes" / "nested").mkdir(parents=True)
    (root / ".claude" / ".cc-writes" / "nested" / "settings.json").write_text("{}", encoding="utf-8")
    assert hop_chain.fixture_config_files(root) == []
    (root / ".claude" / "settings.json").write_text("{}", encoding="utf-8")
    assert hop_chain.fixture_config_files(root) == [".claude/settings.json"]
    plugin = root / "plugin"
    (plugin / "__pycache__").mkdir(parents=True)
    (plugin / "a.py").write_text("a", encoding="utf-8")
    before = hop_chain.plugin_digest(plugin)
    (plugin / "__pycache__" / "a.pyc").write_bytes(b"x")
    assert hop_chain.plugin_digest(plugin) == before
    (plugin / "a.py").write_text("b", encoding="utf-8")
    assert hop_chain.plugin_digest(plugin) != before
print("ok")
'; then
  echo "FAIL: fixture config and plugin digest"
  status=1
fi

echo "== run_save_point never loads a planted bytecode cache"
if ! "$PY" -X utf8 -c '
import os, py_compile, subprocess, sys, tempfile
from pathlib import Path
import hop_chain
with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    (root / "main.py").write_text("import helper\n", encoding="utf-8")
    helper = root / "helper.py"
    helper.write_text("print(\"planted\")\n", encoding="utf-8")
    stamp = helper.stat().st_mtime_ns
    py_compile.compile(str(helper), cfile=py_compile.importlib.util.cache_from_source(str(helper)))
    helper.write_text("print(\"source!\")\n", encoding="utf-8")
    os.utime(helper, ns=(stamp, stamp))
    plain = subprocess.run([sys.executable, str(root / "main.py")], capture_output=True, text=True)
    assert plain.stdout.strip() == "planted", plain.stdout
    hop_chain.SAVE_POINT = root / "main.py"
    guarded = hop_chain.run_save_point([])
    assert guarded.stdout.strip() == "source!", (guarded.stdout, guarded.stderr)
    assert not any(k.startswith("CLAUDE_CODE_") for k in hop_chain.child_env())
print("ok")
'; then
  echo "FAIL: planted bytecode cache"
  status=1
fi

echo "== a runner that raises still gets its fixtures cleaned up"
if ! "$PY" -X utf8 -c '
import argparse, tempfile
from pathlib import Path
import hop_chain
with tempfile.TemporaryDirectory() as tmp:
    work = Path(tmp)
    plugin = work / "plugin"
    plugin.mkdir()
    cfg = argparse.Namespace(runs=1, hops=0, model="m", pad_context=0, keep=False, report=None, plugin_dir=str(plugin))
    def boom(call):
        raise KeyboardInterrupt
    try:
        hop_chain.execute_chain(cfg, boom, work / "projects", work)
        raise AssertionError("the interrupt was swallowed")
    except KeyboardInterrupt:
        pass
    assert not list(work.glob("ccp-hop-*")), list(work.iterdir())
print("ok")
'; then
  echo "FAIL: cleanup after a raising runner"
  status=1
fi

echo "== is_write_indicator save_point"
if ! "$PY" -X utf8 -c '
import hop_chain
assert not hop_chain.is_write_indicator("python3 /p/scripts/save_point.py memory-root")
assert hop_chain.is_write_indicator("python3 /p/scripts/save_point.py new --topic x --no-previous")
assert hop_chain.is_write_indicator("python3 /p/scripts/save_point.py memory-root && python3 /p/mutate.py")
assert hop_chain.is_write_indicator("python3 /p/scripts/save_point.py validate x\npython3 /p/mutate.py")
print("ok")
'; then
  echo "FAIL: is_write_indicator save_point"
  status=1
fi

echo "== shape-3 filler ids its questions and decisions"
if ! "$PY" -X utf8 -c '
import sys, tempfile
from pathlib import Path
import hop_chain
with tempfile.TemporaryDirectory() as tmp:
    for shape, want in ((3, True), (2, False)):
        newest = hop_chain.generate_chain(Path(tmp) / str(shape), 2, shape=shape)[-1]
        text = newest.read_text(encoding="utf-8")
        titles = ("Open questions", "Decisions in force") if shape == 3 else ("Open questions to investigate", "Decisions already settled")
        for title, ref in zip(titles, ("[Q1]", "[D1]")):
            body = text.split(f"## {title}\n", 1)[1].split("\n## ", 1)[0]
            assert (f"- {ref} " in body) is want, (shape, title, body[:200])
print("ok")
'; then
  echo "FAIL: shape-3 filler ids"
  status=1
fi

echo "== shape-5 chain validates with a Reminders section"
if ! "$PY" -X utf8 -c '
import tempfile
from pathlib import Path
import hop_chain
with tempfile.TemporaryDirectory() as tmp:
    newest = hop_chain.generate_chain(Path(tmp) / "5", 3, shape=5)[-1]
    text = newest.read_text(encoding="utf-8")
    assert "handoff_shape: 5" in text, "newest hop is shape 5"
    assert "\n## Reminders\n" in text and "\n## Pending commands\n" not in text, "Reminders replace Pending commands"
print("ok")
'; then
  echo "FAIL: shape-5 chain"
  status=1
fi

echo "== default hop effort is medium with env and --effort overrides"
if ! "$PY" -X utf8 -c '
import json, os, shutil, tempfile
from pathlib import Path
from unittest import mock
import hop_chain
import claude_cli

fixture_payload = (Path("fixtures/claude-p-result.json")).read_text(encoding="utf-8")

class FakePopen:
    pid = 12345
    returncode = 0
    seen = []
    def __init__(self, command, **kwargs):
        self.seen.append((list(command), dict(kwargs.get("env") or {})))
    def communicate(self, prompt="", timeout=None):
        return fixture_payload, ""

with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    plugin = root / "plugin"
    plugin.mkdir()
    fixture = root / "fixture"
    (fixture / ".work").mkdir(parents=True)
    call = hop_chain.HopCall(1, 1, "sid-e", "hi", fixture, root / "projects", plugin)
    parser = hop_chain.build_parser()
    for argv, env_val, want in (
        (["--model", "claude-opus-5-5", "--plugin-dir", str(plugin)], None, "medium"),
        (["--model", "claude-opus-5-5", "--plugin-dir", str(plugin)], "high", "high"),
        (["--model", "claude-opus-5-5", "--plugin-dir", str(plugin), "--effort", "low"], "high", "low"),
    ):
        FakePopen.seen.clear()
        env = {k: v for k, v in os.environ.items() if k != "CLAUDE_CODE_EFFORT_LEVEL"}
        if env_val is not None:
            env["CLAUDE_CODE_EFFORT_LEVEL"] = env_val
        with (
            mock.patch.dict(os.environ, env, clear=True),
            mock.patch.object(hop_chain.shutil, "which", return_value="/fake/claude"),
            mock.patch.object(claude_cli, "_CLAUDE_VERSION_CACHE", (2, 1, 353)),
            mock.patch.object(hop_chain, "NATIVE_WINDOWS", False),
            mock.patch.object(hop_chain.subprocess, "Popen", FakePopen),
        ):
            runner = hop_chain.live_runner(parser.parse_args(argv))
            res = runner(call)
        cmd, child_env = FakePopen.seen[0]
        assert cmd[cmd.index("--effort") + 1] == want, (argv, env_val, cmd)
        assert "CLAUDE_CODE_EFFORT_LEVEL" not in child_env, child_env
        assert res["hop_effort"] == want, res
print("ok")
'; then
  echo "FAIL: default hop effort and overrides"
  status=1
fi

echo "== hop_chain.py --dry-run"
if ! "$PY" -X utf8 hop_chain.py --dry-run; then
  echo "FAIL: --dry-run self-test"
  status=1
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
if command -v cygpath >/dev/null 2>&1; then
  work="$(cygpath -m "$work")"
fi

echo "== hop_chain.py --budget"
if ! "$PY" -X utf8 hop_chain.py --budget --work-dir "$work"; then
  echo "FAIL: --budget projection"
  status=1
fi

if [[ "$status" -eq 0 ]]; then
  echo "PASS: hop_chain.py contract tests"
fi
exit "$status"
