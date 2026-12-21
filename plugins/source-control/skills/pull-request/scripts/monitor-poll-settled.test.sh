#!/usr/bin/env bash
# test-scope: plugins/source-control/skills/pull-request/scripts/monitor-poll.sh plugins/source-control/skills/pull-request/scripts/fixtures/* lib/fixtures/gh-reads-checks/*/*
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/source-control/skills/pull-request/scripts/monitor-poll-test-helpers.sh
source "$SCRIPT_DIR/monitor-poll-test-helpers.sh"

SETL="$TEST_TMPDIR/until-settled"
mkdir -p "$SETL"
echo in_progress >"$SETL/b"
echo in_progress >"$SETL/c"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$SETL/count" \
  STUB_THREADS_COUNT="$SETL/tcount" \
  STUB_MERGE_AT=99 \
  STUB_B_FILE="$SETL/b" \
  STUB_C_FILE="$SETL/c" \
  timeout 15 bash "$POLL" --pr 5 --no-events --interval 1 --until-settled --checkout "$CHECKOUT" >"$SETL/out" 2>&1) &
mp_pid=$!
wait_count "$SETL/tcount" 1
echo completed >"$SETL/b"
wait_count "$SETL/count" 2
sleep 0.3
if kill -0 "$mp_pid" 2>/dev/null; then
  still_running=yes
else
  still_running=no
fi
assert_eq "--until-settled: stays alive after partial pass while c is still pending" "yes" "$still_running"
echo completed >"$SETL/c"
wait "$mp_pid"
rc=$?
out=$(cat "$SETL/out")
assert_exit "--until-settled: exits 0 once every pending check settles" 0 "$rc"
assert_contains "--until-settled: prints intermediate b pass" "$out" "b: pass"
assert_contains "--until-settled: prints final c pass" "$out" "c: pass"
assert_not_contains "--until-settled: does not wait for merge" "$out" "MERGED"

SETF="$TEST_TMPDIR/until-settled-fail"
mkdir -p "$SETF"
echo in_progress >"$SETF/b"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$SETF/count" \
  STUB_THREADS_COUNT="$SETF/tcount" \
  STUB_MERGE_AT=99 \
  STUB_B_FILE="$SETF/b" \
  STUB_B_CONCLUSION='"failure"' \
  STUB_C=in_progress \
  timeout 15 bash "$POLL" --pr 5 --no-events --interval 1 --until-settled --checkout "$CHECKOUT" >"$SETF/out" 2>&1) &
mp_pid=$!
wait_count "$SETF/tcount" 1
echo completed >"$SETF/b"
wait "$mp_pid"
rc=$?
out=$(cat "$SETF/out")
assert_exit "--until-settled fail-fast: exits 0 immediately on check failure" 0 "$rc"
assert_contains "--until-settled fail-fast: emits the failing check" "$out" "b: fail"
assert_not_contains "--until-settled fail-fast: did not wait for c or merge" "$out" "MERGED"

SETT="$TEST_TMPDIR/until-settled-threads"
mkdir -p "$SETT"
echo 0 >"$SETT/threads"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$SETT/count" \
  STUB_MERGE_AT=99 \
  STUB_B=completed \
  STUB_C=in_progress \
  STUB_THREADS_FILE="$SETT/threads" \
  STUB_THREADS_COUNT="$SETT/tcount" \
  timeout 15 bash "$POLL" --pr 5 --no-events --interval 0 --until-settled --checkout "$CHECKOUT" >"$SETT/out" 2>&1) &
mp_pid=$!
wait_count "$SETT/tcount" 1
echo 1 >"$SETT/threads"
wait "$mp_pid"
rc=$?
out=$(cat "$SETT/out")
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
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$SETC/count" \
  STUB_THREADS_COUNT="$SETC/tcount" \
  STUB_ISSUE_COMMENTS_FILE="$SETC/comments" \
  STUB_MERGE_AT=99 \
  STUB_B=completed \
  STUB_C_FILE="$SETC/c" \
  timeout 15 bash "$POLL" --pr 5 --no-events --interval 1 --until-settled --checkout "$CHECKOUT" >"$SETC/out" 2>&1) &
