#!/usr/bin/env bash
# test-scope: plugins/source-control/lefthook/lib/automation-conventions-query.jq
# test-scope: plugins/source-control/scripts/worktree-cleanup.sh plugins/source-control/scripts/worktree-reap.sh plugins/source-control/scripts/worktree-reap-engine.sh plugins/source-control/scripts/lib/*
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG CLAUDE_CONFIG_DIR

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"

CLEANUP="$SCRIPT_DIR/worktree-cleanup.sh"
REAP_ENGINE="$SCRIPT_DIR/worktree-reap-engine.sh"

EMPTY_CODEX="$TEST_TMPDIR/codex-empty"
EMPTY_AGY="$TEST_TMPDIR/agy-empty"
mkdir -p "$EMPTY_CODEX" "$EMPTY_AGY"

NOW_BASE=$(date +%s)
AGE_OLD=$((NOW_BASE - 20 * 86400))

clean_env() {
  CLAUDE_CONFIG_DIR="${CLAUDE_CONFIG_DIR:-$CFG}" \
    WORKTREE_IN_USE_CLAUDE_DIR="${TEST_CLAUDE_DIR:-$CFG}" \
    WORKTREE_IN_USE_CODEX_DIR="${TEST_CODEX_DIR:-$EMPTY_CODEX}" \
    WORKTREE_IN_USE_ANTIGRAVITY_DIR="${TEST_ANTIGRAVITY_DIR:-$EMPTY_AGY}" \
    HOSTNAME="$HOST_NAME" \
    WORKTREE_REAP_PROC_ROOT="${WORKTREE_REAP_PROC_ROOT:-$PROC_OK}" \
    WORKTREE_REAP_NOW="$1" \
    bash "$CLEANUP" "${@:2}"
}

age_worktree() {
  local wt="$1" ts="$2" gd hd
  find -P "$wt" -exec touch -d "@$ts" {} + 2>/dev/null || true
  touch -d "@$ts" "$wt" 2>/dev/null || true
  gd="$(git -C "$wt" rev-parse --absolute-git-dir)"
  hd="$(git -C "$wt" rev-parse HEAD)"
  mkdir -p "$gd/logs"
  printf '0000000000000000000000000000000000000000 %s Test <t@t.t> %s +0000\tcheckout: moving\n' "$hd" "$ts" >"$gd/logs/HEAD"
}

manifest_verdict() {
  jq -rs --arg n "$1" '.[] | select(.type=="manifest" and (.path|endswith("/"+$n))) | "\(.verdict) \(.reason)"' "$2"
}

assert_eq "shared timeout SSOT: neither cleanup nor reap defines its own with_timeout" "" \
  "$(grep -nE '^[[:space:]]*with_timeout[[:space:]]*\(\)' "$CLEANUP" "$REAP_ENGINE" || true)"

for bad_timeout in 0 -1 abc; do
  BAD_TO_ERR="$(WORKTREE_REAP_FETCH_TIMEOUT="$bad_timeout" clean_env "$NOW_BASE" --no-log --no-lock --no-pr-proof 2>&1)"
  assert_exit "invalid WORKTREE_REAP_FETCH_TIMEOUT=$bad_timeout: cleanup exits 2" 2 "$?"
  assert_contains "invalid WORKTREE_REAP_FETCH_TIMEOUT=$bad_timeout: cleanup reports positive integer requirement" \
    "$BAD_TO_ERR" "WORKTREE_REAP_FETCH_TIMEOUT must be a positive integer"

  BAD_REAP_ERR="$(WORKTREE_REAP_FETCH_TIMEOUT="$bad_timeout" reap_env bash "$REAP" --no-log --no-pr-proof 2>&1)"
  assert_exit "invalid WORKTREE_REAP_FETCH_TIMEOUT=$bad_timeout: reap exits 2" 2 "$?"
  assert_contains "invalid WORKTREE_REAP_FETCH_TIMEOUT=$bad_timeout: reap reports positive integer requirement" \
    "$BAD_REAP_ERR" "WORKTREE_REAP_FETCH_TIMEOUT must be a positive integer"
done

