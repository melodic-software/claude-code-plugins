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
changed=0
while IFS= read -r -d '' st && IFS= read -r -d '' f; do
  changed=1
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
  case "$f" in
    .claude | */.claude | .claude/rules | */.claude/rules | .claude/rules/* | */.claude/rules/*)
      relevant=1
      break
      ;;
    *) ;;
  esac
  case "$f2" in
    .claude | */.claude | .claude/rules | */.claude/rules | .claude/rules/* | */.claude/rules/*)
      relevant=1
      break
      ;;
    *) ;;
  esac
done < <(checks_diff --no-renames --name-status -z)

if ((! relevant)) && [[ "$CHECKS_MODE" == worktree ]]; then
  while IFS= read -r -d '' f; do
    changed=1
    case "$f" in
      .claude | */.claude | .claude/rules | */.claude/rules | .claude/rules/* | */.claude/rules/*)
        relevant=1
        break
        ;;
      *) ;;
    esac
  done < <(git ls-files --others --exclude-standard -z)
fi

if ((! relevant && changed)); then
  while IFS= read -r -d '' entry; do
    case "$entry" in
      120000\ *)
        relevant=1
        break
        ;;
      *) ;;
    esac
  done < <(git ls-files -s -z -- ':(glob)**/.claude' ':(glob)**/.claude/rules' ':(glob)**/.claude/rules/**' 2>/dev/null)
fi

((relevant)) || exit 0

mode="--staged"
[[ "$CHECKS_MODE" == worktree ]] && mode="--worktree"

checks_bash_run "$checker" "$mode" --root "$PWD"
