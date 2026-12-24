#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=../lib/test-ok-fail.sh
source "$HOOK_DIR/../lib/test-ok-fail.sh"

judge_lib() { bash -c 'source "$1/scanner-run.sh" && source "$1/judge-lib.sh" && eval "$2"' _ "$HOOK_DIR" "$1"; }

rule="$(judge_lib 'judge::read_rule r "/tmp/a*b[c]?"; printf %s "$r"')"
assert_contains "read rule escapes glob characters in the directory" "$rule" 'Read(//tmp/a\*b\[c\]\?/**)'

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/plugin/hooks" "$TMP/repo"
printf '## 1. Rules\n' >"$TMP/plugin/hooks/test-judge-prompt.md"
git -C "$TMP/repo" init -q
printf 'test\n' >"$TMP/repo/a.test.sh"
export TMP
judge_lib 'HOOK_DIR="$TMP/plugin/hooks" DATA="$TMP/data" PKEY=p SID=s TPATH="$TMP/none"
  TEST_JUDGE_CMD="$TMP/judge-was-started"
  judge::run "$(jq -cn --arg f "$TMP/repo/a.test.sh" "{file: \$f, repo: \"\", owner: \"\", writers: []}")" "k1 1 1-1 a" 5 ""' >/dev/null 2>&1
assert_contains "without its jq program the judge does not run and the attempt names the file" \
  "$(cat "$TMP/data/attempts/k1" 2>/dev/null)" \
  "cannot read $TMP/plugin/hooks/judge-verdicts.jq, so the judge did not run; reinstall the testing plugin"

echo
echo "$PASS passed, $FAIL failed"
((FAIL == 0))
