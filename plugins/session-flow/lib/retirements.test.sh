#!/usr/bin/env bash
# test-scope: plugins/session-flow/retirements.yaml
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HELPER="$SCRIPT_DIR/check-retirements.sh"
MANIFEST="$SCRIPT_DIR/../retirements.yaml"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

FAILED=0
COUNT=0
pass() {
  COUNT=$((COUNT + 1))
  printf 'PASS: %s\n' "$1"
}
fail() {
  COUNT=$((COUNT + 1))
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  detail: %s\n' "$1" "$2" >&2
}
assert_eq() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "expected [$2], got [$3]"; fi
}

ROOT="$TEST_TMPDIR/repo"
MHOME="$TEST_TMPDIR/home"
MDRIVE="$TEST_TMPDIR/drive-d"
mkdir -p "$ROOT/.git" "$MHOME/.work/running-retros" "$MHOME/.work/keep" \
  "$MHOME/claude-fleet/.work/running-retros" "$MDRIVE/.work"
printf 'x\n' >"$MHOME/.work/running-retros/a.md"
printf 'keep\n' >"$MHOME/.work/keep/b.md"

OUT="$(bash "$HELPER" --manifest "$MANIFEST" --root "$ROOT" --home "$MHOME" --drive-d "$MDRIVE" 2>/dev/null)"
RC=$?
assert_eq "detect exits 1 when legacy ledger dirs exist" 1 "$RC"
assert_eq "all three session-flow legacy ledger records reported" \
  "session-flow-r001|session-flow-r002|session-flow-r003" \
  "$(awk -F'\t' '{ printf "%s%s", (NR > 1 ? "|" : ""), $1 }' <<<"$OUT")"

OUT="$(bash "$HELPER" --manifest "$MANIFEST" --root "$ROOT" --home "$MHOME" --drive-d "$MDRIVE" --clean session-flow-r001 2>/dev/null)"
RC=$?
assert_eq "clean without --apply is refused" 2 "$RC"

OUT="$(bash "$HELPER" --manifest "$MANIFEST" --root "$ROOT" --home "$MHOME" --drive-d "$MDRIVE" --apply 2>/dev/null)"
RC=$?
assert_eq "explicit --apply removes all three legacy ledger dirs" 0 "$RC"
if [[ ! -e "$MHOME/.work/running-retros" && ! -e "$MHOME/claude-fleet/.work/running-retros" && ! -e "$MDRIVE/.work" && -f "$MHOME/.work/keep/b.md" ]]; then
  pass "only legacy ledger dirs removed; sibling .work/keep preserved"
else
  fail "only legacy ledger dirs removed; sibling .work/keep preserved" "unexpected filesystem state"
fi

OUT="$(bash "$HELPER" --manifest "$MANIFEST" --root "$ROOT" --home "$MHOME" --drive-d "$MDRIVE" 2>/dev/null)"
RC=$?
assert_eq "re-run detection is clean" 0 "$RC"
assert_eq "no rows remain" "" "$OUT"

if [[ "$FAILED" -eq 0 ]]; then
  printf '\nAll %d checks passed.\n' "$COUNT"
  exit 0
fi
printf '\n%d/%d checks failed.\n' "$FAILED" "$COUNT" >&2
exit 1
