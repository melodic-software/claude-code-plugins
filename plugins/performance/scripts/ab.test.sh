#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
AB="$SCRIPT_DIR/ab.sh"
readonly AB

# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"

run_ab() { capture bash "$AB" "$@"; }

NOOP="sleep 0.01"

run_ab --a "$NOOP" --b "$NOOP" --iterations 4 --warmup 1 --min-pairs 4 \
  --label-a "A (baseline)" --label-b "B (candidate)"
assert_eq "a serial run exits 0" "0" "$RUN_RC"
assert_contains "the baseline arm is summarized" "A (baseline)" "$RUN_OUT"
assert_contains "the comparison arm is summarized" "B (candidate)" "$RUN_OUT"
assert_contains "every sample is accounted for" "n=4" "$RUN_OUT"
assert_contains "the paired ratio is reported for a serial run" "median_paired_ratio" "$RUN_OUT"

# discriminating-skip-required: this is the only end-to-end proof that ab.sh
run_ab --a "$NOOP" --b "$NOOP" --iterations 4 --warmup 0
assert_eq "the default-floor run exits 0" "0" "$RUN_RC"
assert_contains "the headline ratio is refused below the floor" \
  "median_paired_ratio=REFUSED(pairs=4<20)" "$RUN_OUT"

# discriminating-skip-required: this case is the only end-to-end proof that
run_ab --a "$NOOP" --b "$NOOP" --iterations 4 --warmup 0 --concurrency 2
assert_eq "a concurrent run exits 0" "0" "$RUN_RC"
assert_contains "the ratio is suppressed" "SUPPRESSED: concurrency=2" "$RUN_OUT"
assert_not_contains "no paired ratio under concurrency" "median_paired_ratio" "$RUN_OUT"
assert_contains "the per-arm percentiles are still reported" "n=4" "$RUN_OUT"

# discriminating-skip-required: the rc census is the only place a fabricated
# exit code would surface, so this assertion is the whole proof.
# shellcheck disable=SC2016  # $line belongs to the inner `bash -c`, not to this shell
run_ab --a 'read -r line; [[ "$line" == "payload" ]]' --b 'sleep 0.01' \
  --iterations 4 --warmup 0 --stdin 'payload'
assert_eq "a run with stdin exits 0" "0" "$RUN_RC"
assert_contains "the reading arm reports its own exit code" "rc={0: 4}" "$RUN_OUT"
assert_not_contains "an undrained stdin does not fabricate exit code 141" "141:" "$RUN_OUT"
if [[ "$(printf '%s' "$RUN_OUT" | grep -c 'rc={0: 4}')" == "2" ]]; then
  pass "both arms report a clean exit-code census"
else
  fail "both arms report a clean exit-code census" "two rc={0: 4} lines" "$RUN_OUT"
fi

run_ab --a "$NOOP" --b "/nonexistent/definitely-not-here" --iterations 2 --warmup 0
assert_eq "an arm exiting 127 is refused" "2" "$RUN_RC"
assert_contains "the refusal names the false-green shape" "classic false green" "$RUN_OUT"

capture env PERF_AB_SIMULATE_NO_CLOCK=1 bash "$AB" --a "$NOOP" --b "$NOOP" --iterations 2
assert_eq "a missing EPOCHREALTIME is refused" "2" "$RUN_RC"
assert_contains "the refusal rejects a date(1) fallback" "Refusing to fall back" "$RUN_OUT"

# discriminating-skip-required: this case is the only cover for the decimal
capture env PERF_AB_SIMULATE_COMMA_CLOCK=1 bash "$AB" --a "$NOOP" --b "$NOOP" --iterations 2
assert_eq "the simulated comma clock is refused" "2" "$RUN_RC"
assert_contains "the simulated branch declares itself" "SIMULATED:" "$RUN_OUT"
assert_contains "the simulated branch denies a real observation" "No real defect was observed" "$RUN_OUT"
assert_not_contains "the simulated branch does not blame LC_NUMERIC" \
  "is rendering it with a comma" "$RUN_OUT"

