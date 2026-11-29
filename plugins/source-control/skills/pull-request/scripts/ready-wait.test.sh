#!/usr/bin/env bash

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/ready-wait.sh"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=../../../scripts/test-helpers.sh
source "$SCRIPT_DIR/../../../scripts/test-helpers.sh"

SHA=1111111111111111111111111111111111111111
OTHER=2222222222222222222222222222222222222222
NL=$'\n'

STUB_DIR="$TEST_TMPDIR/stubs"
mkdir -p "$STUB_DIR"
cat >"$STUB_DIR/sleep" <<'STUB_EOF'
#!/usr/bin/env bash
echo x >>"$STUB_STATE/slept"
STUB_EOF
cat >"$STUB_DIR/gh" <<'STUB_EOF'
#!/usr/bin/env bash
case "$1 $2" in
"pr view") kind=heads ;;
"run list") kind=runs ;;
*) exit 1 ;;
esac
echo "$*" >>"$STUB_STATE/calls"
n=$(($(cat "$STUB_STATE/$kind.n" 2>/dev/null || echo 0) + 1))
echo "$n" >"$STUB_STATE/$kind.n"
line=$(sed -n "${n}p" "$STUB_STATE/$kind")
[[ -n "$line" ]] || line=$(tail -n 1 "$STUB_STATE/$kind")
[[ "$line" == FAIL ]] && exit 1
[[ "$line" == EMPTY ]] && line=""
echo "$line"
STUB_EOF
chmod +x "$STUB_DIR/gh" "$STUB_DIR/sleep"

RUN=0
run_wait() {
  RUN=$((RUN + 1))
  STATE="$TEST_TMPDIR/state-$RUN"
  mkdir -p "$STATE"
  printf '%s\n' "$1" >"$STATE/heads"
  printf '%s\n' "$2" >"$STATE/runs"
  shift 2
  PATH="$STUB_DIR:$PATH" STUB_STATE="$STATE" timeout 30 bash "$SCRIPT" "$@" >/dev/null 2>&1
  RC=$?
  SLEPT=0
  [[ ! -e "$STATE/slept" ]] || SLEPT=$(($(wc -l <"$STATE/slept")))
}

run_wait "$OTHER$NL$SHA" 0 head --pr 5 --sha "$SHA"
assert_exit "head: the second read matches" 0 "$RC"
assert_eq "head: one sleep before the match" 1 "$SLEPT"

run_wait "$OTHER" 0 head --pr 5 --sha "$SHA"
assert_exit "head: a head that never matches times out" 1 "$RC"
assert_eq "head: 12 polls" 12 "$(cat "$STATE/heads.n")"

run_wait "EMPTY$NL$SHA$NL$OTHER" 0 head-left --pr 5 --sha "$SHA"
assert_exit "head-left: an empty read and the old head do not count; a new head does" 0 "$RC"
assert_eq "head-left: three reads" 3 "$(cat "$STATE/heads.n")"

run_wait "FAIL" 0 head-left --pr 5 --sha "$SHA"
assert_exit "head-left: failed reads time out" 1 "$RC"

run_wait "" "0${NL}2${NL}3${NL}3" push-runs --sha "$SHA"
assert_exit "push-runs: a count held across two polls ends the wait" 0 "$RC"
assert_eq "push-runs: four reads" 4 "$(cat "$STATE/runs.n")"
assert_contains "push-runs: the read filters the head's pull_request runs" "$(head -n 1 "$STATE/calls")" "--commit $SHA --event pull_request -L 100"

run_wait "" "0" push-runs --sha "$SHA"
assert_exit "push-runs: no runs time out" 1 "$RC"
assert_eq "push-runs: 18 polls" 18 "$(cat "$STATE/runs.n")"

run_wait "" "FAIL${NL}garbage${NL}1" ready-run --sha "$SHA" --before '[11, 12]'
assert_exit "ready-run: a failed and a non-numeric read count as zero, then a new run ends the wait" 0 "$RC"
assert_contains "ready-run: the query excludes the ids taken before the flip" "$(head -n 1 "$STATE/calls")" "[11, 12] | index(\$id) | not"

run_wait "" "0" ready-run --sha "$SHA" --before '[]'
assert_exit "ready-run: no new run times out" 1 "$RC"
assert_eq "ready-run: 24 polls" 24 "$(cat "$STATE/runs.n")"

run_wait "" "1" ready-run --sha "$SHA" --before '.[] | halt'
assert_exit "ready-run: --before that is not an id array is refused" 1 "$RC"
[[ -e "$STATE/calls" ]] && called=yes || called=no
assert_eq "ready-run: a refused --before makes no gh call" no "$called"

SEAM_PATH="$TEST_TMPDIR/seam-path"
mkdir -p "$SEAM_PATH"
printf '#!%s\nexit 97\n' "$BASH" >"$SEAM_PATH/gh"
chmod +x "$SEAM_PATH/gh"
STATE="$TEST_TMPDIR/state-seam"
mkdir -p "$STATE"
printf '%s\n' "$SHA" >"$STATE/heads"
SOURCE_CONTROL_GH="$STUB_DIR/gh" PATH="$SEAM_PATH:$STUB_DIR:$PATH" STUB_STATE="$STATE" \
  timeout 30 bash "$SCRIPT" head --pr 5 --sha "$SHA" >/dev/null 2>&1
assert_exit "SOURCE_CONTROL_GH: the head is read while the gh on PATH fails" 0 "$?"
assert_contains "SOURCE_CONTROL_GH: the named gh read the pull request" "$(cat "$STATE/calls")" "pr view 5"

run_wait "$SHA" 0 head --pr 5 --sha abc123
assert_exit "a short sha is refused" 1 "$RC"
run_wait "$SHA" 0 push-runs --pr 5 --sha "$SHA"
assert_exit "--pr outside head and head-left is refused" 1 "$RC"
run_wait "$SHA" 0 wait --sha "$SHA"
assert_exit "an unknown subcommand is refused" 1 "$RC"

[[ $FAILED -eq 0 ]] || exit 1
exit 0
