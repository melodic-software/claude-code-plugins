#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=plugins/disk-hygiene/scripts/test-wrapper-lib.sh
source "${SCRIPT_DIR%/*/*/*}/scripts/test-wrapper-lib.sh"

test_wrapper::run_unittests "$SCRIPT_DIR/hygiene.py" \
  "$SCRIPT_DIR/test_guard_launch_monitor.py"
