#!/usr/bin/env bash
# test-scope: plugins/source-control/skills/pull-request/scripts/monitor-poll.sh plugins/source-control/skills/pull-request/scripts/fixtures/* lib/fixtures/gh-reads-checks/*/*
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/source-control/skills/pull-request/scripts/monitor-poll-test-helpers.sh
source "$SCRIPT_DIR/monitor-poll-test-helpers.sh"

start_settled() {
  STUB_MERGE_AT=99 STUB_THREADS_COUNT="$1/tcount" \
    start_poll "$1" --pr 5 --no-events --interval "${2:-1}" --until-settled
}

SETL="$TEST_TMPDIR/until-settled"
mkdir -p "$SETL"
echo in_progress >"$SETL/b"
echo in_progress >"$SETL/c"
STUB_B_FILE="$SETL/b" STUB_C_FILE="$SETL/c" start_settled "$SETL"
wait_count "$SETL/tcount" 1
echo completed >"$SETL/b"
wait_count "$SETL/count" 2
sleep 0.3
assert_eq "--until-settled: stays alive after partial pass while c is still pending" "yes" "$(poll_alive)"
echo completed >"$SETL/c"
finish_poll "$SETL"
assert_exit "--until-settled: exits 0 once every pending check settles" 0 "$rc"
assert_contains "--until-settled: prints intermediate b pass" "$out" "b: pass"
assert_contains "--until-settled: prints final c pass" "$out" "c: pass"
assert_not_contains "--until-settled: does not wait for merge" "$out" "MERGED"

SETF="$TEST_TMPDIR/until-settled-fail"
mkdir -p "$SETF"
echo in_progress >"$SETF/b"
STUB_B_FILE="$SETF/b" STUB_B_CONCLUSION='"failure"' STUB_C=in_progress start_settled "$SETF"
wait_count "$SETF/tcount" 1
echo completed >"$SETF/b"
finish_poll "$SETF"
assert_exit "--until-settled fail-fast: exits 0 immediately on check failure" 0 "$rc"
assert_contains "--until-settled fail-fast: emits the failing check" "$out" "b: fail"
assert_not_contains "--until-settled fail-fast: did not wait for c or merge" "$out" "MERGED"

SETT="$TEST_TMPDIR/until-settled-threads"
mkdir -p "$SETT"
echo 0 >"$SETT/threads"
STUB_B=completed STUB_C=in_progress STUB_THREADS_FILE="$SETT/threads" start_settled "$SETT" 0
wait_count "$SETT/tcount" 1
echo 1 >"$SETT/threads"
finish_poll "$SETT"
assert_exit "--until-settled threads: exits 0 immediately on thread count change" 0 "$rc"
assert_contains "--until-settled threads: emits REVIEW-THREADS line" "$out" "REVIEW-THREADS unresolved=1"

out=$(STUB_MERGE_AT=99 STUB_B=completed STUB_C=completed run_poll --no-events --until-settled)
assert_exit "--until-settled already-settled: exits 0 after confirming settled across 2 polls" 0 "$?"
assert_eq "--until-settled already-settled: two consecutive settled polls performed" "2" "$(cat "$TEST_TMPDIR/count")"
assert_contains "--until-settled already-settled: prints SETTLED summary with pass/fail counts" "$out" \
  "SETTLED 1111111111111111111111111111111111111111 pass=3 fail=0"

out=$(STUB_MERGE_AT=99 STUB_B=completed STUB_B_CONCLUSION='"failure"' STUB_C=completed run_poll --no-events --until-settled)
assert_exit "--until-settled already-settled with failure: exits 0" 0 "$?"
assert_contains "--until-settled already-settled with failure: reports fail=1 in SETTLED summary" "$out" \
  "SETTLED 1111111111111111111111111111111111111111 pass=2 fail=1"

SETC="$TEST_TMPDIR/until-settled-codex-clean"
mkdir -p "$SETC"
echo '[]' >"$SETC/comments"
echo in_progress >"$SETC/c"
STUB_ISSUE_COMMENTS_FILE="$SETC/comments" STUB_B=completed STUB_C_FILE="$SETC/c" start_settled "$SETC"
wait_count "$SETC/tcount" 1
jq -c '[. | .updated_at = "2099-01-01T00:00:00Z"]' "$CODEX_SUMMARY_FIXTURE" >"$SETC/comments"
wait_count "$SETC/count" 2
sleep 0.3
assert_eq "--until-settled: clean zero-finding Codex summary does not wake early while c is pending" "yes" "$(poll_alive)"
echo completed >"$SETC/c"
finish_poll "$SETC"
assert_exit "--until-settled: exits 0 after clean Codex summary once c settles" 0 "$rc"
assert_contains "--until-settled: clean Codex summary is still printed" "$out" "COMMENT chatgpt-codex-connector[bot] #7893119087"
assert_contains "--until-settled: prints SETTLED line after c finishes" "$out" "SETTLED 1111111111111111111111111111111111111111 pass=3 fail=0"

