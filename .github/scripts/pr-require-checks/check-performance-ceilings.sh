#!/usr/bin/env bash
set -euo pipefail

bash scripts/hook-census.test.sh
bash scripts/hook-census.sh --versions
echo "lizard $(lizard --version)"
base=()
[[ -z "${DIFF_BASE:-}" ]] || base=(--base-ref "$DIFF_BASE")
python3 lib/ratchet.py check --file .performance/ratchets.json ${base[@]+"${base[@]}"}
