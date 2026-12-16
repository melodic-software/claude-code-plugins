#!/usr/bin/env bash
set -euo pipefail

dir="${1:-/tmp/ci-workflows-at-pin}"
[[ -d "$dir" ]] || exit 0

runner_temp="${RUNNER_TEMP:?RUNNER_TEMP is required}"
github_output="${GITHUB_OUTPUT:?GITHUB_OUTPUT is required}"

grep -q . < <(find "$dir" -mindepth 1 -maxdepth 1 -printf '%f\n' | sort | comm -13 "$runner_temp/pins-restored.txt" -) || exit 0
find "$dir" -mindepth 1 -maxdepth 1 -printf '%T@ %f\n' | sort -rn | tail -n +21 |
  while read -r _ pin; do rm -rf "${dir:?}/$pin"; done
echo "new=true" >>"$github_output"