SETD="$TEST_TMPDIR/until-settled-codex-findings"
mkdir -p "$SETD"
echo '[]' >"$SETD/comments"
STUB_ISSUE_COMMENTS_FILE="$SETD/comments" STUB_B=completed STUB_C=in_progress start_settled "$SETD"
wait_count "$SETD/tcount" 1
jq -c '[. | .id = 7893119088 | .updated_at = "2099-01-01T00:00:00Z" | .body |= (sub("\"has_any_findings\":false"; "\"has_any_findings\":true") | sub("\"has_unresolved_findings\":false"; "\"has_unresolved_findings\":true"))]' "$CODEX_SUMMARY_FIXTURE" >"$SETD/comments"
finish_poll "$SETD"
assert_exit "--until-settled: Codex summary with findings wakes immediately while c is pending" 0 "$rc"
assert_contains "--until-settled: prints Codex findings comment" "$out" "COMMENT chatgpt-codex-connector[bot] #7893119088"
assert_not_contains "--until-settled: did not print SETTLED on urgent comment wake" "$out" "SETTLED "

SETR="$TEST_TMPDIR/until-settled-codex-running"
mkdir -p "$SETR"
echo '[]' >"$SETR/comments"
echo in_progress >"$SETR/c"
STUB_ISSUE_COMMENTS_FILE="$SETR/comments" STUB_B=completed STUB_C_FILE="$SETR/c" start_settled "$SETR"
wait_count "$SETR/tcount" 1
jq -c '[. | .id = 7893119089 | .updated_at = "2099-01-01T00:00:00Z" | .body |= (sub("\"has_any_findings\":false"; "\"has_any_findings\":null") | sub("\"has_unresolved_findings\":false"; "\"has_unresolved_findings\":null") | sub("\"status\":\"completed\""; "\"status\":\"running\""))]' "$CODEX_SUMMARY_FIXTURE" >"$SETR/comments"
wait_count "$SETR/count" 2
sleep 0.3
assert_eq "--until-settled: Codex running placeholder does not wake early while c is pending" "yes" "$(poll_alive)"
echo completed >"$SETR/c"
finish_poll "$SETR"
assert_exit "--until-settled: exits 0 after Codex running placeholder once c settles" 0 "$rc"
assert_contains "--until-settled: Codex running placeholder comment is still printed" "$out" "COMMENT chatgpt-codex-connector[bot] #7893119089"
assert_contains "--until-settled: prints SETTLED after Codex running placeholder" "$out" "SETTLED 1111111111111111111111111111111111111111 pass=3 fail=0"

SETL="$TEST_TMPDIR/until-settled-codex-lookalike"
mkdir -p "$SETL"
echo '[]' >"$SETL/comments"
STUB_ISSUE_COMMENTS_FILE="$SETL/comments" STUB_B=completed STUB_C=in_progress start_settled "$SETL"
wait_count "$SETL/tcount" 1
jq -c '[. | .id = 7893119090 | .updated_at = "2099-01-01T00:00:00Z" | .user.login = "chatgpt-codex-connector-x" | .user.type = "User"]' "$CODEX_SUMMARY_FIXTURE" >"$SETL/comments"
finish_poll "$SETL"
assert_exit "--until-settled: lookalike non-bot login wakes immediately" 0 "$rc"
assert_contains "--until-settled: prints lookalike comment" "$out" "COMMENT chatgpt-codex-connector-x #7893119090"
assert_not_contains "--until-settled: lookalike login did not wait for SETTLED" "$out" "SETTLED "

SETDEC="$TEST_TMPDIR/until-settled-threads-dec"
mkdir -p "$SETDEC"
echo 1 >"$SETDEC/threads"
echo in_progress >"$SETDEC/c"
STUB_B=completed STUB_C_FILE="$SETDEC/c" STUB_THREADS_FILE="$SETDEC/threads" start_settled "$SETDEC"
wait_count "$SETDEC/tcount" 1
echo 0 >"$SETDEC/threads"
wait_count "$SETDEC/tcount" 2
sleep 0.3
assert_eq "--until-settled: resolving a thread (1->0) does not abort watch while c is pending" "yes" "$(poll_alive)"
echo completed >"$SETDEC/c"
finish_poll "$SETDEC"
assert_exit "--until-settled: exits 0 after thread resolution once c settles" 0 "$rc"
assert_contains "--until-settled: still prints REVIEW-THREADS unresolved=0" "$out" "REVIEW-THREADS unresolved=0"
assert_contains "--until-settled: reaches SETTLED after thread resolution" "$out" "SETTLED 1111111111111111111111111111111111111111 pass=3 fail=0"

