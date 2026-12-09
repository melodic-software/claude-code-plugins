#!/usr/bin/env bash
# shellcheck disable=SC2016 # judge-lib code in single quotes runs in the child shell
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=../lib/test-ok-fail.sh
source "$HOOK_DIR/../lib/test-ok-fail.sh"

judge_lib() { bash -c 'source "$1/scanner-run.sh" && source "$1/judge-lib.sh" && eval "$2"' _ "$HOOK_DIR" "$1"; }

rule="$(judge_lib 'judge::read_rule r "/tmp/a*b[c]?"; printf %s "$r"')"
assert_contains "read rule escapes glob characters in the directory" "$rule" 'Read(//tmp/a\*b\[c\]\?/**)'

echo
echo "$PASS passed, $FAIL failed"
((FAIL == 0))
