#!/usr/bin/env bash
set -euo pipefail

bash scripts/hook-census.test.sh
bash scripts/hook-census.sh --versions
echo "lizard $(lizard --version)"
if [[ -f scripts/ensure-assembled-plugins.sh ]] && bash scripts/ensure-assembled-plugins.sh --should-use; then
  bash scripts/ensure-assembled-plugins.sh --all
  PLUGIN_TEST_ASSEMBLED_ROOT="$(cd "$(bash scripts/ensure-assembled-plugins.sh --print-root)" && pwd)"
  export PLUGIN_TEST_ASSEMBLED_ROOT
fi
base=()
if [[ -n "${DIFF_BASE:-}" ]]; then
  base=(--base-ref "$DIFF_BASE")
else
  echo "::notice::No lane base, so a raised performance ceiling is not checked."
fi
python3 lib/ratchet.py check --file .performance/ratchets.json ${base[@]+"${base[@]}"}