COMMA_LOCALE=""
for candidate in de_DE.UTF-8 de_DE.utf8 de_DE fr_FR.UTF-8 fr_FR.utf8 fr_FR; do
  if [[ "$(LC_ALL="$candidate" bash -c 'printf %s "$EPOCHREALTIME"' 2>/dev/null)" == *,* ]]; then
    COMMA_LOCALE="$candidate"
    break
  fi
done
if [[ -n "$COMMA_LOCALE" ]]; then
  capture env LC_ALL="$COMMA_LOCALE" bash "$AB" --a "$NOOP" --b "$NOOP" --iterations 2
  assert_eq "a real comma-decimal locale is refused" "2" "$RUN_RC"
  assert_contains "the real refusal declines to change the subject's environment" \
    "alter the environment the SUBJECT runs in" "$RUN_OUT"
  # discriminating-skip-required: a refusal whose suggested remedy does not work
  assert_contains "the refusal names LC_ALL as the overriding variable" \
    "it OVERRIDES LC_NUMERIC" "$RUN_OUT"
  capture env LC_ALL=C bash "$AB" --a "$NOOP" --b "$NOOP" \
    --iterations 2 --warmup 0 --min-pairs 2
  assert_eq "the remedy the refusal names actually runs" "0" "$RUN_RC"

  capture env -u LC_ALL LANG="$COMMA_LOCALE" bash "$AB" --a "$NOOP" --b "$NOOP" \
    --iterations 2
  if [[ "$RUN_RC" == "2" ]]; then
    assert_contains "with LANG only, the refusal names LC_NUMERIC" "LC_NUMERIC=C" "$RUN_OUT"
    capture env -u LC_ALL LANG="$COMMA_LOCALE" LC_NUMERIC=C bash "$AB" --a "$NOOP" \
      --b "$NOOP" --iterations 2 --warmup 0 --min-pairs 2
    assert_eq "the LANG-only remedy actually runs" "0" "$RUN_RC"
  else
    printf 'SKIP: LANG alone did not produce a comma clock on this host\n' >&2
  fi
else
  printf 'SKIP: no comma-decimal locale on this host; the real-locale arm of the clock check did not run\n' >&2
fi

run_ab --a "$NOOP" --b "$NOOP" --iterations 0
assert_eq "zero iterations is refused" "2" "$RUN_RC"
assert_contains "the refusal explains the empty sample set" "no percentile to report" "$RUN_OUT"

run_ab --a "$NOOP" --b "$NOOP" --iterations many
assert_eq "a non-numeric iteration count is refused" "2" "$RUN_RC"

run_ab --b "$NOOP" --iterations 2
assert_eq "a missing --a is refused" "2" "$RUN_RC"

run_ab --a "bash D:/repo/hook.sh" --b "$NOOP" --iterations 2
assert_eq "a drive-letter path inside an arm command is refused" "2" "$RUN_RC"
assert_contains "the refusal names the 127 shape" "exits 127 in both arms" "$RUN_OUT"

run_ab --help
assert_contains "--help lists --percentiles" "--percentiles <list>" "$RUN_OUT"

run_ab --a "$NOOP" --b "$NOOP" --iterations 4 --warmup 0 --percentiles 50,99
assert_eq "a --percentiles run exits 0" "0" "$RUN_RC"
if [[ "$(printf '%s' "$RUN_OUT" | grep -c 'p99=REFUSED(n=4<100)')" == "2" ]]; then
  pass "both arms report the listed p99"
else
  fail "both arms report the listed p99" "two p99=REFUSED(n=4<100) cells" "$RUN_OUT"
fi
assert_not_contains "an unlisted p95 is not reported per arm" " p95=" "$RUN_OUT"

run_ab --a "$NOOP" --b "$NOOP" --iterations 2 --warmup 0 --percentiles 0,95
assert_eq "an invalid percentile list is refused" "2" "$RUN_RC"
assert_contains "the refusal names the bad entry" "BENCH_PERCENTILES entry '0'" "$RUN_OUT"

