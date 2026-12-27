#!/usr/bin/env bash
# test-scope: lib/resolve-convention-home.sh lib/hook-enabled.mjs lib/hook-enabled.sh lib/mod-hook-enabled.ts lib/config-cascade.mjs lib/convention-home.fixtures.mjs lib/yaml_subset.py lib/view-settings.mjs lib/view-registry.mjs lib/package.json plugins/session-flow/scripts/convention_home.py plugins/disk-hygiene/lib/policy_cascade.py plugins/disk-hygiene/lib/data_root_state.py plugins/disk-hygiene/lib/engine_grammar.py plugins/disk-hygiene/lib/hint_conditions.py
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! command -v node >/dev/null 2>&1; then
  echo "SKIP: node not installed" >&2
  exit 0
fi

exec node --test "$SCRIPT_DIR/automation-conventions-home.test.mjs"
