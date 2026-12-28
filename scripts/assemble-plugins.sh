#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
repo_root="$(cd "$script_dir/.." && pwd -P)"
cd "$repo_root"

if [[ "${1:-}" != --print-manifest && -f scripts/prepare-shared-files.sh ]]; then
  sh scripts/prepare-shared-files.sh
fi
exec node "$script_dir/plugin-bundles/cli.ts" "$@"
