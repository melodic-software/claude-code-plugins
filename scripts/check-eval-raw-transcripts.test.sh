#!/usr/bin/env bash
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2

SCRIPT="$SELF_DIR/check-eval-raw-transcripts.sh"
TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

assert_eq() {
  local name="$1" got="$2" want="$3"
  if [[ "$got" == "$want" ]]; then ok "$name"; else bad "$name" "want '$want', got '$got'"; fi
}

assert_contains() {
  local name="$1" hay="$2" needle="$3"
  if [[ "$hay" == *"$needle"* ]]; then ok "$name"; else bad "$name" "missing '$needle' in '$hay'"; fi
}

run_check() {
  local dir="$1"
  OUT=""
  ERR=""
  RC=0
  local outf="$TMP/out" errf="$TMP/err"
  CHECK_DATA_ROOT="$dir" bash "$SCRIPT" --check >"$outf" 2>"$errf" || RC=$?
  OUT="$(cat "$outf")"
  ERR="$(cat "$errf")"
}

t="$TMP/clean"
mkdir -p "$t/plugins/demo/evals/case-1/fixtures"
printf 'transcript: /home/<user>/.claude/projects/-proj/abc.jsonl\n' >"$t/plugins/demo/evals/case-1/fixtures/handoff.md"
printf 'prompt: synthetic prompt\n' >"$t/plugins/demo/evals/case-1/prompt.md"
run_check "$t"
assert_eq "clean eval tree exits 0" "$RC" "0"
assert_contains "clean eval tree prints summary on stdout" "$OUT" "2 eval file(s) clean"
assert_eq "clean eval tree prints nothing on stderr" "$ERR" ""

t="$TMP/producer-capture"
mkdir -p "$t/plugins/demo/evals/case-producer/fixtures"
CAPTURE_FIXTURE="$SELF_DIR/../plugins/harness-ops/skills/audit-skill-visibility/tests/fixtures/transcript.capture.jsonl"
cp "$CAPTURE_FIXTURE" "$t/plugins/demo/evals/case-producer/fixtures/transcript.capture.jsonl"
run_check "$t"
assert_eq "captured producer transcript fixture exits 1" "$RC" "1"
assert_contains "captured producer transcript reported on stderr" "$ERR" "raw Claude Code session JSONL transcript markers"

t="$TMP/raw-jsonl"
mkdir -p "$t/plugins/demo/skills/run/evals/fixtures"
printf '{"parentUuid":"u1","sessionId":"s1","type":"assistant"}\n' >"$t/plugins/demo/skills/run/evals/fixtures/session.jsonl"
run_check "$t"
assert_eq "raw session JSONL exits 1" "$RC" "1"
assert_contains "raw session JSONL reported on stderr" "$ERR" "raw Claude Code session JSONL transcript markers"

t="$TMP/raw-turns"
mkdir -p "$t/plugins/demo/evals/case-2"
printf '{"parentUuid":"u1","requestId":"req_01","type":"assistant"}\n' >"$t/plugins/demo/evals/case-2/raw.jsonl"
run_check "$t"
assert_eq "raw parentUuid+requestId transcript exits 1" "$RC" "1"
assert_contains "raw parentUuid+requestId transcript reported on stderr" "$ERR" "raw Claude Code session JSONL transcript markers"

RC=0
bash "$SCRIPT" --unknown >"$TMP/out" 2>"$TMP/err" || RC=$?
ERR="$(cat "$TMP/err")"
assert_eq "unknown flag exits 2" "$RC" "2"
assert_contains "unknown flag prints usage on stderr" "$ERR" "usage:"

RC=0
bash "$SCRIPT" --check --extra >"$TMP/out" 2>"$TMP/err" || RC=$?
assert_eq "extra trailing argument exits 2" "$RC" "2"

RC=0
bash "$SCRIPT" "" >"$TMP/out" 2>"$TMP/err" || RC=$?
assert_eq "explicit empty argument exits 2" "$RC" "2"

test_harness::report
