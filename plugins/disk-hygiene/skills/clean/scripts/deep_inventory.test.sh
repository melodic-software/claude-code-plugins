#!/usr/bin/env bash
# test-scope: plugins/disk-hygiene/skills/clean/scripts/test_deep_inventory*.py
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=plugins/disk-hygiene/scripts/test-wrapper-lib.sh
source "${SCRIPT_DIR%/*/*/*}/scripts/test-wrapper-lib.sh"

test_wrapper::run_unittests "$SCRIPT_DIR/hygiene.py" \
  "$SCRIPT_DIR/test_deep_inventory.py" \
  "$SCRIPT_DIR/test_deep_inventory_bounded_stores.py"
