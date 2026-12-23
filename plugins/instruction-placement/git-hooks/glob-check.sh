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
# shellcheck source=lib/git-hooks/check-lib.sh
. "$lib" || exit 1
set -uo pipefail

checker="$here/check-rule-globs.sh"
[[ -f "$checker" ]] || checker="$here/../scripts/check-rule-globs.sh"
[[ -f "$checker" ]] || exit 0

checks_init pre-commit "$@" || exit 0

is_rule_path() {
  case "$1" in
    .claude | */.claude | .claude/rules | */.claude/rules | .claude/rules/* | */.claude/rules/*) return 0 ;;
    *) return 1 ;;
  esac
}

relevant=0
changed=0
while IFS= read -r -d '' st && IFS= read -r -d '' f; do
  changed=1
  if [[ "$st" == [DT]* ]] || is_rule_path "$f"; then
    relevant=1
    break
  fi
done < <(checks_diff --no-renames --name-status -z)

if ((! relevant)) && [[ "$CHECKS_MODE" == worktree ]]; then
  while IFS= read -r -d '' f; do
    changed=1
    if is_rule_path "$f"; then
      relevant=1
      break
    fi
  done < <(git ls-files --others --exclude-standard -z)
fi

if ((! relevant && changed)); then
  while IFS= read -r -d '' entry; do
    if [[ "$entry" == "120000 "* ]]; then
      relevant=1
      break
    fi
  done < <(git ls-files -s -z -- ':(glob)**/.claude' ':(glob)**/.claude/rules' ':(glob)**/.claude/rules/**' 2>/dev/null)
fi

((relevant)) || exit 0

mode="--staged"
[[ "$CHECKS_MODE" == worktree ]] && mode="--worktree"

checks_bash_run "$checker" "$mode" --root "$PWD"
