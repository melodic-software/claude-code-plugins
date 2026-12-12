#!/usr/bin/env bash
set -eo pipefail

text=${TEXT:-}
text=${text//$'\r'/}
where='pull request body line'
if [[ "${GITHUB_EVENT_NAME:-}" == merge_group ]]; then
  where='merge-group commit message line'
  case $text in *$'\n'*) text=${text#*$'\n'} ;; *) text= ;; esac
  offset=1
fi
n=${offset:-0} found=0
while IFS= read -r line || [[ -n "$line" ]]; do
  n=$((n + 1))
  rows=("$line")
  if [[ "${#line}" -gt 72 ]]; then
    rows=() cur=
    IFS=$' \t' read -ra words <<<"$line"
    for w in "${words[@]}"; do
      if [[ -z "$cur" ]]; then
        cur=$w
      elif [[ $((${#cur} + 1 + ${#w})) -le 72 ]]; then
        cur="$cur $w"
      else
        rows+=("$cur")
        cur=$w
      fi
    done
    [[ -z "$cur" ]] || rows+=("$cur")
  fi
  for row in "${rows[@]}"; do
    if [[ $row == 'committer '* ]]; then
      found=1
      echo "::error::$where $n puts '${row//%/%25}' at the start of a squash commit message line, and that line starts with 'committer '. GitHub's signer reads such a line as the commit's committer header, so the squash commit's signature fails and the merge queue removes this pull request. Reword so no line, as GitHub wraps it at 72 characters, starts with 'committer '."
    fi
  done
done <<<"$text"
[[ "$found" -eq 0 ]] || exit 1
echo "No squash message line starts with 'committer '."
