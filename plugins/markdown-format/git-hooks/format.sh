#!/bin/sh
# POSIX sh until check-lib.sh, sourced first, has it running under bash.
# shellcheck shell=bash
case "$0" in
  */*) here="${0%/*}" ;;
  *) here=. ;;
esac
here="$(cd "$here" && pwd)"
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
  rt_print format "$PWD" ${resolve[@]+"${resolve[@]}"}
  exit 0
fi
[[ "$CHECKS_MODE" == pre-commit ]] || exit 0

candidates=()
while IFS= read -r -d '' f; do
  rt_wants "$f" && candidates+=("$f")
done < <(checks_files)
((${#candidates[@]})) || exit 0

# shellcheck disable=SC2086 # the config names split on spaces
checks_refuse_config_drift $RT_DRIFT_CONFIGS -- "${candidates[@]}" || exit 1
rt_group format "$PWD" "${candidates[@]}"
mf_trust_notices
((RT_GN)) || exit 0

runs=()
tool_failed=0
for ((i = 0; i < RT_GN; i++)); do
  rt_use "$i"
  rt_require
  case $? in
    0) runs[i]=1 ;;
    2) runs[i]=0 tool_failed=1 ;;
    *) runs[i]=0 ;;
  esac
done

refused=0
for ((i = 0; i < RT_GN; i++)); do
  ((runs[i])) || continue
  rt_use "$i"
  for f in "${RT_FILES[@]}"; do
    if [[ -f "$f" && ! -L "$f" ]] && checks_partly_staged "$f"; then
      printf '%s: partly staged; format it or stage it fully, then commit\n' "$f" >&2
      refused=1
    fi
  done
done
((refused)) && exit 1

has_mkdir=0
command -v mkdir >/dev/null 2>&1 && has_mkdir=1
has_ln=0
command -v ln >/dev/null 2>&1 && has_ln=1
mf_mkdir() {
  if ((has_mkdir)); then
    mkdir -p "$1"
  else
    node -e 'require("fs").mkdirSync(process.argv[1], { recursive: true })' "$1"
  fi
}
mf_symlink() {
  if ((has_ln)); then
    ln -s "$1" "$2"
  else
    node -e 'require("fs").symlinkSync(process.argv[1], process.argv[2])' "$1" "$2"
  fi
}

mf_copy() { cat -- "$1" >"$2"; }

mf_status=0
trap 'mf_status=$?; for m in ${mf_made[@]+"${mf_made[@]}"}; do rm -rf -- "${m:?}"; done; checks_finish "$mf_status" || exit 1' EXIT
pairs="$CHECKS_TMP/pairs"
: >"$pairs"
written=()
gone=0
for ((i = 0; i < RT_GN; i++)); do
  ((runs[i])) || continue
  rt_use "$i"
  for f in "${RT_FILES[@]}"; do
    if [[ ! -f "$f" || -L "$f" ]]; then
      [[ -L "$f" ]] || ! checks_staged_gone "$f" || gone=1
      continue
    fi
    mf_mirror_add "$i" "$f" format
    printf '%s\0%s\0' "$MF_K" "$f" >>"$pairs"
    written+=("$f")
  done
done

lint_off=0
[[ "$(git config --type=bool --get checks.markdown-format.lint.declined 2>/dev/null)" == true ]] && lint_off=1
lint_child() {
  ((lint_off)) || "${CHECKS_CHILD_BASH:-$BASH}" "$here/markdown-lint.sh" || tool_failed=1
  exit "$tool_failed"
}
if ((${#written[@]} == 0)); then
  ((gone)) && lint_child
  exit "$tool_failed"
fi

mf_mirror_fill
findings="$CHECKS_TMP/findings"
mf_mirror_run "$findings" || exit 1

checks_changed_lines || exit 1
node "$here/merge-hunks.mjs" "$CHECKS_TMP/ranges" "$pairs" "$findings" "$CHECKS_TMP/mapped" "${mf_mirrors[@]}"
apply_rc=$?
if ((apply_rc != 0)); then
  checks_tool_failed node "$apply_rc" 'applying formatted hunks'
  exit 1
fi

checks_restage "${written[@]}" || tool_failed=1
((gone)) && lint_child
((lint_off)) && exit "$tool_failed"
checks_changed_lines "$CHECKS_TMP/ranges-written" || exit 1
checks_filter_findings "$CHECKS_TMP/ranges-written" <"$CHECKS_TMP/mapped" >"$CHECKS_TMP/blocking"
if [[ -s "$CHECKS_TMP/blocking" ]]; then
  cat "$CHECKS_TMP/blocking" >&2
  printf 'markdown-format: fix the findings markdownlint-cli2 reported above, or adjust the repository markdownlint config.\n' >&2
  exit 1
fi
exit "$tool_failed"
