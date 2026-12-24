#!/usr/bin/env bash
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG CLAUDE_CONFIG_DIR
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/check-all.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
unset "${!GHX_@}" GH_TOKEN GITHUB_TOKEN GH_HOST
export RUNNER_TEMP="${RUNNER_TEMP:-${TMPDIR:-/tmp}}"
export XDG_STATE_HOME="$TEST_TMPDIR/state"

# shellcheck source=plugins/harness-ops/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'FAIL: [%d] %s — expected %q got %q\n' "$CASE_NUM" "$1" "$2" "$3" >&2
  FAILED=$((FAILED + 1))
}
assert_file_exists() { if [[ -f "$2" ]]; then pass "$1"; else fail "$1" "file exists: $2" "absent"; fi; }

make_case() {
  local case_dir="$1" snapshot_content="$2" gh_mode="$3"
  mkdir -p "$case_dir/check-all-output" "$case_dir/path-stub"
  printf '%s' "$snapshot_content" >"$case_dir/check-all-output/registry-snapshot.tsv"

  case "$gh_mode" in
    fail)
      cat >"$case_dir/path-stub/gh" <<'STUB'
#!/usr/bin/env bash
echo call >>"$(dirname "$0")/../gh-calls"
exit 1
STUB
      ;;
    ratelimit)
      cat >"$case_dir/path-stub/gh" <<'STUB'
#!/usr/bin/env bash
echo call >>"$(dirname "$0")/../gh-calls"
echo 'API rate limit exceeded for user ID 1.' >&2
exit 1
STUB
      ;;
    ratelimit-second)
      cat >"$case_dir/path-stub/gh" <<'STUB'
#!/usr/bin/env bash
calls="$(dirname "$0")/../gh-calls"
if [[ -f "$calls" ]]; then
  echo call >>"$calls"
  echo 'You have exceeded a secondary Rate Limit.' >&2
  exit 1
fi
echo call >>"$calls"
echo '{"state":"CLOSED","stateReason":"completed","closedAt":"2026-01-01T00:00:00Z"}'
STUB
      ;;
    closed)
      cat >"$case_dir/path-stub/gh" <<'STUB'
#!/usr/bin/env bash
echo '{"state":"CLOSED","stateReason":"completed","closedAt":"2026-01-01T00:00:00Z"}'
STUB
      ;;
    titled)
      cat >"$case_dir/path-stub/gh" <<'STUB'
#!/usr/bin/env bash
case "$*" in
  *--json*title*) echo '{"state":"OPEN","stateReason":"","closedAt":"","title":"Bug $(touch pwned)\tin\r\nhooks"}' ;;
  *) echo '{"state":"OPEN","stateReason":"","closedAt":""}' ;;
esac
STUB
      ;;
    open)
      cat >"$case_dir/path-stub/gh" <<'STUB'
#!/usr/bin/env bash
echo call >>"$(dirname "$0")/../gh-calls"
echo '{"state":"OPEN","stateReason":"","closedAt":""}'
STUB
      ;;
    *) ;;
  esac
  chmod +x "$case_dir/path-stub/gh" 2>/dev/null || true
}

run_case() {
  (cd "$1" && CHECK_ALL_OUTPUT_DIR="$1/check-all-output" PATH="$1/path-stub:$PATH" bash "$SCRIPT") >/dev/null 2>&1
}

CASE_A="$TEST_TMPDIR/case-a"
make_case "$CASE_A" $'1\texample-org/example-repo\topen\n' fail
run_case "$CASE_A"
RC=$?
assert_exit "gh-fail → exit 0" 0 "$RC"
OUT_FILE="$CASE_A/check-all-output/check-all-results.tsv"
assert_file_exists "results.tsv written" "$OUT_FILE"
RESULTS=$(cat "$OUT_FILE")
assert_contains "FETCH_FAILED transition recorded" "$RESULTS" "FETCH_FAILED"