mp_pid=$!
wait_count "$SETC/tcount" 1
jq -c '[. | .updated_at = "2099-01-01T00:00:00Z"]' "$CODEX_SUMMARY_FIXTURE" >"$SETC/comments"
wait_count "$SETC/count" 2
sleep 0.3
if kill -0 "$mp_pid" 2>/dev/null; then
  still_running=yes
else
  still_running=no
fi
assert_eq "--until-settled: clean zero-finding Codex summary does not wake early while c is pending" "yes" "$still_running"
echo completed >"$SETC/c"
wait "$mp_pid"
rc=$?
out=$(cat "$SETC/out")
assert_exit "--until-settled: exits 0 after clean Codex summary once c settles" 0 "$rc"
assert_contains "--until-settled: clean Codex summary is still printed" "$out" "COMMENT chatgpt-codex-connector[bot] #7893119087"
assert_contains "--until-settled: prints SETTLED line after c finishes" "$out" "SETTLED 1111111111111111111111111111111111111111 pass=3 fail=0"

SETD="$TEST_TMPDIR/until-settled-codex-findings"
mkdir -p "$SETD"
echo '[]' >"$SETD/comments"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$SETD/count" \
  STUB_THREADS_COUNT="$SETD/tcount" \
  STUB_ISSUE_COMMENTS_FILE="$SETD/comments" \
  STUB_MERGE_AT=99 \
  STUB_B=completed \
  STUB_C=in_progress \
  timeout 15 bash "$POLL" --pr 5 --no-events --interval 1 --until-settled --checkout "$CHECKOUT" >"$SETD/out" 2>&1) &
mp_pid=$!
wait_count "$SETD/tcount" 1
jq -c '[. | .id = 7893119088 | .updated_at = "2099-01-01T00:00:00Z" | .body |= (sub("\"has_any_findings\":false"; "\"has_any_findings\":true") | sub("\"has_unresolved_findings\":false"; "\"has_unresolved_findings\":true"))]' "$CODEX_SUMMARY_FIXTURE" >"$SETD/comments"
wait "$mp_pid"
rc=$?
out=$(cat "$SETD/out")
assert_exit "--until-settled: Codex summary with findings wakes immediately while c is pending" 0 "$rc"
assert_contains "--until-settled: prints Codex findings comment" "$out" "COMMENT chatgpt-codex-connector[bot] #7893119088"
assert_not_contains "--until-settled: did not print SETTLED on urgent comment wake" "$out" "SETTLED "

SETR="$TEST_TMPDIR/until-settled-codex-running"
mkdir -p "$SETR"
echo '[]' >"$SETR/comments"
echo in_progress >"$SETR/c"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$SETR/count" \
  STUB_THREADS_COUNT="$SETR/tcount" \
  STUB_ISSUE_COMMENTS_FILE="$SETR/comments" \
  STUB_MERGE_AT=99 \
  STUB_B=completed \
  STUB_C_FILE="$SETR/c" \
  timeout 15 bash "$POLL" --pr 5 --no-events --interval 1 --until-settled --checkout "$CHECKOUT" >"$SETR/out" 2>&1) &
mp_pid=$!
wait_count "$SETR/tcount" 1
jq -c '[. | .id = 7893119089 | .updated_at = "2099-01-01T00:00:00Z" | .body |= (sub("\"has_any_findings\":false"; "\"has_any_findings\":null") | sub("\"has_unresolved_findings\":false"; "\"has_unresolved_findings\":null") | sub("\"status\":\"completed\""; "\"status\":\"running\""))]' "$CODEX_SUMMARY_FIXTURE" >"$SETR/comments"
wait_count "$SETR/count" 2
sleep 0.3
if kill -0 "$mp_pid" 2>/dev/null; then
  still_running=yes
else
  still_running=no
