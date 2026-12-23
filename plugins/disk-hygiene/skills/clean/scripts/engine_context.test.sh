#!/usr/bin/env bash
# test-scope: plugins/disk-hygiene/hooks/hooks.json
# test-scope: plugins/disk-hygiene/lib/guard_decision_log.py plugins/disk-hygiene/lib/guard_powershell_rules.py plugins/disk-hygiene/lib/guard_shell_rules.py plugins/disk-hygiene/lib/hook_telemetry.py
# test-scope: plugins/disk-hygiene/skills/clean/scripts/destructive_guard.py plugins/disk-hygiene/skills/clean/scripts/destructive_guard_core.py
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=plugins/disk-hygiene/scripts/test-wrapper-lib.sh
source "${SCRIPT_DIR%/*/*/*}/scripts/test-wrapper-lib.sh"

ENGINE="$SCRIPT_DIR/hygiene.py"
FLOOR=""
test_wrapper::floor_to FLOOR "$ENGINE"
if [[ -z "$FLOOR" ]]; then
  echo "FAIL: could not parse MIN_PYTHON from $ENGINE" >&2
  exit 1
fi

PYTHON=""
test_wrapper::interpreter_to PYTHON
if [[ -z "$PYTHON" ]]; then
  echo "SKIP: Python ${FLOOR}+ not found" >&2
  exit 0
fi

FLOOR_CHECK=""
test_wrapper::floor_check_to FLOOR_CHECK "$FLOOR"
"$PYTHON" -c "$FLOOR_CHECK" || {
  echo "SKIP: Python ${FLOOR}+ required" >&2
  exit 0
}
PYFILE=""
test_wrapper::python_file_to PYFILE "$SCRIPT_DIR/test_engine_context.py"
"$PYTHON" -m unittest -v "$PYFILE"
