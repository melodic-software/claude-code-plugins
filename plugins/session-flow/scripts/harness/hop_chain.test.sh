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

check() {
  local title="$1" label="$2"
  shift 2
  echo "== $title"
  if ! "$PY" -X utf8 "$@"; then
    echo "FAIL: $label"
    status=1
  fi
}

check "permission_prompts_args" "permission_prompts_args" -c '
import hop_chain
import claude_cli
assert claude_cli.parse_claude_version("2.1.282 (Claude Code)") == (2, 1, 282)
assert claude_cli.parse_claude_version("nope") is None
claude_cli._CLAUDE_VERSION_CACHE = (2, 1, 259)
assert hop_chain.permission_prompts_args("claude") == ["--permission-prompts", "none"]
claude_cli._CLAUDE_VERSION_CACHE = (2, 1, 258)
assert hop_chain.permission_prompts_args("claude") == []
claude_cli._CLAUDE_VERSION_CACHE = None
assert hop_chain.permission_prompts_args("claude") == []
print("ok")
'

check "live hops refuse a CLI below the strictAllowlist floor" "strictAllowlist version floor" -c '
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
'

check "native Windows live hops need --allow-unsandboxed-windows" "native Windows opt-in" -c '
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
'

check "fixture config and plugin digest" "fixture config and plugin digest" -c '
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
'

check "run_save_point never loads a planted bytecode cache" "planted bytecode cache" -c '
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
'

check "a runner that raises still gets its fixtures cleaned up" "cleanup after a raising runner" -c '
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
'

check "is_write_indicator save_point" "is_write_indicator save_point" -c '
import hop_chain
assert not hop_chain.is_write_indicator("python3 /p/scripts/save_point.py memory-root")
assert hop_chain.is_write_indicator("python3 /p/scripts/save_point.py new --topic x --no-previous")
assert hop_chain.is_write_indicator("python3 /p/scripts/save_point.py memory-root && python3 /p/mutate.py")
assert hop_chain.is_write_indicator("python3 /p/scripts/save_point.py validate x\npython3 /p/mutate.py")
print("ok")
'

check "shape-3 filler ids its questions and decisions" "shape-3 filler ids" -c '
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
'

check "shape-5 chain validates with a Reminders section" "shape-5 chain" -c '
import tempfile
from pathlib import Path
import hop_chain
with tempfile.TemporaryDirectory() as tmp:
    newest = hop_chain.generate_chain(Path(tmp) / "5", 3, shape=5)[-1]
    text = newest.read_text(encoding="utf-8")
    assert "handoff_shape: 5" in text, "newest hop is shape 5"
    assert "\n## Reminders\n" in text and "\n## Pending commands\n" not in text, "Reminders replace Pending commands"
print("ok")
'

check "hop_chain.py --dry-run" "--dry-run self-test" hop_chain.py --dry-run

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
if command -v cygpath >/dev/null 2>&1; then
  work="$(cygpath -m "$work")"
fi

check "hop_chain.py --budget" "--budget projection" hop_chain.py --budget --work-dir "$work"

if [[ "$status" -eq 0 ]]; then
  echo "PASS: hop_chain.py contract tests"
fi
exit "$status"