fi
assert_eq "--until-settled: Codex running placeholder does not wake early while c is pending" "yes" "$still_running"
echo completed >"$SETR/c"
wait "$mp_pid"
rc=$?
out=$(cat "$SETR/out")
assert_exit "--until-settled: exits 0 after Codex running placeholder once c settles" 0 "$rc"
assert_contains "--until-settled: Codex running placeholder comment is still printed" "$out" "COMMENT chatgpt-codex-connector[bot] #7893119089"
assert_contains "--until-settled: prints SETTLED after Codex running placeholder" "$out" "SETTLED 1111111111111111111111111111111111111111 pass=3 fail=0"

SETL="$TEST_TMPDIR/until-settled-codex-lookalike"
mkdir -p "$SETL"
echo '[]' >"$SETL/comments"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$SETL/count" \
  STUB_THREADS_COUNT="$SETL/tcount" \
  STUB_ISSUE_COMMENTS_FILE="$SETL/comments" \
  STUB_MERGE_AT=99 \
  STUB_B=completed \
  STUB_C=in_progress \
  timeout 15 bash "$POLL" --pr 5 --no-events --interval 1 --until-settled --checkout "$CHECKOUT" >"$SETL/out" 2>&1) &
mp_pid=$!
wait_count "$SETL/tcount" 1
jq -c '[. | .id = 7893119090 | .updated_at = "2099-01-01T00:00:00Z" | .user.login = "chatgpt-codex-connector-x" | .user.type = "User"]' "$CODEX_SUMMARY_FIXTURE" >"$SETL/comments"
wait "$mp_pid"
rc=$?
out=$(cat "$SETL/out")
assert_exit "--until-settled: lookalike non-bot login wakes immediately" 0 "$rc"
assert_contains "--until-settled: prints lookalike comment" "$out" "COMMENT chatgpt-codex-connector-x #7893119090"
assert_not_contains "--until-settled: lookalike login did not wait for SETTLED" "$out" "SETTLED "

SETDEC="$TEST_TMPDIR/until-settled-threads-dec"
mkdir -p "$SETDEC"
echo 1 >"$SETDEC/threads"
echo in_progress >"$SETDEC/c"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$SETDEC/count" \
  STUB_MERGE_AT=99 \
  STUB_B=completed \
  STUB_C_FILE="$SETDEC/c" \
  STUB_THREADS_FILE="$SETDEC/threads" \
  STUB_THREADS_COUNT="$SETDEC/tcount" \
  timeout 15 bash "$POLL" --pr 5 --no-events --interval 1 --until-settled --checkout "$CHECKOUT" >"$SETDEC/out" 2>&1) &
mp_pid=$!
wait_count "$SETDEC/tcount" 1
echo 0 >"$SETDEC/threads"
wait_count "$SETDEC/tcount" 2
sleep 0.3
if kill -0 "$mp_pid" 2>/dev/null; then
  still_running=yes
else
  still_running=no
fi
assert_eq "--until-settled: resolving a thread (1->0) does not abort watch while c is pending" "yes" "$still_running"
echo completed >"$SETDEC/c"
wait "$mp_pid"
rc=$?
out=$(cat "$SETDEC/out")
assert_exit "--until-settled: exits 0 after thread resolution once c settles" 0 "$rc"
assert_contains "--until-settled: still prints REVIEW-THREADS unresolved=0" "$out" "REVIEW-THREADS unresolved=0"
assert_contains "--until-settled: reaches SETTLED after thread resolution" "$out" "SETTLED 1111111111111111111111111111111111111111 pass=3 fail=0"

SETMC="$TEST_TMPDIR/until-settled-conflict"
mkdir -p "$SETMC"
echo clean >"$SETMC/ms"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$SETMC/count" \
  STUB_THREADS_COUNT="$SETMC/tcount" \
  STUB_MERGEABLE_STATE_FILE="$SETMC/ms" \
  STUB_MERGE_AT=99 \
  STUB_B=completed \
  STUB_C=in_progress \
  timeout 15 bash "$POLL" --pr 5 --no-events --interval 1 --until-settled --checkout "$CHECKOUT" >"$SETMC/out" 2>&1) &
