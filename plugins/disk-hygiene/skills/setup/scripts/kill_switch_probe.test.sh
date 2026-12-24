#!/usr/bin/env bash
# test-scope: plugins/disk-hygiene/*
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=plugins/disk-hygiene/scripts/test-wrapper-lib.sh
source "${SCRIPT_DIR%/*/*/*}/scripts/test-wrapper-lib.sh"

test_wrapper::run_unittests "$SCRIPT_DIR/../../clean/scripts/hygiene.py" \
  "$SCRIPT_DIR/test_kill_switch_probe.py"