CASE_RL="$TEST_TMPDIR/case-rl"
make_case "$CASE_RL" $'1\texample-org/example-repo\topen\n2\texample-org/example-repo\topen\n3\texample-org/example-repo\tclosed\n' ratelimit
run_case "$CASE_RL"
RC=$?
assert_exit "stops-on-limit: rate limit → exit 3" 3 "$RC"
assert_eq "stops-on-limit: gh is called once for three rows" 1 "$(grep -c '' "$CASE_RL/gh-calls")"
RL_FILE="$CASE_RL/check-all-output/check-all-results.tsv"
assert_eq "stops-on-limit: every row is RATE_LIMITED" 3 "$(grep -c $'\tRATE_LIMITED$' "$RL_FILE")"
assert_eq "rate limit → rows keep eight columns" "8" "$(tail -n +2 "$RL_FILE" | awk -F'\t' '{print NF}' | sort -u)"
assert_not_contains "rate limit → no FETCH_FAILED row" "$(cat "$RL_FILE")" "FETCH_FAILED"
assert_contains "rate limit → log notes the stop" "$(cat "$CASE_RL/check-all-output/check-all.log")" "STOPPED: rate limited at row 1 of 3"

CASE_FF="$TEST_TMPDIR/case-ff"
make_case "$CASE_FF" $'1\texample-org/example-repo\topen\n2\texample-org/example-repo\topen\n' fail
run_case "$CASE_FF"
RC=$?
assert_exit "non-rate-limit failures → exit 0" 0 "$RC"
assert_eq "non-rate-limit failure → gh is called for every row" 2 "$(grep -c '' "$CASE_FF/gh-calls")"
assert_eq "non-rate-limit failure → loop continues to the next row" 2 "$(grep -c $'\tFETCH_FAILED$' "$CASE_FF/check-all-output/check-all-results.tsv")"

CASE_RL2="$TEST_TMPDIR/case-rl2"
make_case "$CASE_RL2" $'1\texample-org/example-repo\topen\n2\texample-org/example-repo\topen\n3\texample-org/example-repo\topen\n' ratelimit-second
run_case "$CASE_RL2"
RC=$?
assert_exit "rate limit on row 2 → exit 3" 3 "$RC"
assert_eq "rate limit on row 2 → gh is called twice" 2 "$(grep -c '' "$CASE_RL2/gh-calls")"
RL2_FILE="$CASE_RL2/check-all-output/check-all-results.tsv"
assert_contains "rate limit on row 2 → row 1 keeps its real state" "$(sed -n 2p "$RL2_FILE")" "OPEN->CLOSED"
assert_eq "rate limit on row 2 → rows 2 and 3 are RATE_LIMITED" 2 "$(grep -c $'\tRATE_LIMITED$' "$RL2_FILE")"
assert_contains "rate limit on row 2 → log names the row" "$(cat "$CASE_RL2/check-all-output/check-all.log")" "STOPPED: rate limited at row 2 of 3"

CASE_COOL="$TEST_TMPDIR/case-cool-down"
make_case "$CASE_COOL" $'1\texample-org/example-repo\topen\n2\texample-org/example-repo\topen\n3\texample-org/example-repo\topen\n' open
mkdir -p "$CASE_COOL/state/source-control"
for p in core graphql search code_search; do printf '%s test\n' "$(($(date -u +%s) + 600))" >"$CASE_COOL/state/source-control/cooldown-$p"; done
(cd "$CASE_COOL" && env -u RUNNER_TEMP XDG_STATE_HOME="$CASE_COOL/state" CHECK_ALL_OUTPUT_DIR="$CASE_COOL/check-all-output" \
  PATH="$CASE_COOL/path-stub:$PATH" bash "$SCRIPT") >/dev/null 2>&1