mp_pid=$!
wait_count "$SETMC/tcount" 1
echo dirty >"$SETMC/ms"
wait "$mp_pid"
rc=$?
out=$(cat "$SETMC/out")
assert_exit "--until-settled: merge conflict (dirty) wakes immediately" 0 "$rc"
assert_contains "--until-settled: emits MERGE-CONFLICT line" "$out" "MERGE-CONFLICT mergeable_state=dirty"
assert_not_contains "--until-settled: did not wait for SETTLED on merge conflict" "$out" "SETTLED "

SETMC0="$TEST_TMPDIR/until-settled-conflict-baseline"
mkdir -p "$SETMC0"
echo dirty >"$SETMC0/ms"
echo in_progress >"$SETMC0/c"
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$SETMC0/count" \
  STUB_THREADS_COUNT="$SETMC0/tcount" \
  STUB_MERGEABLE_STATE_FILE="$SETMC0/ms" \
  STUB_MERGE_AT=99 \
  STUB_B=completed \
  STUB_C_FILE="$SETMC0/c" \
  timeout 15 bash "$POLL" --pr 5 --no-events --interval 1 --until-settled --checkout "$CHECKOUT" >"$SETMC0/out" 2>&1) &
mp_pid=$!
wait_count "$SETMC0/tcount" 1
echo unknown >"$SETMC0/ms"
wait_count "$SETMC0/count" 2
echo dirty >"$SETMC0/ms"
wait_count "$SETMC0/count" 3
sleep 0.3
if kill -0 "$mp_pid" 2>/dev/null; then
  still_running=yes
else
  still_running=no
fi
assert_eq "--until-settled: pre-existing dirty across unknown->dirty does not wake early" "yes" "$still_running"
echo completed >"$SETMC0/c"
wait "$mp_pid"
rc=$?
out=$(cat "$SETMC0/out")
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
(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$SETH/count" \
  STUB_THREADS_COUNT="$SETH/tcount" \
  STUB_HEAD_SHA_FILE="$SETH/sha" \
  STUB_MERGE_AT=99 \
  STUB_B=completed \
  STUB_C=completed \
  timeout 15 bash "$POLL" --pr 5 --no-events --interval 1 --until-settled --checkout "$CHECKOUT" >"$SETH/out" 2>&1) &
mp_pid=$!
wait_count "$SETH/tcount" 1
echo 2222222222222222222222222222222222222222 >"$SETH/sha"
wait "$mp_pid"
rc=$?
out=$(cat "$SETH/out")
assert_exit "--until-settled head SHA change: resets streak and settles on new head" 0 "$rc"
assert_eq "--until-settled head SHA change: took 3 polls (1 on old head + 2 on new head)" "3" "$(cat "$SETH/count")"
assert_contains "--until-settled head SHA change: prints SETTLED with new head SHA" "$out" \
  "SETTLED 2222222222222222222222222222222222222222 pass=3 fail=0"

SETEV="$TEST_TMPDIR/until-settled-events-confirm"
mkdir -p "$SETEV"
out=$(cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" \
  GH_STUB_COUNT="$SETEV/count" \
  STUB_EV_MODE=silent \
  STUB_MERGE_AT=99 \
  STUB_B=completed \
  STUB_C=completed \
  timeout 10 bash "$POLL" --pr 5 --safety-interval 60 --interval 1 --until-settled --checkout "$CHECKOUT" 2>&1)
assert_exit "--until-settled events mode: confirms settlement within INTERVAL rather than SAFETY_INTERVAL" 0 "$?"
assert_eq "--until-settled events mode: ran 2 polls" "2" "$(cat "$SETEV/count")"
assert_contains "--until-settled events mode: printed SETTLED summary" "$out" \
  "SETTLED 1111111111111111111111111111111111111111 pass=3 fail=0"

[[ $FAILED -eq 0 ]] || exit 1
exit 0
