#!/bin/sh
# POSIX sh until check-lib.sh, sourced first, has it running under bash.
# shellcheck shell=bash
case "$0" in
*/*) here="${0%/*}" ;;
*) here=. ;;
esac
here="$(cd "$here" && pwd)" || exit 1
lib="$here/check-lib.sh"
# shellcheck disable=SC2292 # still POSIX sh: no [[ ]]
[ -f "$lib" ] || lib="$here/../lib/git-hooks/check-lib.sh"
# shellcheck source=../../../lib/git-hooks/check-lib.sh
. "$lib" || exit 1
set -uo pipefail

checker="$here/check-rule-globs.sh"
[[ -f "$checker" ]] || checker="$here/../scripts/check-rule-globs.sh"
[[ -f "$checker" ]] || exit 0

checks_init pre-commit "$@" || exit 0

relevant=0
while IFS= read -r -d '' st && IFS= read -r -d '' f; do
  case "$st" in
  R* | C*) IFS= read -r -d '' f2 || break ;;
  *) f2="" ;;
  esac
  case "$st" in
  D* | R* | T*)
    relevant=1
    break
    ;;
  *) ;;
  esac
  if [[ "$f" == .claude/rules/* || "$f" == */.claude/rules/* ||
    "$f2" == .claude/rules/* || "$f2" == */.claude/rules/* ]]; then
    relevant=1
    break
  fi
done < <(checks_diff --no-renames --name-status -z)

if ((! relevant)) && [[ "$CHECKS_MODE" == worktree ]]; then
  while IFS= read -r -d '' f; do
    if [[ "$f" == .claude/rules/* || "$f" == */.claude/rules/* ]]; then
      relevant=1
      break
    fi
  done < <(git ls-files --others --exclude-standard -z)
fi

((relevant)) || exit 0

mode="--staged"
[[ "$CHECKS_MODE" == worktree ]] && mode="--worktree"

checks_bash_run "$checker" "$mode" --root "$PWD"
