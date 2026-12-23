#!/bin/sh
# POSIX sh until check-lib.sh, sourced first, has it running under bash.
# shellcheck shell=bash
case "$0" in
  */*) here="${0%/*}" ;;
  *) here=. ;;
esac
lib="$here/check-lib.sh"
# shellcheck disable=SC2292 # still POSIX sh: no [[ ]]
[ -f "$lib" ] || lib="$here/../lib/git-hooks/check-lib.sh"
# shellcheck source=lib/git-hooks/check-lib.sh
. "$lib" || exit 1
set -uo pipefail
rt="$here/resolve-tool.sh"
[[ -f "$rt" ]] || rt="$here/../lib/git-hooks/resolve-tool.sh"
# shellcheck source=lib/git-hooks/resolve-tool.sh
. "$rt" || exit 1
# shellcheck source=markdown-gates.sh
. "$here/markdown-gates.sh" || exit 1
# shellcheck source=adapters.sh
. "$here/adapters.sh" || exit 1

resolve=()
if [[ "${1:-}" == --resolve ]]; then
  shift
  for f in "$@"; do
    [[ "$f" == /* ]] || f="$PWD/$f"
    resolve+=("$f")
  done
  set -- --resolve
fi
checks_init pre-commit "$@" || exit 0
if [[ " $CHECKS_ARGS " == *" --resolve "* ]]; then
  rt_print lint "$PWD" ${resolve[@]+"${resolve[@]}"}
  exit 0
fi

candidates=()
while IFS= read -r -d '' f; do
  rt_wants "$f" && candidates+=("$f")
done < <(checks_files)
((${#candidates[@]})) || exit 0

# shellcheck disable=SC2086 # the config names split on spaces
checks_refuse_config_drift $RT_DRIFT_CONFIGS -- "${candidates[@]}" || exit 1
rt_group lint "$PWD" "${candidates[@]}"
[[ "$CHECKS_MODE" == pre-commit ]] && mf_trust_notices
((RT_GN)) || exit 0

failed=0
runs=()
for ((i = 0; i < RT_GN; i++)); do
  rt_use "$i"
  rt_require
  case $? in
    0) runs[i]=1 ;;
    2) runs[i]=0 failed=1 ;;
    *) runs[i]=0 ;;
  esac
done

mf_mkdir() { mkdir -p "$1"; }
mf_symlink() { ln -s "$1" "$2"; }
mf_copy() {
  if [[ "$CHECKS_MODE" == pre-commit ]]; then
    git show ":$1" >"$2" 2>/dev/null
  else
    cat -- "$1" >"$2"
  fi
}

mf_status=0
trap 'mf_status=$?; for m in ${mf_made[@]+"${mf_made[@]}"}; do rm -rf -- "${m:?}"; done; checks_finish "$mf_status" || exit 1' EXIT
for ((i = 0; i < RT_GN; i++)); do
  ((runs[i])) || continue
  rt_use "$i"
  for f in "${RT_FILES[@]}"; do
    [[ -L "$f" ]] && continue
    [[ -f "$f" ]] || checks_staged_gone "$f" || continue
    mf_mirror_add "$i" "$f" lint
  done
done
mf_mirror_fill

contract="$CHECKS_TMP/contract"
mf_mirror_run "$contract" || exit 1
if [[ -s "$contract" ]]; then
  checks_changed_lines
  checks_filter_findings <"$contract" >"$CHECKS_TMP/blocking"
  if [[ -s "$CHECKS_TMP/blocking" ]]; then
    cat "$CHECKS_TMP/blocking" >&2
    printf 'markdown-format: fix the findings markdownlint-cli2 reported above, or adjust the repository markdownlint config.\n' >&2
    failed=1
  fi
fi
exit "$failed"
