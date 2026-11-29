#!/usr/bin/env bash
set -uo pipefail

CAP=4
input=$(cat)
[[ "$input" == *--test* ]] || exit 0
command -v jq >/dev/null 2>&1 || exit 0
cmd=$(jq -r '.tool_input.command // empty' <<<"$input" 2>/dev/null) || exit 0

refuse() {
  printf 'BLOCKED: %s. Run node suites with --test-concurrency=%s or lower (AGENTS.md "Running tests locally"): this host is shared by many sessions.\n' "$1" "$CAP" >&2
  exit 2
}

node_cmd='^[[:space:]]*(([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*|env|exec|time|command|do|then|else|!)[[:space:]]+)*([^[:space:]]*/)?node[[:space:]]'
cap_arg='--test-concurrency[=[:space:]]+([0-9]+)'
bare_test='[[:space:]]--test([[:space:]]|$)'
file_arg='[^[:space:]]+\.[cm]?[jt]s([[:space:]]|$)'

check_invocation() {
  [[ "$1" =~ $node_cmd ]] || return 0
  if [[ "$1" =~ $cap_arg ]]; then
    local n=$((10#${BASH_REMATCH[1]}))
    ((n == 0)) && refuse "--test-concurrency=0 runs one test process per core"
    ((n > CAP)) && refuse "--test-concurrency=$n is above the cap of $CAP"
    return 0
  fi
  [[ "$1" =~ $bare_test ]] && ! [[ "$1" =~ $file_arg ]] &&
    refuse "node --test with no test file and no --test-concurrency runs every discovered file, one process per core"
  return 0
}

segments=$cmd
for sep in '&&' '||' ';' '&' '|' '(' ')' '`'; do
  segments=${segments//"$sep"/$'\n'}
done
while IFS= read -r segment; do
  check_invocation "$segment"
done <<<"$segments"
exit 0