LONE_CLEANUP="$TEST_TMPDIR/lone-cleanup-no-runcapped"
mkdir -p "$LONE_CLEANUP/lib"
cp -p "$CLEANUP" "$LONE_CLEANUP/"
cp -p "$SCRIPT_DIR/lib/worktree-run.sh" "$LONE_CLEANUP/lib/"
LONE_CL_ERR="$(bash "$LONE_CLEANUP/worktree-cleanup.sh" --no-log --no-lock --no-pr-proof 2>&1)"
assert_exit "missing lib/run-capped.sh: cleanup refuses with exit 2" 2 "$?"
assert_contains "missing lib/run-capped.sh: cleanup names lib/run-capped.sh" "$LONE_CL_ERR" "lib/run-capped.sh not found"

LONE_REAP_RC="$TEST_TMPDIR/lone-reap-no-runcapped"
mkdir -p "$LONE_REAP_RC/lib"
cp -p "$SCRIPT_DIR/worktree-reap.sh" "$REAP_ENGINE" "$LONE_REAP_RC/"
cp -p "$SCRIPT_DIR/lib/worktree-plugin.sh" "$SCRIPT_DIR/lib/worktree-run.sh" "$SCRIPT_DIR/lib/worktree-verdicts.sh" "$LONE_REAP_RC/lib/"
LONE_RP_ERR="$(bash "$LONE_REAP_RC/worktree-reap.sh" --no-log --no-pr-proof 2>&1)"
assert_exit "missing lib/run-capped.sh: reap refuses with exit 2" 2 "$?"
assert_contains "missing lib/run-capped.sh: reap names lib/run-capped.sh" "$LONE_RP_ERR" "lib/run-capped.sh not found"

NO_TIMEOUT_BIN="$TEST_TMPDIR/path-no-timeout"
path_without "$NO_TIMEOUT_BIN" timeout gtimeout
FD9_MARKER="$TEST_TMPDIR/stalled-fetch-fd9.txt"
rm -f "$NO_TIMEOUT_BIN/ssh"
cat >"$NO_TIMEOUT_BIN/ssh" <<EOF
#!/usr/bin/env bash
if { true >&9; } 2>/dev/null; then
  printf 'open\n' >"$FD9_MARKER"
else
  printf 'closed\n' >"$FD9_MARKER"
fi
exec sleep 30
EOF
chmod +x "$NO_TIMEOUT_BIN/ssh"

IFS=$'\t' read -r REPO_STALL _ORG_STALL < <(mkrepo_with_origin) || exit 2
ROOT_STALL="$TEST_TMPDIR/root-stalled-fetch"
WT_STALL="$ROOT_STALL/wt-stalled"
git -C "$REPO_STALL" worktree add -q --no-track -b feat/stalled "$WT_STALL" origin/main >/dev/null 2>&1
age_worktree "$WT_STALL" "$AGE_OLD"
git -C "$REPO_STALL" remote set-url origin "ssh://stalled.invalid/repo.git"
STALL_LOG="$TEST_TMPDIR/stalled-cleanup.log"
STALL_MAN="$TEST_TMPDIR/stalled-manifest.jsonl"
t_stall_start=$SECONDS
PATH="$NO_TIMEOUT_BIN" WORKTREE_REAP_FETCH_TIMEOUT=1 \
  clean_env "$NOW_BASE" --root "$ROOT_STALL" --log "$STALL_LOG" --no-pr-proof --manifest "$STALL_MAN" >/dev/null 2>&1
stall_rc=$?
stall_elapsed=$((SECONDS - t_stall_start))
assert_exit "stalled origin without timeout/gtimeout: cleanup completes cleanly" 0 "$stall_rc"
if ((stall_elapsed < 15)); then
  pass "stalled origin without timeout/gtimeout: finished within bounded limit (${stall_elapsed}s)"
else
  _fail_with "stalled origin without timeout/gtimeout: finished within bounded limit" "took ${stall_elapsed}s"
fi
assert_eq "stalled origin without timeout/gtimeout: reports keep fetch-failed" "keep fetch-failed" \
  "$(manifest_verdict wt-stalled "$STALL_MAN")"
assert_dir_exists "stalled origin without timeout/gtimeout: preserves worktree" "$WT_STALL"
assert_eq "stalled origin without timeout/gtimeout: child command does not inherit lock fd 9" "closed" \
  "$(cat "$FD9_MARKER" 2>/dev/null || true)"

[[ $FAILED -eq 0 ]] || exit 1
