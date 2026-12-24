#!/usr/bin/env bash
set -u

MAX="${1:-10}"
EXT_LIST="$(dirname "${BASH_SOURCE[0]}")/code-extensions.txt"
EXTS=""
[[ -f "$EXT_LIST" && -r "$EXT_LIST" ]] && EXTS="$(tr -d '\r' <"$EXT_LIST" | grep . | paste -sd'|' -)"
if [[ -z "$EXTS" ]]; then
  printf 'changed-code-files: cannot read the extension list %s\n' "$EXT_LIST" >&2
  exit 4
fi

CODE_EXT="\\.(${EXTS,,})\$"
SHEBANG="$(dirname "${BASH_SOURCE[0]}")/code-shebang.ere"
top="$(git rev-parse --show-toplevel 2>/dev/null)" || exit 1
files=()
while IFS= read -r -d '' record; do
  [[ "${record:0:2}" == *[RC]* ]] && IFS= read -r -d '' _
  files+=("${record:3}")
done < <(git status --porcelain -uall -z 2>/dev/null)
wait "$!" || exit 1

for f in ${files[@]+"${files[@]}"}; do
  if [[ "${f,,}" =~ $CODE_EXT ]] ||
    { [[ "${f##*/}" != *.* && -f "$top/$f" ]] && grep -qE -f "$SHEBANG" < <(head -n 1 -- "$top/$f"); }; then
    printf '%s\n' "$f" 2>/dev/null || break
  fi
done |
  head -n "$MAX"
exit 0
