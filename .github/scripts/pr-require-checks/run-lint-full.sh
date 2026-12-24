#!/usr/bin/env bash
set -euo pipefail

if [[ -z "${DIFF_BASE:-}" ]]; then
  echo "::notice::No lane base, so lint-full has no range to check."
  exit 0
fi
lint_script="$(bash scripts/ensure-assembled-plugins.sh --resolve plugins/bash-format/git-hooks/lint-full.sh)"
sh "$lint_script" --base "$DIFF_BASE"
