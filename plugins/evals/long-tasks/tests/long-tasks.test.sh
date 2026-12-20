#!/usr/bin/env bash
# test-scope: plugins/evals/long-tasks/* plugins/evals/skills/plugin-eval/scripts/noise-report.py
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENGINE="$SCRIPT_DIR/../run_arm.py"
SUITE="$SCRIPT_DIR/test_long_tasks.py"

# shellcheck source=../../lib/test-helpers.sh
source "$SCRIPT_DIR/../../lib/test-helpers.sh"
find_python "$ENGINE" "run_arm.py"

"$PYTHON" "$SUITE"
