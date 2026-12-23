#!/usr/bin/env bash
# test-scope: plugins/testing/retirements.yaml
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HELPER="$SCRIPT_DIR/check-retirements.sh"
MANIFEST="$SCRIPT_DIR/../retirements.yaml"
# shellcheck source=plugins/testing/lib/test-pass-fail.sh
source "$SCRIPT_DIR/test-pass-fail.sh"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

ROOT="$TEST_TMPDIR/repo"
PDATA="$TEST_TMPDIR/plugin-data"
mkdir -p "$ROOT/.git" "$PDATA/verdicts" "$PDATA/attempts" "$PDATA/runs" "$PDATA/marks" "$PDATA/active-cache"
printf 'x\n' >"$PDATA/verdicts/v.json"
printf 'keep\n' >"$PDATA/active-cache/k.json"

retire() {
  OUT="$(bash "$HELPER" --manifest "$MANIFEST" --root "$ROOT" --plugin-data "$PDATA" "$@" 2>/dev/null)"
  RC=$?
}
retire
assert_eq "detect exits 1 when all four plugin-data leftovers exist" 1 "$RC"
assert_eq "all four testing records reported" \
  "testing-r001|testing-r002|testing-r003|testing-r004" \
  "$(awk -F'\t' '{ printf "%s%s", (NR > 1 ? "|" : ""), $1 }' <<<"$OUT")"

retire --clean testing-r001
assert_eq "clean without --apply is refused" 2 "$RC"

retire --apply
assert_eq "explicit --apply removes all four leftovers" 0 "$RC"
if [[ ! -e "$PDATA/verdicts" && ! -e "$PDATA/attempts" && ! -e "$PDATA/runs" && ! -e "$PDATA/marks" && -f "$PDATA/active-cache/k.json" ]]; then
  pass "only declared leftovers removed; active-cache preserved"
else
  fail "only declared leftovers removed; active-cache preserved" "unexpected filesystem state"
fi

retire
assert_eq "re-run detection is clean" 0 "$RC"
assert_eq "no rows remain" "" "$OUT"

if [[ "$FAILED" -eq 0 ]]; then
  printf '\nAll %d checks passed.\n' "$CASE_NUM"
  exit 0
fi
printf '\n%d/%d checks failed.\n' "$FAILED" "$CASE_NUM" >&2
exit 1
