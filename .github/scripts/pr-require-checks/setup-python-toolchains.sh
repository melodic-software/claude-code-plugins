#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=partition-toolchains.bash
. "$(dirname "${BASH_SOURCE[0]}")/partition-toolchains.bash"

partition_needs="${1:-}"

check_requirement_locks

echo "This partition installs: ${partition_needs:-the base toolchains only}"
npm ci
bash "${BASH_SOURCE[0]%/*}/install-latest-claude.sh"

install_python_requirements "$partition_needs"

if [[ "$partition_needs" == *animation* ]]; then
  node node_modules/playwright/cli.js install --only-shell chromium
fi

export_tool_paths
install_ffmpeg_and_duckdb "$partition_needs"
