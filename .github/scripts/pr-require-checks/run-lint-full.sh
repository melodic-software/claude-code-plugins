#!/usr/bin/env bash
set -euo pipefail

if [[ -z "${DIFF_BASE:-}" ]]; then
  echo "::notice::No lane base, so lint-full has no range to check."
  exit 0
fi
sh plugins/bash-format/git-hooks/lint-full.sh --base "$DIFF_BASE"
