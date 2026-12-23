#!/usr/bin/env bash
# test-scope: plugins/disk-hygiene/skills/clean/SKILL.md plugins/disk-hygiene/skills/clean/reference/*.json plugins/disk-hygiene/hooks/*
# test-scope: plugins/disk-hygiene/skills/clean/reference/*.md
# test-scope: plugins/disk-hygiene/skills/clean/scripts/guard_launch_monitor.py plugins/disk-hygiene/skills/clean/scripts/hygiene_lib/*.py plugins/disk-hygiene/lib/guard_decision_log.py plugins/disk-hygiene/lib/guard_powershell_rules.py plugins/disk-hygiene/lib/guard_shell_rules.py plugins/disk-hygiene/lib/hook_telemetry.py plugins/disk-hygiene/lib/install_authority.py plugins/disk-hygiene/lib/killswitch_config.py plugins/disk-hygiene/skills/clean/scripts/destructive_guard.py plugins/disk-hygiene/skills/clean/scripts/destructive_guard_core.py
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=plugins/disk-hygiene/scripts/test-wrapper-lib.sh
source "${SCRIPT_DIR%/*/*/*}/scripts/test-wrapper-lib.sh"

FLOOR=""
test_wrapper::floor_to FLOOR "$SCRIPT_DIR/hygiene.py"
if [[ -z "$FLOOR" ]]; then
  echo "FAIL: could not parse MIN_PYTHON from hygiene.py" >&2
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
test_wrapper::python_file_to PYFILE "$SCRIPT_DIR/test_hygiene.py"
"$PYTHON" -m unittest -v "$PYFILE"