SETMC="$TEST_TMPDIR/until-settled-conflict"
mkdir -p "$SETMC"
echo clean >"$SETMC/ms"
STUB_MERGEABLE_STATE_FILE="$SETMC/ms" STUB_B=completed STUB_C=in_progress start_settled "$SETMC"
wait_count "$SETMC/tcount" 1
echo dirty >"$SETMC/ms"
finish_poll "$SETMC"
assert_exit "--until-settled: merge conflict (dirty) wakes immediately" 0 "$rc"
assert_contains "--until-settled: emits MERGE-CONFLICT line" "$out" "MERGE-CONFLICT mergeable_state=dirty"
assert_not_contains "--until-settled: did not wait for SETTLED on merge conflict" "$out" "SETTLED "

SETMC0="$TEST_TMPDIR/until-settled-conflict-baseline"
mkdir -p "$SETMC0"
echo dirty >"$SETMC0/ms"
echo in_progress >"$SETMC0/c"
STUB_MERGEABLE_STATE_FILE="$SETMC0/ms" STUB_B=completed STUB_C_FILE="$SETMC0/c" start_settled "$SETMC0"
wait_count "$SETMC0/tcount" 1
echo unknown >"$SETMC0/ms"
wait_count "$SETMC0/count" 2
echo dirty >"$SETMC0/ms"
wait_count "$SETMC0/count" 3
sleep 0.3
assert_eq "--until-settled: pre-existing dirty across unknown->dirty does not wake early" "yes" "$(poll_alive)"
echo completed >"$SETMC0/c"
finish_poll "$SETMC0"
assert_exit "--until-settled: exits 0 after pre-existing dirty once c settles" 0 "$rc"
assert_not_contains "--until-settled: no spurious MERGE-CONFLICT on pre-existing dirty" "$out" "MERGE-CONFLICT"
assert_contains "--until-settled: settles normally after pre-existing dirty" "$out" "SETTLED 1111111111111111111111111111111111111111 pass=3 fail=0"

out=$(MONITOR_POLL_SETTLE_POLLS=1 STUB_MERGE_AT=99 STUB_B=completed STUB_C=completed run_poll --no-events --until-settled)
assert_exit "--until-settled MONITOR_POLL_SETTLE_POLLS=1: exits 0" 0 "$?"
assert_eq "--until-settled MONITOR_POLL_SETTLE_POLLS=1: settles in 1 poll" "1" "$(cat "$TEST_TMPDIR/count")"

out=$(MONITOR_POLL_SETTLE_POLLS=0 STUB_MERGE_AT=99 STUB_B=completed STUB_C=completed run_poll --no-events --until-settled)
assert_exit "--until-settled MONITOR_POLL_SETTLE_POLLS=0: invalid value falls back cleanly" 0 "$?"
assert_eq "--until-settled MONITOR_POLL_SETTLE_POLLS=0: falls back to 2 polls" "2" "$(cat "$TEST_TMPDIR/count")"

out=$(MONITOR_POLL_SETTLE_POLLS=x STUB_MERGE_AT=99 STUB_B=completed STUB_C=completed run_poll --no-events --until-settled)
assert_exit "--until-settled MONITOR_POLL_SETTLE_POLLS=x: non-numeric falls back cleanly" 0 "$?"
assert_eq "--until-settled MONITOR_POLL_SETTLE_POLLS=x: falls back to 2 polls" "2" "$(cat "$TEST_TMPDIR/count")"

SETH="$TEST_TMPDIR/until-settled-head-reset"
mkdir -p "$SETH"
echo 1111111111111111111111111111111111111111 >"$SETH/sha"
STUB_HEAD_SHA_FILE="$SETH/sha" STUB_B=completed STUB_C=completed start_settled "$SETH"
wait_count "$SETH/tcount" 1
echo 2222222222222222222222222222222222222222 >"$SETH/sha"
finish_poll "$SETH"
assert_exit "--until-settled head SHA change: resets streak and settles on new head" 0 "$rc"
assert_eq "--until-settled head SHA change: took 3 polls (1 on old head + 2 on new head)" "3" "$(cat "$SETH/count")"
assert_contains "--until-settled head SHA change: prints SETTLED with new head SHA" "$out" \
  "SETTLED 2222222222222222222222222222222222222222 pass=3 fail=0"

SETEV="$TEST_TMPDIR/until-settled-events-confirm"
mkdir -p "$SETEV"
POLL_TIMEOUT=10 STUB_EV_MODE=silent STUB_MERGE_AT=99 STUB_B=completed STUB_C=completed \
  start_poll "$SETEV" --pr 5 --safety-interval 60 --interval 1 --until-settled
finish_poll "$SETEV"
assert_exit "--until-settled events mode: confirms settlement within INTERVAL rather than SAFETY_INTERVAL" 0 "$rc"
assert_eq "--until-settled events mode: ran 2 polls" "2" "$(cat "$SETEV/count")"
assert_contains "--until-settled events mode: printed SETTLED summary" "$out" \
  "SETTLED 1111111111111111111111111111111111111111 pass=3 fail=0"

[[ $FAILED -eq 0 ]] || exit 1
exit 0
