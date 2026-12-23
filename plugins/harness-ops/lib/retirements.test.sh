#!/usr/bin/env bash
# test-scope: plugins/harness-ops/retirements.yaml
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HELPER="$SCRIPT_DIR/check-retirements.sh"
MANIFEST="$SCRIPT_DIR/../retirements.yaml"
TEST_TMPDIR="$(mktemp -d)" || exit 2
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

OUT=""
RC=0
run() {
  OUT="$(bash "$HELPER" --manifest "$MANIFEST" --root "$ROOT" "$@" 2>/dev/null)"
  RC=$?
}

ROOT="$TEST_TMPDIR/repo"
mkdir -p "$ROOT/docs/conventions"
git -C "$ROOT" init -q 2>/dev/null || mkdir -p "$ROOT/.git"
TEAM="$ROOT/docs/conventions/harness-ops.yaml"
LOCAL="$ROOT/docs/conventions/harness-ops.local.yaml"
printf 'registry_dir: tools/observability/claude-troubleshooting\n\nmorning_brief:\n  plan: max\n  budget: 20\n\nverification:\n  command: npm test\n' >"$TEAM"
printf 'morning_brief:\n  subscription: max20\n' >"$LOCAL"

run
assert_eq "detection exits 1 on the active block leftovers" 1 "$RC"
assert_eq "r002/r003 report-only, r004/r005 active, as kind and status" \
  "harness-ops-r002 file report-only|harness-ops-r003 file report-only|harness-ops-r004 block active|harness-ops-r005 block active" \
  "$(printf '%s\n' "$OUT" | awk -F '\t' '{ printf "%s%s %s %s", sep, $1, $2, $5; sep = "|" }')"

run --clean harness-ops-r004
assert_eq "r004 clean without --i-migrated is refused" 2 "$RC"

run --clean harness-ops-r004 --i-migrated
assert_eq "r004 clean exits 0" 0 "$RC"
expected="$TEST_TMPDIR/team-expected"
printf 'registry_dir: tools/observability/claude-troubleshooting\n\nverification:\n  command: npm test\n' >"$expected"
if cmp -s "$expected" "$TEAM"; then
  pass "r004 removes the morning_brief block and keeps registry_dir and verification byte for byte"
else
  fail "r004 removes the morning_brief block and keeps registry_dir and verification byte for byte" "$(cat "$TEAM")"
fi

run --clean harness-ops-r005 --i-migrated
assert_eq "r005 clean exits 0" 0 "$RC"
if [[ -e "$LOCAL" ]]; then
  fail "r005 removes a harness-ops.local.yaml that held only the block" "still present"
else
  pass "r005 removes a harness-ops.local.yaml that held only the block"
fi

run
assert_eq "detection is clean afterwards" 0 "$RC"
assert_eq "no row is left, report-only ones included" "" "$OUT"

mkdir -p "$ROOT/.observability/claude/sessions" "$ROOT/.claude/observability/otel"
printf '{}\n' >"$ROOT/.observability/claude/sessions/s.jsonl"
printf '{}\n' >"$ROOT/.claude/observability/skill-usage.jsonl"
printf '{}\n' >"$ROOT/.claude/observability/skill-usage.jsonl.1"
printf '{}\n' >"$ROOT/.claude/observability/hook-events.jsonl"
printf '{}\n' >"$ROOT/.claude/observability/otel/cc-logs.json"
run
assert_eq "session-telemetry leftovers: r001 report-only, r006-r009 active deletes" \
  "harness-ops-r001 file report-only|harness-ops-r006 file active|harness-ops-r007 dir active|harness-ops-r008 file active|harness-ops-r009 file active" \
  "$(awk -F'\t' '{ printf "%s%s %s %s", (NR > 1 ? "|" : ""), $1, $2, $5 }' <<<"$OUT")"
for id in harness-ops-r006 harness-ops-r007 harness-ops-r008 harness-ops-r009; do
  run --clean "$id"
  assert_eq "$id clean exits 0" 0 "$RC"
done
if [[ -e "$ROOT/.observability/claude" || -e "$ROOT/.claude/observability/skill-usage.jsonl" ]]; then
  fail "the leftovers are gone" "still present"
else
  pass "the leftovers are gone"
fi
assert_eq "the OTEL store is not a leftover" "{}" "$(cat "$ROOT/.claude/observability/otel/cc-logs.json")"

PDATA="$TEST_TMPDIR/plugin-data"
mkdir -p "$PDATA/hook-failure-audit" "$PDATA/keep"
printf '#!/usr/bin/env bash\n' >"$PDATA/hook-telemetry-sink.sh"
printf 'ok\n' >"$PDATA/keep/ok.txt"
OUT="$(bash "$HELPER" --manifest "$MANIFEST" --root "$ROOT" --plugin-data "$PDATA" 2>/dev/null)"
RC=$?
assert_eq "plugin-data leftovers r010/r011 exit 1" 1 "$RC"
assert_eq "r010 dir and r011 file reported" \
  "harness-ops-r010 dir active|harness-ops-r011 file active" \
  "$(awk -F'\t' '{ printf "%s%s %s %s", (NR > 1 ? "|" : ""), $1, $2, $5 }' <<<"$OUT")"
OUT="$(bash "$HELPER" --manifest "$MANIFEST" --root "$ROOT" --plugin-data "$PDATA" --clean harness-ops-r010 2>/dev/null)"
RC=$?
assert_eq "r010 clean without --apply is refused" 2 "$RC"
for id in harness-ops-r010 harness-ops-r011; do
  OUT="$(bash "$HELPER" --manifest "$MANIFEST" --root "$ROOT" --plugin-data "$PDATA" --clean "$id" --apply 2>/dev/null)"
  RC=$?
  assert_eq "$id clean with --apply exits 0" 0 "$RC"
done
if [[ ! -e "$PDATA/hook-failure-audit" && ! -e "$PDATA/hook-telemetry-sink.sh" && -f "$PDATA/keep/ok.txt" ]]; then
  pass "r010/r011 removed and sibling keep preserved"
else
  fail "r010/r011 removed and sibling keep preserved" "unexpected state"
fi

if [[ "$FAILED" -eq 0 ]]; then
  printf '\nAll %d checks passed.\n' "$COUNT"
  exit 0
fi
printf '\n%d/%d checks failed.\n' "$FAILED" "$COUNT" >&2
exit 1
