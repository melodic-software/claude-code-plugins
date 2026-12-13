#!/usr/bin/env bash
set -euo pipefail

files=$(scripts/select-shell-lint-files.sh "${DIFF_BASE:-}") || files=''
printf 'files<<SHELL_FILES\n%s\nSHELL_FILES\n' "$files" >>"${GITHUB_OUTPUT:?GITHUB_OUTPUT is required}"
