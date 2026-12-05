#!/usr/bin/env bash
set -eo pipefail

marker='Pre-existing (advisory):'
fence_re='^ {0,3}(```|~~~)'
heading_re='^#{1,2}[[:blank:]]'
section_re='^##[[:blank:]]+Follow-ups[[:blank:]]*$'
item_re='^( {0,3})([-*+]|[0-9]+[.)])([[:blank:]]+)(.*)$'
indent_re='^( *)'
n=0 in=0 fence='' found=0 rows='' level=warning col='' blank=0 was_blank=0
[[ "${FAIL_ON_UNMARKED_FOLLOW_UPS:-false}" != true ]] || level=error
body=${PR_BODY:-}
while IFS= read -r line || [[ -n "$line" ]]; do
  n=$((n + 1))
  if [[ $line =~ $fence_re ]]; then
    if [[ -z "$fence" ]]; then
      fence=${BASH_REMATCH[1]}
    elif [[ "${BASH_REMATCH[1]}" == "$fence" ]]; then
      fence=
    fi
    continue
  fi
  [[ -z "$fence" ]] || continue
  if [[ $line =~ $heading_re ]]; then
    if [[ $line =~ $section_re ]]; then in=1; else in=0; fi
    col='' blank=0
    continue
  fi
  if [[ $line == *[![:blank:]]* ]]; then was_blank=$blank blank=0; else blank=1; fi
  [[ "$in" -eq 1 ]] || continue
  if [[ $line =~ $item_re ]] && { [[ -z "$col" ]] || [[ "${#BASH_REMATCH[1]}" -lt "$col" ]]; }; then
    gap=${#BASH_REMATCH[3]}
    [[ "$gap" -le 4 ]] || gap=1
    col=$((${#BASH_REMATCH[1]} + ${#BASH_REMATCH[2]} + gap))
    entry=${BASH_REMATCH[4]}
    if [[ $entry != "$marker"* ]]; then
      found=$((found + 1))
      short=${entry:0:100}
      fix="For a review advisory, start it with '$marker '; for any other follow-up, move it out of '## Follow-ups' to a heading of its own, or file it as an issue."
      echo "::$level::$fix Pull request body line $n is a bullet under '## Follow-ups' without that marker: '${short//%/%25}'. The sweep run when the paused issue filing lifts files only entries that start with that marker (AGENTS.md, Review advisories while issue filing is paused)."
      rows+="| $n | ${short//|/\\|} |"$'\n'
    fi
  elif [[ "$blank" -eq 0 && "$was_blank" -eq 1 ]] && [[ $line =~ $indent_re ]] &&
    [[ "${#BASH_REMATCH[1]}" -lt "${col:-0}" ]]; then
    col=''
  fi
done <<<"${body//$'\r'/}"
if [[ "$found" -eq 0 ]]; then
  echo "Every bullet under '## Follow-ups' starts with '$marker'."
  exit 0
fi
{
  echo "### $found bullet(s) under '## Follow-ups' lack '$marker'"
  echo
  echo "For a review advisory, start the bullet with \`$marker\`; for any other follow-up, move it out of \`## Follow-ups\` to a heading of its own, or file it as an issue."
  echo
  echo '| body line | bullet |'
  echo '|---|---|'
  printf '%s' "$rows"
} >>"${GITHUB_STEP_SUMMARY:-/dev/null}"
[[ "${FAIL_ON_UNMARKED_FOLLOW_UPS:-false}" != true ]] || exit 1
