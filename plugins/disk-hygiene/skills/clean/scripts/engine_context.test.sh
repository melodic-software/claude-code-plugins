#!/usr/bin/env bash
# test-scope: plugins/disk-hygiene/hooks/hooks.json
# test-scope: plugins/disk-hygiene/lib/guard_decision_log.py plugins/disk-hygiene/lib/guard_powershell_rules.py plugins/disk-hygiene/lib/guard_shell_rules.py plugins/disk-hygiene/lib/hook_telemetry.py
# test-scope: plugins/disk-hygiene/skills/clean/scripts/destructive_guard.py plugins/disk-hygiene/skills/clean/scripts/destructive_guard_core.py
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=plugins/disk-hygiene/scripts/test-wrapper-lib.sh
source "${SCRIPT_DIR%/*/*/*}/scripts/test-wrapper-lib.sh"

test_wrapper::run_unittests "$SCRIPT_DIR/hygiene.py" \
  "$SCRIPT_DIR/test_engine_context.py"
