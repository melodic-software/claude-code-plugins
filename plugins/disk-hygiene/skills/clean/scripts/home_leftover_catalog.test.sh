#!/usr/bin/env bash
# test-scope: plugins/disk-hygiene/skills/clean/reference/baseline-policy.json plugins/disk-hygiene/lib/*.py plugins/disk-hygiene/skills/clean/scripts/hygiene_lib/*.py
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=plugins/disk-hygiene/scripts/test-wrapper-lib.sh
source "${SCRIPT_DIR%/*/*/*}/scripts/test-wrapper-lib.sh"

test_wrapper::run_unittests "$SCRIPT_DIR/hygiene.py" \
  "$SCRIPT_DIR/test_home_leftover_catalog.py"
