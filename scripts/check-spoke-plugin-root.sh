#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
cd "${CHECK_DATA_ROOT:-$SCRIPT_DIR/..}" || exit 2

case "${1:-}" in
  '' | --check) ;;
  *)
    printf 'usage: %s [--check]\n' "${0##*/}" >&2
    exit 2
    ;;
esac

BASELINE="${SPOKE_PLUGIN_ROOT_BASELINE:-scripts/spoke-plugin-root-baseline.txt}"
# shellcheck source=lib/read-list.sh
. "$SCRIPT_DIR/lib/read-list.sh" || exit 2
baseline=()
# shellcheck disable=SC2310  # the non-zero return IS the handled case
read_list::into baseline "$BASELINE" --comments inline || exit 2

SPOKES='context|reference|references|actions|areas'
ENTRY_RE="^(plugins/[^/]+/skills/[^/]+/($SPOKES)/.+) ([1-9][0-9]*)\$"
declare -A listed=()
for entry in ${baseline+"${baseline[@]}"}; do
  if [[ ! "$entry" =~ $ENTRY_RE ]]; then
    printf 'check-spoke-plugin-root: %s: "%s" is not "<spoke path> <count>" (plugins/<plugin>/skills/<skill>/{%s}/... <positive integer>)\n' \
      "$BASELINE" "$entry" "${SPOKES//|/,}" >&2
    exit 2
  fi
  listed["${BASH_REMATCH[1]}"]="${BASH_REMATCH[3]}"
done

shopt -s nullglob extglob
dirs=(plugins/*/skills/*/@($SPOKES))
shopt -u nullglob extglob

declare -A hits=()
if ((${#dirs[@]} > 0)); then
  rc=0
  found="$(LC_ALL=C grep -rIoHE -e '\$\{?CLAUDE_(PLUGIN_ROOT|SKILL_DIR)' -- "${dirs[@]}")" || rc=$?
  if ((rc > 1)); then
    printf 'check-spoke-plugin-root: grep failed (rc=%d) while searching the spokes\n' "$rc" >&2
    exit 2
  fi
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    f="${line%:*}"
    hits["$f"]=$((${hits["$f"]:-0} + 1))
  done <<<"$found"
fi

NOT_A_FIX="Not a fix: an entry or a higher count in $BASELINE."
offenders=()
paths=0
for f in "${!hits[@]}"; do
  n="${hits[$f]}"
  if [[ -z "${listed[$f]:-}" ]]; then
    paths=1
    offenders+=("$f: contains \${CLAUDE_PLUGIN_ROOT} or \${CLAUDE_SKILL_DIR}. $NOT_A_FIX")
  elif ((n > listed[$f])); then
    paths=1
    offenders+=("$f: has $n occurrence(s) of \${CLAUDE_PLUGIN_ROOT} or \${CLAUDE_SKILL_DIR}, $BASELINE allows ${listed[$f]}. $NOT_A_FIX")
  elif ((n < listed[$f])); then
    offenders+=("$f: has $n occurrence(s), $BASELINE lists ${listed[$f]}; lower the count to $n")
  fi
done
for f in "${!listed[@]}"; do
  [[ -z "${hits[$f]:-}" ]] || continue
  if [[ -f "$f" ]]; then
    offenders+=("$f: $BASELINE lists it, but it no longer contains either token; remove the entry")
  else
    offenders+=("$f: $BASELINE lists it, but the file does not exist; remove the entry")
  fi
done

if ((${#offenders[@]} == 0)); then
  # shellcheck disable=SC2016  # the tokens are literal text in the message
  printf 'check-spoke-plugin-root: no unbaselined skill spoke names a path through ${CLAUDE_PLUGIN_ROOT} or ${CLAUDE_SKILL_DIR} (%d baselined).\n' \
    "${#listed[@]}"
  exit 0
fi

printf '%s\n' "${offenders[@]}" | LC_ALL=C sort -u >&2
if ((paths)); then
  printf 'The Read tool expands no variables, so a spoke path through one, with or without braces, does not exist for the model. Fix: write the path as <skill-dir>/... and let SKILL.md say that <skill-dir> is ${CLAUDE_SKILL_DIR}, which is expanded there; where the text only names the variable, write its name without the dollar sign and braces.\n' >&2
fi
printf 'check-spoke-plugin-root: %d offender(s).\n' "${#offenders[@]}" >&2
exit 1