RC=$?
assert_exit "honors-cool-down: an active cool-down → exit 3" 3 "$RC"
assert_eq "honors-cool-down: gh is called zero times" "absent" "$([[ -e "$CASE_COOL/gh-calls" ]] && echo present || echo absent)"
assert_eq "honors-cool-down: every row is RATE_LIMITED" 3 "$(grep -c $'\tRATE_LIMITED$' "$CASE_COOL/check-all-output/check-all-results.tsv")"
assert_contains "honors-cool-down: the seam's cool-down message reaches the log" "$(cat "$CASE_COOL/check-all-output/check-all.log")" "gh-reads: GitHub rate limit cool-down"

CASE_B="$TEST_TMPDIR/case-b"
make_case "$CASE_B" $'42\texample-org/example-repo\topen\n' closed
run_case "$CASE_B"
RC=$?
assert_exit "open→closed → exit 0" 0 "$RC"
RESULTS=$(cat "$CASE_B/check-all-output/check-all-results.tsv")
assert_contains "OPEN->CLOSED transition" "$RESULTS" "OPEN->CLOSED"

CASE_C="$TEST_TMPDIR/case-c"
make_case "$CASE_C" $'7\texample-org/example-repo\tclosed\n' open
run_case "$CASE_C"
RC=$?
assert_exit "closed→open → exit 0" 0 "$RC"
RESULTS=$(cat "$CASE_C/check-all-output/check-all-results.tsv")
assert_contains "CLOSED->OPEN transition" "$RESULTS" "CLOSED->OPEN"

CASE_D="$TEST_TMPDIR/case-d"
make_case "$CASE_D" $'5\texample-org/example-repo\topen\n' open
run_case "$CASE_D"
RC=$?
assert_exit "unchanged → exit 0" 0 "$RC"
RESULTS=$(cat "$CASE_D/check-all-output/check-all-results.tsv")
assert_contains "UNCHANGED transition" "$RESULTS" "UNCHANGED"

CASE_T="$TEST_TMPDIR/case-title"
make_case "$CASE_T" $'5\texample-org/example-repo\topen\n' titled
run_case "$CASE_T"
T_FILE="$CASE_T/check-all-output/check-all-results.tsv"
assert_eq "header names current_title before transition" "current_title" "$(head -n 1 "$T_FILE" | cut -f7)"
# shellcheck disable=SC2016 # the expected title is literal text
assert_eq "title → current_title holds it on one line, tabs as spaces" 'Bug $(touch pwned) in  hooks' "$(sed -n 2p "$T_FILE" | cut -f7)"
assert_eq "title → the row keeps eight columns" "8" "$(tail -n +2 "$T_FILE" | awk -F'\t' '{print NF}' | sort -u)"
assert_eq "title → the results file has one data row" 1 "$(($(wc -l <"$T_FILE") - 1))"
CASE_E="$TEST_TMPDIR/case-e"
mkdir -p "$CASE_E/check-all-output"
printf '' >"$CASE_E/check-all-output/registry-snapshot.tsv"
run_case "$CASE_E"
RC=$?
assert_exit "empty snapshot → exit 0" 0 "$RC"
RESULTS=$(cat "$CASE_E/check-all-output/check-all-results.tsv")
assert_contains "header present" "$RESULTS" "transition"
assert_not_contains "no FETCH_FAILED on empty input" "$RESULTS" "FETCH_FAILED"
LOG_CONTENT=$(cat "$CASE_E/check-all-output/check-all.log")
assert_contains "log ends DONE" "$LOG_CONTENT" "DONE"

CASE_F="$TEST_TMPDIR/case-f"
mkdir -p "$CASE_F/check-all-output"
(cd "$CASE_F" && CHECK_ALL_OUTPUT_DIR="$CASE_F/check-all-output" bash "$SCRIPT") >/dev/null 2>&1
RC=$?
assert_exit "missing snapshot → exit 1" 1 "$RC"

