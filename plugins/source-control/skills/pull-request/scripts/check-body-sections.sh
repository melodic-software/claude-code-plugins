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
if [[ "${1:-}" == "--link-line" ]]; then
  (($# >= 2)) || {
    echo "check-body-sections: --link-line needs a value, which may be empty" >&2
    exit 2
  }
  link_line="$2"
  shift 2
  # shellcheck disable=SC2310  # the exit IS the verdict: linkage present or not
  if ! linkage::scan_body "$body" &&
    [[ -z "$link_line" || $'\n'"$LINKAGE_BODY"$'\n' != *$'\n'"$link_line"$'\n'* ]]; then
    LINKAGE_PROBLEMS+=('No linkage line: add "Closes #N", "Refs: #N" on its own line, or "No related issue: <reason>".')
  fi
  linkage::section_problems "$LINKAGE_BODY" "$@"
else
  stripped=""
  masked=""
  strip_html_comments_to stripped "$body"
  mask_markdown_code_to masked "$stripped"
  LINKAGE_PROBLEMS=()
  linkage::section_problems "$masked" "$@"
fi
((${#LINKAGE_PROBLEMS[@]} == 0)) && exit 0
printf '%s\n' "${LINKAGE_PROBLEMS[@]}" >&2
exit 1
