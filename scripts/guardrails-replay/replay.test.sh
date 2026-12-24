#!/usr/bin/env bash
# test-scope: scripts/guardrails-replay/* scripts/assemble-plugins.sh scripts/plugin-bundles/* scripts/*.txt
# test-scope: lib/* docs/contracts/* plugins/guardrails/*
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG GIT_INDEX_FILE

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/test-harness.sh
. "$HERE/../lib/test-harness.sh"
# shellcheck source=../lib/python-probe.sh
. "$HERE/../lib/python-probe.sh"
PYTHON=""
python_probe::require_repo_python_to PYTHON replay.test.sh
WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT

run() {
  "$PYTHON" -I - "$HERE" "$WORK" <<'PY'
import json, sys
from pathlib import Path
here, work = sys.argv[1:]
sys.path.insert(0, here)
import judge, replay
home = f"{work}/home"
cwd = f"{home}/repos/github.com/example-org/demo"
Path(work, "build").mkdir()
build = replay.build_folder(str(replay.REPO), Path(work, "build"))
commands = (f"touch {work}/planted", f"touch {work}/planted; rm -rf /", f"$(touch {work}/planted)")
calls = [{"tool": "Bash", "cwd": cwd, "input": {"command": c}} for c in commands]
setting = replay.make_setting(calls, {"home": home})
judge.prepare(setting, f"{work}/seed")
print(*(replay.state(reason) for reason, _ in judge.judge_all(setting, str(build), 3)))
PY
}

got="$(run)"
if [[ "$got" == "allow refuse "* ]]; then ok "the plugin judges planted commands"; else bad "the plugin judges planted commands" "$got"; fi
if [[ ! -e "$WORK/planted" ]]; then ok "no planted command ran"; else bad "a planted command ran"; fi

test_harness::report
