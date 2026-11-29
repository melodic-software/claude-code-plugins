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

if [[ "$cmd" =~ --test-concurrency[=[:space:]]+([0-9]+) ]]; then
  n=$((10#${BASH_REMATCH[1]}))
  ((n == 0)) && refuse "--test-concurrency=0 runs one test process per core"
  ((n > CAP)) && refuse "--test-concurrency=$n is above the cap of $CAP"
  exit 0
fi

node_test='(^|[[:space:];&|(])node[[:space:]]([^;&|]*[[:space:]])?--test([[:space:]]|$)'
file_arg='[^[:space:];&|]+\.[cm]?[jt]s([[:space:];&|)]|$)'
if [[ "$cmd" =~ $node_test ]] && ! [[ "$cmd" =~ $file_arg ]]; then
  refuse "node --test with no test file and no --test-concurrency runs every discovered file, one process per core"
fi
exit 0