# The two-letter arm-order tokens below read as misspellings to typos.
# spellchecker:off
ORDER_DIR="$(mktemp -d)" || exit 2
ORDER_FIXTURE="$ORDER_DIR/order-bytes"
ORDER_LOG="$ORDER_DIR/arm-log"
trap 'rm -rf "$ORDER_DIR"' EXIT
printf '\000\001\001\000\003\003\002\004\005\006\007\007\010\012\011\013\014\015\016\016' >"$ORDER_FIXTURE"
EXPECTED_ORDER="arm_order=AB BA BA AB BA BA AB AB BA AB BA BA AB AB BA BA AB BA AB AB"
# shellcheck disable=SC2016  # $AB_TEST_LOG belongs to the inner `bash -c`, not to this shell
LOG_A='printf A >>"$AB_TEST_LOG"; sleep 0.01'
# shellcheck disable=SC2016  # as above
LOG_B='printf B >>"$AB_TEST_LOG"; sleep 0.01'

run_ordered() {
  : >"$ORDER_LOG"
  capture env AB_TEST_LOG="$ORDER_LOG" PERF_AB_ORDER_SOURCE="$ORDER_FIXTURE" \
    bash "$AB" --a "$LOG_A" --b "$LOG_B" --iterations 20 --warmup 0 --min-pairs 20
}

run_ordered
assert_eq "a run with an order source exits 0" "0" "$RUN_RC"
assert_eq "the order follows the source's bytes, not parity alternation" \
  "$EXPECTED_ORDER" "$(printf '%s\n' "$RUN_OUT" | grep '^arm_order=')"
assert_eq "each iteration runs each arm once, in the recorded order" \
  "AB$(printf '%s' "${EXPECTED_ORDER#arm_order=}" | tr -d ' ')" "$(cat "$ORDER_LOG")"

run_ordered
assert_eq "the same order source reproduces the same order" \
  "$EXPECTED_ORDER" "$(printf '%s\n' "$RUN_OUT" | grep '^arm_order=')"

printf '\000\001' >"$ORDER_FIXTURE"
run_ordered
assert_eq "an order source shorter than the iterations is refused" "2" "$RUN_RC"
assert_contains "the refusal names the order source" "PERF_AB_ORDER_SOURCE" "$RUN_OUT"

run_ab --a "$NOOP" --b "$NOOP" --iterations 6 --warmup 0 --min-pairs 6
assert_eq "a run with the default order source exits 0" "0" "$RUN_RC"
if grep -Eq '^arm_order=(AB|BA)( (AB|BA)){5}$' <<<"$RUN_OUT"; then
  pass "the default source records one AB or BA per iteration"
else
  fail "the default source records one AB or BA per iteration" "arm_order= with 6 tokens" "$RUN_OUT"
fi
# spellchecker:on

run_ab --a "$NOOP" --b "$NOOP" --iterations 08 --warmup 00 --min-pairs 8
assert_eq "a count with a leading zero is decimal" "0" "$RUN_RC"
assert_contains "the leading-zero count runs every iteration" "n=8" "$RUN_OUT"

run_ab --b "$NOOP" --a
assert_eq "an option with no value is refused" "2" "$RUN_RC"
assert_contains "the refusal names the option" "--a needs a value" "$RUN_OUT"

mkdir "$ORDER_DIR/live"
cat >"$ORDER_DIR/writer" <<'EOF'
touch "$AB_LIVE/$$"
ls "$AB_LIVE" | grep -c . >>"$AB_LIVE.peak"
sleep 0.2
rm "$AB_LIVE/$$"
EOF
capture env AB_LIVE="$ORDER_DIR/live" bash "$AB" --a "bash '$ORDER_DIR/writer'" --b "bash '$ORDER_DIR/writer'" \
  --iterations 3 --warmup 0 --concurrency 3
assert_eq "a concurrent writer run exits 0" "0" "$RUN_RC"
assert_eq "no more than --concurrency writers run at once" "3" "$(sort -n "$ORDER_DIR/live.peak" | tail -1)"

[[ "${FAILED:-0}" -eq 0 ]] || exit 1
echo "OK: ab interleaving and refusals"
exit 0
