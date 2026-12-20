#!/usr/bin/env bash
set -uo pipefail
export LC_ALL=C

_sd="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/source-control/hooks/pr-linkage-validator.sh
source "${_sd%/*/*/*}/hooks/pr-linkage-validator.sh"
unset _sd

body=$(cat)
if [[ "${1:-}" == "--contract" ]]; then
  linkage::problems "$body" && exit 0
  printf '%s\n' "${LINKAGE_PROBLEMS[@]}" >&2
  exit 1
fi
stripped=""
masked=""
strip_html_comments_to stripped "$body"
mask_markdown_code_to masked "$stripped"
LINKAGE_PROBLEMS=()
linkage::section_problems "$masked" "$@"
((${#LINKAGE_PROBLEMS[@]} == 0)) && exit 0
printf '%s\n' "${LINKAGE_PROBLEMS[@]}" >&2
exit 1
