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

renderer="$here/render-index.sh"
[[ -f "$renderer" ]] || renderer="$here/../scripts/render-index.sh"
[[ -f "$renderer" ]] || exit 0

checks_init pre-commit "$@" || exit 0

present() {
  if [[ "$CHECKS_MODE" == pre-commit ]]; then
    git cat-file -e ":$1" 2>/dev/null
  else
    [[ -f "$1" ]]
  fi
}
marker='<!-- BEGIN GENERATED: instruction-placement rules index -->'
has_marker() {
  if [[ "$CHECKS_MODE" == pre-commit ]]; then
    git cat-file -p ":$1" 2>/dev/null | grep -F -- "$marker" >/dev/null
  else
    grep -qsF -- "$marker" "$1"
  fi
}
target=
for f in AGENTS.md CLAUDE.md; do
  if present "$f" && has_marker "$f"; then
    target=$f
    break
  fi
done
if [[ -z "$target" ]]; then
  target=AGENTS.md
  present "$target" || target=CLAUDE.md
  present "$target" || exit 0
fi

relevant=0
while IFS= read -r -d '' f; do
  if [[ "$f" == "$target" || "$f" == .claude/rules/*.md || "$f" == */.claude/rules/*.md ]]; then
    relevant=1
    break
  fi
done < <(
  checks_diff --name-only --no-renames -z
  [[ "$CHECKS_MODE" == worktree ]] && git ls-files --others --exclude-standard -z
)
((relevant)) || exit 0

src="$PWD"
if [[ "$CHECKS_MODE" == pre-commit ]]; then
  src="$CHECKS_TMP/index"
  mkdir -p "$src" || exit 1
  git ls-files -z -- ':(glob)**/AGENTS.md' ':(glob)**/CLAUDE.md' ':(glob)**/.claude/rules/**/*.md' |
    git checkout-index -z --stdin --prefix="$src/" || exit 1
fi

verdict="$(checks_bash_run "$renderer" check --file "$src/$target" --root "$src" 2>"$CHECKS_TMP/render.err")"
rc=$?
((rc == 0 || rc == 3)) && exit 0
if [[ $rc -ne 1 || "$verdict" != DRIFTED* ]]; then
  cat "$CHECKS_TMP/render.err" >&2
  printf 'instruction-placement: render-index.sh check exited %s without a verdict; fix what it reports above.\n' "$rc" >&2
  exit 1
fi

printf '%s:1: the rules index no longer matches .claude/rules/. Regenerate it: bash "%s" write --file "%s" --root "%s", then stage %s\n' \
  "$target" "$renderer" "$PWD/$target" "$PWD" "$target" >&2
printf '%s\n' "$verdict" | grep -E '^(ADD|CHANGE|REMOVE|NOTE)'$'\t' >&2
exit 1
