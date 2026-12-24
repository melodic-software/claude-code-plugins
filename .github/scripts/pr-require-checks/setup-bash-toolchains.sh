#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=partition-toolchains.bash
. "$(dirname "${BASH_SOURCE[0]}")/partition-toolchains.bash"

partition_needs="${1:-}"
echo "This partition installs: ${partition_needs:-the base toolchains only}"

check_requirement_locks

pins=$(grep -hoE '^playwright==[^ ]+' lib/media-render/requirements.in plugins/explainer-video/requirements.in | sort -u)
[[ "$(wc -l <<<"$pins")" -eq 1 ]] || {
  echo "::error::lib/media-render and plugins/explainer-video pin different playwright versions: $(paste -sd ' ' <<<"$pins")"
  exit 1
}

node .github/scripts/pr-require-checks/dependency-relock.mjs check

npm ci
npm ci --prefix scripts/ci-deps

install_python_requirements "$partition_needs"

if [[ "$partition_needs" == *animation* || "$partition_needs" == *browser* ]]; then
  node node_modules/playwright/cli.js install --only-shell chromium
fi

export_tool_paths

if [[ "$partition_needs" == *visualcheck* ]]; then
  bash plugins/testing/skills/check-visual-parity/scripts/visual-compare.sh install --deps-dir .work
fi

if [[ "$partition_needs" == *uidefects* ]]; then
  npm ci --prefix plugins/testing/evals/ui-defects/harness --omit=peer --ignore-scripts
fi

install_ffmpeg_and_duckdb "$partition_needs"

if [[ "$partition_needs" == *lefthook* ]]; then
  bash .github/scripts/pr-require-checks/install-lefthook.sh
fi
