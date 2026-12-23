#!/usr/bin/env bash
set -euo pipefail

list="${RUNNER_TEMP:?RUNNER_TEMP is required}/changed-shell-files.txt"
scripts/select-shell-lint-files.sh "${DIFF_BASE:-}" >"$list" || : >"$list"
[[ -s "$list" ]] || list=''
printf 'files-from=%s\n' "$list" >>"${GITHUB_OUTPUT:?GITHUB_OUTPUT is required}"