CASE_G="$TEST_TMPDIR/case-g"
make_case "$CASE_G" $'5\texample-org/example-repo\topen\n42\texample-org/example-repo\tclosed' open
run_case "$CASE_G"
RC=$?
assert_exit "no trailing newline → exit 0" 0 "$RC"
RESULTS_FILE="$CASE_G/check-all-output/check-all-results.tsv"
DATA_ROWS=$(($(wc -l <"$RESULTS_FILE") - 1))
assert_eq "no trailing newline → both rows processed" 2 "$DATA_ROWS"
LAST_ROW=$(tail -n 1 "$RESULTS_FILE")
assert_contains "last row (no trailing newline) has issue number 42" "$LAST_ROW" $'42\t'
LOG_G=$(cat "$CASE_G/check-all-output/check-all.log")
assert_contains "no trailing newline → progress counts both rows" "$LOG_G" "[2/2]"

KEY_DATA="$TEST_TMPDIR/harness-ops-test"
mkdir -p "$KEY_DATA"

make_repo() {
  local dir="$1" remote="${2:-}"
  mkdir -p "$dir"
  git -C "$dir" init -q
  git -C "$dir" -c user.email=t@example.invalid -c user.name=t commit -q --allow-empty -m init
  [[ -n "$remote" ]] && git -C "$dir" remote add origin "$remote"
  return 0
}

out_dir_for() {
  (cd "$1" && CLAUDE_PLUGIN_DATA="$KEY_DATA" bash "$SCRIPT" --print-output-dir 2>/dev/null)
}

REPO_A="$TEST_TMPDIR/key-repo-a"
REPO_B="$TEST_TMPDIR/key-repo-b"
make_repo "$REPO_A" "https://github.com/example/alpha.git"
make_repo "$REPO_B" "https://github.com/example/beta.git"

DIR_A=$(out_dir_for "$REPO_A")
DIR_B=$(out_dir_for "$REPO_B")
assert_ne "two repositories get distinct output directories" "$DIR_A" "$DIR_B"
assert_contains "repo-a directory carries its remote identity" "$DIR_A" "/check-all-output/github.com/example/alpha/"
assert_contains "repo-b directory carries its remote identity" "$DIR_B" "/check-all-output/github.com/example/beta/"
if [[ -d "$DIR_A" ]]; then pass "--print-output-dir creates the directory"; else fail "--print-output-dir creates the directory" "directory" "absent"; fi

git -C "$REPO_A" worktree add -q -b key-wt-second "$TEST_TMPDIR/key-repo-a-wt2" >/dev/null 2>&1
DIR_A_WT2=$(out_dir_for "$TEST_TMPDIR/key-repo-a-wt2")
assert_ne "two worktrees of one repository get distinct output directories" "$DIR_A" "$DIR_A_WT2"
assert_contains "the second worktree keeps the same repo identity" "$DIR_A_WT2" "/check-all-output/github.com/example/alpha/"
assert_eq "the same worktree resolves to the same directory twice" "$DIR_A" "$(out_dir_for "$REPO_A")"

DISC_A="${DIR_A##*/}"
if [[ "$DISC_A" =~ ^[0-9a-f]{8}$ ]]; then pass "discriminator is exactly 8 hex characters"; else fail "discriminator is exactly 8 hex characters" "8 hex chars" "$DISC_A"; fi
REPO_C="$TEST_TMPDIR/key-repo-c"
make_repo "$REPO_C" "https://github.com/example/alpha/$DISC_A.git"
DIR_C=$(out_dir_for "$REPO_C")
assert_ne "an identity that spells another key's prefix gets its own directory" "$DIR_A" "$DIR_C"
assert_contains "the ambiguous identity nests rather than colliding" "$DIR_C" "/check-all-output/github.com/example/alpha/$DISC_A/"

STUB_DIR="$TEST_TMPDIR/key-stub"
mkdir -p "$STUB_DIR"
printf '#!/usr/bin/env bash\necho %s\n' \
  "'"'{"state":"OPEN","stateReason":"","closedAt":""}'"'" >"$STUB_DIR/gh"
