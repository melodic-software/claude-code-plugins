#!/usr/bin/env bash
# Exit codes:
#   0  the gate lines match: the edit may post
#   1  they differ: one `removed: <line>` or `added: <line>` per difference on stdout
#   2  usage error, or a file that does not read
set -uo pipefail
export LC_ALL=C

_sd="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/source-control/hooks/pr-linkage-validator.sh
source "${_sd%/*/*/*}/hooks/pr-linkage-validator.sh"
unset _sd

die() {
  printf 'check-gate-lines: %s\n' "$1" >&2
  exit 2
}

(($# == 2)) || die "usage: check-gate-lines.sh <current-body-file> <proposed-body-file>"
for f in "$1" "$2"; do
  [[ -f "$f" && -r "$f" ]] || die "cannot read $(printf '%q' "$f")"
done

CLOSING_URL_ERE='(close[sd]?|fix(es|ed)?|resolve[sd]?):?[[:blank:]]*https?://github\.com/[a-z0-9_.-]+/[a-z0-9_.-]+/issues/[0-9]+'

gate_lines() {
  local line lower in_followups=0
  local lead='^[[:blank:]>]*'
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    lower=$(printf '%s' "$line" | tr '[:upper:]' '[:lower:]')
    if [[ "$lower" =~ ^##[[:blank:]]+follow-ups[[:blank:]]*$ ]]; then
      in_followups=1
    elif [[ "$lower" =~ ^#{1,2}[[:blank:]] ]]; then
      in_followups=0
    fi
    if ((in_followups)); then
      [[ "$line" =~ [^[:blank:]] ]] || continue
      printf '%s\n' "$line"
    elif [[ "$lower" =~ ${lead}(draft|siblings|merge-risk|refs|relates[[:blank:]]+to): ]] ||
      [[ "$lower" =~ ${lead}no[[:blank:]]+(linked|related)[[:blank:]]+issue ]] ||
      [[ "$lower" =~ $CLOSING_ERE ]] ||
      [[ "$lower" =~ $CLOSING_URL_ERE ]]; then
      printf '%s\n' "$line"
    fi
  done <"$1" | sort
}

current=$(gate_lines "$1") || die "cannot read $(printf '%q' "$1")"
proposed=$(gate_lines "$2") || die "cannot read $(printf '%q' "$2")"
[[ "$current" == "$proposed" ]] && exit 0
comm -23 <(printf '%s\n' "$current") <(printf '%s\n' "$proposed") | sed '/^$/d; s/^/removed: /'
comm -13 <(printf '%s\n' "$current") <(printf '%s\n' "$proposed") | sed '/^$/d; s/^/added: /'
exit 1
