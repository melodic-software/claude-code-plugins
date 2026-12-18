#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT="$SCRIPT_DIR/skill-pair-cooccurrence.sh"
# shellcheck source=../../../lib/real-tool.sh
source "$SCRIPT_DIR/../../../lib/real-tool.sh"

FAILED=0
CASE_NUM=0
TMP=""

pass() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'ok %d - %s\n' "$CASE_NUM" "$1"
}

fail() {
  CASE_NUM=$((CASE_NUM + 1))
  FAILED=$((FAILED + 1))
  printf 'not ok %d - %s\n' "$CASE_NUM" "$1"
  [[ $# -ge 2 ]] && printf '    %s\n' "$2"
}

assert_contains() {
  if [[ "$2" == *"$3"* ]]; then
    pass "$1"
  else
    fail "$1" "expected to contain: $3"
    printf '    actual: %s\n' "$2"
  fi
}

assert_not_contains() {
  if [[ "$2" != *"$3"* ]]; then
    pass "$1"
  else
    fail "$1" "expected NOT to contain: $3"
    printf '    actual: %s\n' "$2"
  fi
}

assert_status() {
  if [[ "$2" == "$3" ]]; then
    pass "$1"
  else
    fail "$1" "expected exit $3, got $2"
  fi
}

cleanup() { [[ -n "$TMP" ]] && rm -rf "$TMP"; }
trap cleanup EXIT

TMP="$(mktemp -d)"

row() {
  printf '{"ts":"%s","skill":"%s","session_id":"%s","invocation_trigger":null,"source":"transcript"}\n' \
    "$1" "$2" "$3"
}

FULL="$TMP/full.jsonl"
{
  row 2026-01-01T00:00:00Z implementation:implement s1
  row 2026-01-01T00:05:00Z tdd:principles s1
  row 2026-01-05T00:00:00Z implementation:implement s2
  row 2026-01-05T00:05:00Z tdd:principles s2
  row 2026-01-10T00:05:00Z implementation:implement s3
  row 2026-01-10T00:00:00Z tdd:principles s3
  row 2026-01-15T00:00:00Z implementation:implement s4
  row 2026-01-15T00:00:00Z tdd:principles s4
  row 2026-01-20T00:00:00Z implementation:implement s5
  row 2026-02-20T00:00:00Z session-flow:handoff s6
} >"$FULL"

out="$(bash "$SUT" --events "$FULL")"
assert_status "events over both floors exit 0" "$?" 0
assert_contains "reports a rate over the caller-bearing denominator" "$out" "VERDICT: 80% — 4 of 5"
assert_contains "splits the ordering: callee-first" "$out" "1 with tdd:principles first"
assert_contains "splits the ordering: caller-first" "$out" "2 with implementation:implement first"
assert_contains "splits the ordering: same-timestamp" "$out" "1 at the same timestamp"
assert_contains "the denominator excludes sessions without the caller" "$out" "Denominator:       5 session(s)"
assert_contains "the prose renderer carries the proxy caveat" "$out" "PROXY LIMIT"
assert_contains "the caveat names what it is not" "$out" "co-occurrence, not attribution"

out="$(bash "$SUT" --events - <"$FULL")"
assert_contains "--events - reads stdin" "$out" "VERDICT: 80% — 4 of 5"

jout="$(bash "$SUT" --events "$FULL" --json)"
assert_contains "--json emits the rate" "$jout" '"rate":80'
assert_contains "--json carries proxy_limit" "$jout" '"proxy_limit"'
assert_contains "--json caveat denies attribution" "$jout" "NOT caller attribution"

EMPTY_DENOM="$TMP/empty-denominator.jsonl"
{
  row 2026-01-01T00:00:00Z session-flow:handoff s1
  row 2026-01-10T00:00:00Z tdd:principles s1
  row 2026-02-20T00:00:00Z session-flow:handoff s2
} >"$EMPTY_DENOM"

out="$(bash "$SUT" --events "$EMPTY_DENOM")"
assert_status "an empty denominator still exits 0 (a withheld reading is a reading)" "$?" 0
assert_contains "an empty denominator withholds" "$out" "WITHHELD"
assert_contains "and says why, in the terms that matter" "$out" "no denominator to take a fraction of"
assert_not_contains "an empty denominator never renders a percentage" "$out" "VERDICT:"

SHORT="$TMP/short-span.jsonl"
{
  for i in 1 2 3 4 5 6; do
    row "2026-01-0${i}T00:00:00Z" implementation:implement "s$i"
    row "2026-01-0${i}T00:05:00Z" tdd:principles "s$i"
  done
} >"$SHORT"

out="$(bash "$SUT" --events "$SHORT")"
assert_contains "a span under the exposure floor withholds" "$out" "below the 30d exposure floor"
assert_not_contains "…and renders no percentage despite a full denominator" "$out" "VERDICT:"
out="$(bash "$SUT" --events "$SHORT" --floor-days 1)"
assert_contains "the same events read once the floor is lowered" "$out" "VERDICT: 100% — 6 of 6"

THIN="$TMP/thin-denominator.jsonl"
{
  row 2026-01-01T00:00:00Z implementation:implement s1
  row 2026-01-01T00:05:00Z tdd:principles s1
  row 2026-03-01T00:00:00Z implementation:implement s2
} >"$THIN"

out="$(bash "$SUT" --events "$THIN")"
assert_contains "a denominator under the session floor withholds" "$out" "below the floor of 5"
assert_not_contains "…and renders no percentage despite a long span" "$out" "VERDICT:"

SPLIT="$TMP/two-sessions.jsonl"
{
  row 2026-01-01T00:00:00Z implementation:implement s1
  row 2026-01-01T00:05:00Z tdd:principles s2
  row 2026-03-01T00:00:00Z session-flow:handoff s1
} >"$SPLIT"

out="$(bash "$SUT" --events "$SPLIT" --floor-groups 1)"
assert_contains "two sessions do not merge" "$out" "VERDICT: 0% — 0 of 1"

MS="$TMP/milliseconds.jsonl"
sed 's/T\([0-9:]*\)Z/T\1.250Z/' "$FULL" >"$MS"
out="$(bash "$SUT" --events "$MS")"
assert_contains "millisecond timestamps, as OTEL and transcripts carry them, read the same" "$out" "VERDICT: 80% — 4 of 5"
assert_contains "…and give the same span" "$out" "(50d, floor 30d)"

DIRTY="$TMP/dirty.jsonl"
cp "$FULL" "$DIRTY"
{
  printf 'this is not json\n'
  printf '{"ts":"2026-01-02T00:00:00Z"}\n'
  printf '{"skill":"tdd:principles","session_id":"s5"}\n'
  printf '{"ts":"2026-01-02T00:00:00Z","skill":"tdd:principles"}\n'
} >>"$DIRTY"

out="$(bash "$SUT" --events "$DIRTY")"
assert_status "a malformed row is not fatal" "$?" 0
assert_contains "…and rows missing a ts or session id are skipped" "$out" "VERDICT: 80% — 4 of 5"

bash "$SUT" --events "$FULL" --pair "nocomma" >/dev/null 2>&1
assert_status "a pair without a comma exits 3" "$?" 3
bash "$SUT" --events "$FULL" --pair "a,b,c" >/dev/null 2>&1
assert_status "a three-name pair exits 3" "$?" 3
bash "$SUT" --events "$FULL" --pair ",b" >/dev/null 2>&1
assert_status "an empty caller exits 3" "$?" 3
bash "$SUT" --events "$FULL" --floor-days "x" >/dev/null 2>&1
assert_status "a non-numeric floor exits 3" "$?" 3
bash "$SUT" --events "$FULL" --bogus >/dev/null 2>&1
assert_status "an unknown flag exits 3" "$?" 3
bash "$SUT" >/dev/null 2>&1
assert_status "a run without --events exits 3" "$?" 3

err="$(bash "$SUT" --events "$TMP/does-not-exist.jsonl" 2>&1)"
assert_status "an absent events file exits 2" "$?" 2
assert_contains "…and names where it looked" "$err" "no readable events file at $TMP/does-not-exist.jsonl"

NOJQ_BIN="$TMP/nojq-bin"
mkdir -p "$NOJQ_BIN"
for nojq_tool in bash sh env cat printf sed awk grep dirname basename mkdir rm date tr head sort; do
  nojq_path="$(real_tool::path "$nojq_tool")" && ln -sf "$nojq_path" "$NOJQ_BIN/$nojq_tool"
done
if [[ -n "$(PATH="$NOJQ_BIN" command -v jq 2>/dev/null)" ]]; then
  fail "the jq-free PATH really has no jq" "jq is still reachable from $NOJQ_BIN"
else
  pass "the jq-free PATH really has no jq"
  PATH="$NOJQ_BIN" bash "$SUT" --events "$FULL" >/dev/null 2>&1
  assert_status "…and the report refuses without jq" "$?" 2
fi

printf '\n%d case(s), %d failure(s)\n' "$CASE_NUM" "$FAILED"
[[ "$FAILED" -eq 0 ]]