chmod +x "$STUB_DIR/gh"
printf '111\texample/alpha\topen\n' >"$DIR_A/registry-snapshot.tsv"
printf '222\texample/beta\topen\n' >"$DIR_B/registry-snapshot.tsv"
(cd "$REPO_A" && CLAUDE_PLUGIN_DATA="$KEY_DATA" PATH="$STUB_DIR:$PATH" bash "$SCRIPT" >/dev/null 2>&1)
A_ROWS=$(tail -n +2 "$DIR_A/check-all-results.tsv" | cut -f1 | tr '\n' ' ')
assert_eq "repo-a is served its own registry rows, not repo-b's" "111 " "$A_ROWS"

LEGACY_DIR="$KEY_DATA/check-all-output"
printf '999\texample/legacy\topen\n' >"$LEGACY_DIR/registry-snapshot.tsv"
LEGACY_ERR=$( (cd "$REPO_A" && CLAUDE_PLUGIN_DATA="$KEY_DATA" PATH="$STUB_DIR:$PATH" bash "$SCRIPT" >/dev/null) 2>&1)
assert_contains "an unkeyed leftover is named on stderr" "$LEGACY_ERR" "$LEGACY_DIR/registry-snapshot.tsv"
A_ROWS_AFTER=$(tail -n +2 "$DIR_A/check-all-results.tsv" | cut -f1 | tr '\n' ' ')
assert_eq "the unkeyed leftover is not read" "111 " "$A_ROWS_AFTER"
assert_not_contains "the leftover's rows never reach the results" "$A_ROWS_AFTER" "999"
rm -f "$LEGACY_DIR/registry-snapshot.tsv"

FAKE="$TEST_TMPDIR/fake-plugin"
mkdir -p "$FAKE/lib" "$FAKE/skills/known-issues/scripts"
cp "$SCRIPT" "$FAKE/skills/known-issues/scripts/check-all.sh"
printf '#!/usr/bin/env bash\necho "ERROR: no hash tool" >&2\nexit 2\n' >"$FAKE/lib/state-key.sh"
FAKE_OUT=$( (cd "$REPO_A" && CLAUDE_PLUGIN_DATA="$KEY_DATA" bash "$FAKE/skills/known-issues/scripts/check-all.sh" --print-output-dir) 2>&1)
RC=$?
assert_exit "an underivable state key exits 2" 2 "$RC"
assert_not_contains "an underivable state key prints no unkeyed path" "$FAKE_OUT" "$LEGACY_DIR"

(bash "$SCRIPT" --not-a-flag) >/dev/null 2>&1
RC=$?
assert_exit "an unknown argument exits 2" 2 "$RC"
UNKNOWN_ERR=$(bash "$SCRIPT" --not-a-flag 2>&1 >/dev/null)
assert_contains "an unknown argument names --help" "$UNKNOWN_ERR" "(see --help)"
HELP_TEXT=$(bash "$SCRIPT" --help)
assert_contains "--help lists the exit codes" "$HELP_TEXT" "Exit  : 0"
assert_contains "--help lists the rate-limit exit" "$HELP_TEXT" "3  stopped early on a rate limit"
assert_contains "--help describes the RATE_LIMITED row" "$HELP_TEXT" "RATE_LIMITED row"

NOGH_BIN="$TEST_TMPDIR/nogh-bin"
mkdir -p "$NOGH_BIN"
for tool in bash mkdir dirname; do cp "$(command -v "$tool")" "$NOGH_BIN/"; done
CASE_NOGH="$TEST_TMPDIR/case-nogh"
make_case "$CASE_NOGH" $'1\texample-org/example-repo\topen\n' open
NOGH_ERR=$(cd "$CASE_NOGH" && CHECK_ALL_OUTPUT_DIR="$CASE_NOGH/check-all-output" PATH="$NOGH_BIN" "$NOGH_BIN/bash" "$SCRIPT" 2>&1 >/dev/null)
RC=$?
assert_exit "gh missing exits 2" 2 "$RC"
assert_contains "gh missing names the tool" "$NOGH_ERR" "gh is required"
assert_eq "gh missing writes no results file" "no" "$([[ -e "$CASE_NOGH/check-all-output/check-all-results.tsv" ]] && echo yes || echo no)"
NOGH_DIR=$(cd "$CASE_NOGH" && CHECK_ALL_OUTPUT_DIR="$CASE_NOGH/check-all-output" PATH="$NOGH_BIN" "$NOGH_BIN/bash" "$SCRIPT" --print-output-dir 2>/dev/null)
assert_eq "--print-output-dir works without gh" "$CASE_NOGH/check-all-output" "$NOGH_DIR"

