#!/usr/bin/env bash
# test-scope: plugins/harness-ops/skills/audit-performance/scripts/test_audit_performance.py plugins/harness-ops/skills/audit-performance/scripts/test_audit_performance_handoff.py
# test-scope: docs/contracts/candidate-handoff/candidate-handoff.schema.json
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/harness-ops/lib/python-probe.sh
source "${SCRIPT_DIR%/*/*/*}/lib/python-probe.sh"

ENGINE="$SCRIPT_DIR/audit_performance.py"
FLOOR=""
python_probe::floor_to FLOOR "$ENGINE"
if [[ -z "$FLOOR" ]]; then
  echo "FAIL: could not parse MIN_PYTHON from $ENGINE" >&2
  exit 1
fi

PYTHON=""
python_probe::interpreter_to PYTHON
if [[ -z "$PYTHON" ]]; then
  echo "SKIP: Python ${FLOOR}+ not found" >&2
  exit 0
fi

FLOOR_MET=""
python_probe::floor_met_to FLOOR_MET "$PYTHON" "$FLOOR"
if [[ -z "$FLOOR_MET" ]]; then
  echo "SKIP: Python ${FLOOR}+ required" >&2
  exit 0
fi

if [[ "${CI_SKIP_PYTHON_UNIT:-}" != "1" ]]; then
  (cd "$SCRIPT_DIR" && "$PYTHON" -m unittest -v test_audit_performance test_audit_performance_handoff)
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/root/plugins"
cat >"$WORK/root/settings.json" <<'JSON'
{
  "env": {"CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH": "5"},
  "statusLine": {"type": "command", "command": "bash line.sh", "refreshInterval": 2},
  "hooks": {
    "Stop": [{"hooks": [{"type": "command", "command": "bash stop.sh"}]}],
    "PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "pre.sh"}]}],
    "PostToolUse": [{"matcher": "Write|Edit", "hooks": [
      {"type": "command", "command": "fmt.sh", "if": "Edit(*.md)"},
      {"type": "command", "command": "wide.sh", "if": "Edit(*.{md,mdc})"}
    ]}],
    "PermissionDenied": [{"hooks": [{"type": "command", "command": "deny.sh"}]}]
  }
}
JSON

REPORT="$WORK/report.json"
"$PYTHON" "$ENGINE" --root "$WORK/root" --skip-processes --spawn-samples 1 >"$REPORT"

"$PYTHON" "$SCRIPT_DIR/assert_report_contract.py" "$REPORT"

"$PYTHON" "$ENGINE" --root "$WORK/root" --skip-processes --skip-fan-out \
  --note "typing lagged" --note "four terminals open" --note-source operator \
  >"$WORK/noted.json"
"$PYTHON" - "$WORK/noted.json" <<'PY'
import json
import sys

context = json.loads(open(sys.argv[1], encoding="utf-8").read())["operator_context"]
assert context["status"] == "present", context
assert context["notes"] == ["typing lagged", "four terminals open"], context
assert context["source"] == "operator", context
print("OK: repeated --note reaches the shipped report with its declared source")
PY

"$PYTHON" "$ENGINE" --root "$WORK/root" --skip-processes --skip-fan-out >"$WORK/lean.json"
"$PYTHON" - "$WORK/lean.json" <<'PY'
import json
import sys

report = json.loads(open(sys.argv[1], encoding="utf-8").read())
assert "fan_out" not in report, "--skip-fan-out did not skip the fan-out probes"
assert "tree_census" in report, "skipping fan-out must not drop the other phases"
assert "kernel_objects" in report, "skipping fan-out must not drop the host-level floor"
print("OK: --skip-fan-out honored")
PY

REPO_ROOT="${SCRIPT_DIR%/*/*/*/*/*}"
SCHEMA="$REPO_ROOT/docs/contracts/candidate-handoff/candidate-handoff.schema.json"
mkdir -p "$WORK/empty-root" "$WORK/repo"
"$PYTHON" "$ENGINE" --unattended --repo "$WORK/repo" --root "$WORK/empty-root" \
  --skip-processes --skip-fan-out --json >"$WORK/handoff-gap.json"
"$PYTHON" "$ENGINE" --unattended --repo "$WORK/repo" --root "$WORK/root" \
  --skip-processes --spawn-samples 1 --json >"$WORK/handoff-populated.json"
if command -v check-jsonschema >/dev/null 2>&1 && [[ -f "$SCHEMA" ]]; then
  check-jsonschema --schemafile "$SCHEMA" "$WORK/handoff-gap.json"
  check-jsonschema --schemafile "$SCHEMA" "$WORK/handoff-populated.json"
  echo "OK: candidate-handoff/v1 envelopes validated against schema"
fi