MISSING_ERR=$(cd "$CASE_F" && CHECK_ALL_OUTPUT_DIR="$CASE_F/check-all-output" bash "$SCRIPT" 2>&1 >/dev/null)
assert_contains "a missing snapshot names --print-output-dir" "$MISSING_ERR" "--print-output-dir"

BLOCKED_FILE="$TEST_TMPDIR/harness-ops-is-a-file"
: >"$BLOCKED_FILE"
BLOCKED_OUT=$(cd "$REPO_A" && CLAUDE_PLUGIN_DATA="$BLOCKED_FILE" bash "$SCRIPT" --print-output-dir 2>/dev/null)
RC=$?
assert_exit "an uncreatable output directory exits 2" 2 "$RC"
assert_eq "an uncreatable output directory prints no path" "" "$BLOCKED_OUT"

FOREIGN="$TEST_TMPDIR/codex-openai-codex"
FOREIGN_OUT=$(cd "$REPO_A" && HOME="$TEST_TMPDIR/home" CLAUDE_PLUGIN_DATA="$FOREIGN" bash "$SCRIPT" --print-output-dir 2>/dev/null)
assert_contains "a foreign CLAUDE_PLUGIN_DATA falls back to the inline data dir outside the plugin cache" "$FOREIGN_OUT" "$TEST_TMPDIR/home/.claude/plugins/data/harness-ops-inline/check-all-output/"
assert_eq "a foreign CLAUDE_PLUGIN_DATA gets no directory" "absent" "$([[ -e "$FOREIGN" ]] && echo present || echo absent)"

CACHED="$TEST_TMPDIR/cfg/plugins/cache/my.market/harness-ops/1.2.3"
mkdir -p "$CACHED/lib" "$CACHED/skills/known-issues/scripts"
cp "$SCRIPT" "$CACHED/skills/known-issues/scripts/check-all.sh"
printf '#!/usr/bin/env bash\necho key/1\n' >"$CACHED/lib/state-key.sh"
CACHED_OUT=$(cd "$REPO_A" && HOME="$TEST_TMPDIR/home" env -u CLAUDE_PLUGIN_DATA bash "$CACHED/skills/known-issues/scripts/check-all.sh" --print-output-dir 2>/dev/null)
assert_eq "an installed copy falls back to its marketplace-qualified data dir" "$TEST_TMPDIR/home/.claude/plugins/data/harness-ops-my-market/check-all-output/key/1" "$CACHED_OUT"
CONFIG_OUT=$(cd "$REPO_A" && CLAUDE_CONFIG_DIR="$TEST_TMPDIR/cfg" CLAUDE_PLUGIN_DATA="" bash "$SCRIPT" --print-output-dir 2>/dev/null)
assert_contains "the fallback data dir is under CLAUDE_CONFIG_DIR" "$CONFIG_OUT" "$TEST_TMPDIR/cfg/plugins/data/harness-ops-inline/check-all-output/"

NOHOME_OUT=$(cd "$REPO_A" && env -u HOME CLAUDE_PLUGIN_DATA="$KEY_DATA" bash "$SCRIPT" --print-output-dir 2>/dev/null)
assert_contains "an unset HOME still uses a harness-ops CLAUDE_PLUGIN_DATA" "$NOHOME_OUT" "$KEY_DATA/check-all-output/"

[[ $FAILED -eq 0 ]] || exit 1
echo "All cases passed ($CASE_NUM)."
