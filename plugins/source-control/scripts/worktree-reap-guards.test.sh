#!/usr/bin/env bash
# test-scope: plugins/source-control/scripts/worktree-reap.sh plugins/source-control/scripts/lib/worktree-cleanup-ops.sh plugins/source-control/scripts/lib/worktree-recovery-unregistered.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"
IFS=$'\t' read -r REPO_DOWN _ORIGIN_DOWN < <(mkrepo_with_origin) || exit 2
mkdir -p "$REPO_DOWN/docs/conventions"
printf '## Workspace environment\n- down: docker compose down\n' >"$REPO_DOWN/docs/conventions/workspace-environment.md"
git -C "$REPO_DOWN" add docs/conventions/workspace-environment.md
GIT_AUTHOR_DATE="@$OLD_TS +0000" GIT_COMMITTER_DATE="@$OLD_TS +0000" \
  git -C "$REPO_DOWN" commit -qm "add workspace down"
git -C "$REPO_DOWN" push -q origin main
ROOT_DOWN="$TEST_TMPDIR/root-down"
mkdir -p "$ROOT_DOWN"
git -C "$REPO_DOWN" worktree add -q --no-track -b feat/down-wt "$ROOT_DOWN/wt-down" origin/main >/dev/null 2>&1
touch -d "@$OLD_TS" "$ROOT_DOWN/wt-down/.git"

OUT_DOWN="$(
  CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" \
    WORKTREE_REAP_PROC_ROOT="$PROC_OK" WORKTREE_REAP_NOW="$NOW_TS" \
    bash "$REAP" --root "$ROOT_DOWN" --no-log --no-pr-proof 2>&1
)"
assert_exit "workspace-down guard exits 0" 0 "$?"
RUN_DOWN="$(latest_run)"
assert_contains "workspace-down skips the repo" "$OUT_DOWN" "workspace-down=1"
assert_dir_exists "workspace-down leaves worktree untouched" "$ROOT_DOWN/wt-down"

IFS=$'\t' read -r REPO_PROC _ORIGIN_PROC < <(mkrepo_with_origin) || exit 2
ROOT_PROC="$TEST_TMPDIR/root-proc"
mkdir -p "$ROOT_PROC"
git -C "$REPO_PROC" worktree add -q --no-track -b feat/proc-wt "$ROOT_PROC/wt-held" origin/main >/dev/null 2>&1
touch -d "@$OLD_TS" "$ROOT_PROC/wt-held/.git"

PROC_HELD="$TEST_TMPDIR/proc-held"
mkdir -p "$PROC_HELD/4242"
ln -s "$(physical_dir "$ROOT_PROC/wt-held")" "$PROC_HELD/4242/cwd"
OUT_HELD="$(
  CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" \
    WORKTREE_REAP_PROC_ROOT="$PROC_HELD" WORKTREE_REAP_NOW="$NOW_TS" \
    bash "$REAP" --root "$ROOT_PROC" --no-log --no-pr-proof 2>&1
)"
assert_contains "process-holds skips held worktree" "$OUT_HELD" "process-holds=1"
assert_dir_exists "held worktree stays on disk" "$ROOT_PROC/wt-held"

PROC_EMPTY="$TEST_TMPDIR/proc-empty"
mkdir -p "$PROC_EMPTY"
rc_empty=0
OUT_EMPTY="$(
  CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" \
    WORKTREE_REAP_PROC_ROOT="$PROC_EMPTY" WORKTREE_REAP_NOW="$NOW_TS" \
    bash "$REAP" --root "$ROOT_PROC" --no-log --no-pr-proof 2>&1
)" || rc_empty=$?
if $is_windows; then
  assert_contains "unreadable/empty /proc fails closed with process-scan skip" "$OUT_EMPTY" "process-scan=1"
else
  assert_exit "unreadable/empty /proc fails closed with exit 3" 3 "$rc_empty"
  assert_contains "unreadable/empty /proc names processes source" "$OUT_EMPTY" "processes"
fi
assert_dir_exists "worktree survives unreadable /proc" "$ROOT_PROC/wt-held"

BAD_REPORT="$TEST_TMPDIR/bad-in-use.json"
printf '{not-json\n' >"$BAD_REPORT"
OUT_BAD_RPT="$(
  CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" \
    WORKTREE_IN_USE_REPORT="$BAD_REPORT" WORKTREE_REAP_PROC_ROOT="$PROC_OK" WORKTREE_REAP_NOW="$NOW_TS" \
    bash "$REAP" --root "$ROOT_PROC" --no-log --no-pr-proof 2>&1
)"
assert_exit "malformed in-use report refuses reap with exit 3" 3 "$?"
assert_contains "malformed in-use report explains unreadable JSON" "$OUT_BAD_RPT" "unreadable"
assert_dir_exists "worktree survives malformed in-use report" "$ROOT_PROC/wt-held"

IFS=$'\t' read -r REPO_ROLL _ORIGIN_ROLL < <(mkrepo_with_origin) || exit 2
ROOT_ROLL="$TEST_TMPDIR/root-roll"
mkdir -p "$ROOT_ROLL"
git -C "$REPO_ROLL" worktree add -q --no-track -b feat/roll "$ROOT_ROLL/wt-roll" origin/main >/dev/null 2>&1
touch -d "@$OLD_TS" "$ROOT_ROLL/wt-roll/.git"
ROLL_REASON="$(make_lock_reason "roll-stale")"
git -C "$REPO_ROLL" worktree lock --reason "$ROLL_REASON" "$ROOT_ROLL/wt-roll"

FAIL_RM_BIN="$TEST_TMPDIR/fail-rm-bin"
mkdir -p "$FAIL_RM_BIN"
cat >"$FAIL_RM_BIN/git" <<EOF
#!/usr/bin/env bash
case " \$* " in
*" worktree remove "*)
  echo "simulated remove failure" >&2
  exit 1
  ;;
*) exec "$REAL_GIT" "\$@" ;;
esac
EOF
chmod +x "$FAIL_RM_BIN/git"

OUT_ROLL="$(
  PATH="$FAIL_RM_BIN:$PATH" \
    CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" \
    WORKTREE_REAP_PROC_ROOT="$PROC_OK" WORKTREE_REAP_NOW="$NOW_TS" \
    bash "$REAP" --root "$ROOT_ROLL" --no-log --no-pr-proof 2>&1
)"
assert_exit "failed worktree remove exits non-zero (1)" 1 "$?"
RUN_ROLL="$(latest_run)"
assert_contains "failed remove logs FAILED" "$OUT_ROLL" "FAILED to remove"
ROLL_STANZA="$(git -C "$REPO_ROLL" worktree list --porcelain | awk -v RS= '/wt-roll/')"
assert_contains "failed remove restores the original lock reason" "$ROLL_STANZA" "$ROLL_REASON"

LOCK_LOG="$TEST_TMPDIR/reap-lock.log"
OUT_FLOCK="$(
  (
    exec 8>"$LOCK_LOG.lock"
    lock_fd8
    CLAUDE_CONFIG_DIR="$CFG" WORKTREE_REAP_PROC_ROOT="$PROC_OK" WORKTREE_REAP_NOW="$NOW_TS" \
      bash "$REAP" --root "$ROOT_PROC" --log "$LOCK_LOG" --no-pr-proof 2>&1
  )
)"
assert_exit "flock contention exits 0 quietly" 0 "$?"
assert_contains "flock contention logs lock message" "$OUT_FLOCK" "another reap run holds"

mkdir -p "$TEST_TMPDIR/lone-reap"
cp -p "$REAP" "$TEST_TMPDIR/lone-reap/"
LONE_ERR="$(reap_env env WORKTREE_REAP_SCRIPTS="$SCRIPT_DIR" WORKTREE_REAP_PROC_ROOT="$PROC_HELD" \
  bash "$TEST_TMPDIR/lone-reap/worktree-reap.sh" --root "$ROOT_PROC" --no-log --no-pr-proof 2>&1 >/dev/null)"
assert_exit "a reap without its lib/ directory beside it refuses with exit 2" 2 "$?"
assert_contains "the refusal names the first missing library" "$LONE_ERR" "lib/worktree-verdicts.sh not found"
assert_dir_exists "the refused reap leaves the held worktree" "$ROOT_PROC/wt-held"
mkdir -p "$TEST_TMPDIR/lone-reap/lib"
for f in "$SCRIPT_DIR"/lib/*.sh; do [[ "$f" == *.test.sh ]] || cp -p "$f" "$TEST_TMPDIR/lone-reap/lib/"; done
rm -f "$TEST_TMPDIR/lone-reap/lib/worktree-holders.sh"
LONE_ERR="$(reap_env env WORKTREE_REAP_SCRIPTS="$SCRIPT_DIR" WORKTREE_REAP_PROC_ROOT="$PROC_HELD" \
  bash "$TEST_TMPDIR/lone-reap/worktree-reap.sh" --root "$ROOT_PROC" --no-log --no-pr-proof 2>&1 >/dev/null)"
assert_exit "a reap without lib/worktree-holders.sh beside it refuses with exit 2" 2 "$?"
assert_contains "the refusal names the missing holder library" "$LONE_ERR" "lib/worktree-holders.sh not found"
assert_dir_exists "the reap refused for its holder library leaves the held worktree" "$ROOT_PROC/wt-held"

IFS=$'\t' read -r REPO_RL1 _ORIGIN_RL1 < <(mkrepo_with_origin) || exit 2
IFS=$'\t' read -r REPO_RL2 _ORIGIN_RL2 < <(mkrepo_with_origin) || exit 2
ROOT_RL="$TEST_TMPDIR/root-rl"
mkdir -p "$ROOT_RL"
git -C "$REPO_RL1" worktree add -q --no-track -b feat/rl1 "$ROOT_RL/wt-rl1" origin/main >/dev/null 2>&1
commit_at "$ROOT_RL/wt-rl1" "rl1.txt" "rl1" "rl1" "$OLD_TS"
touch -d "@$OLD_TS" "$ROOT_RL/wt-rl1/.git"
git -C "$REPO_RL2" worktree add -q --no-track -b feat/rl2 "$ROOT_RL/wt-rl2" origin/main >/dev/null 2>&1
commit_at "$ROOT_RL/wt-rl2" "rl2.txt" "rl2" "rl2" "$OLD_TS"
touch -d "@$OLD_TS" "$ROOT_RL/wt-rl2/.git"

RL_GH_BIN="$TEST_TMPDIR/rl-gh-bin"
RL_GH_LOG="$TEST_TMPDIR/rl-gh.log"
mkdir -p "$RL_GH_BIN"
cat >"$RL_GH_BIN/gh" <<EOF
#!/usr/bin/env bash
echo call >>"$RL_GH_LOG"
echo "GraphQL: API rate limit exceeded" >&2
exit 1
EOF
chmod +x "$RL_GH_BIN/gh"
: >"$RL_GH_LOG"

OUT_RL="$(
  PATH="$RL_GH_BIN:$PATH" \
    CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" \
    WORKTREE_REAP_PROC_ROOT="$PROC_OK" WORKTREE_REAP_NOW="$NOW_TS" \
    bash "$REAP" --root "$ROOT_RL" --dry-run --no-log 2>&1
)"
assert_contains "rate limit triggers backoff message" "$OUT_RL" "rate limit; the merged-PR proof is off"
assert_contains "rate limit total counts 1 gh call" "$OUT_RL" "gh calls 1;"
assert_eq "rate limit stops second repo from calling gh" "1" "$(wc -l <"$RL_GH_LOG" | tr -d ' ')"

IFS=$'\t' read -r REPO_CARRY _ORIGIN_CARRY < <(mkrepo_with_origin) || exit 2
ROOT_CARRY="$TEST_TMPDIR/root-carry"
mkdir -p "$ROOT_CARRY"
git -C "$REPO_CARRY" worktree add -q --no-track -b feat/carry-dir "$ROOT_CARRY/wt-carry-dir" origin/main >/dev/null 2>&1
mkdir -p "$REPO_CARRY/.worktreeinclude"
touch -d "@$OLD_TS" "$ROOT_CARRY/wt-carry-dir/.git"

OUT_CARRY="$(
  CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" \
    WORKTREE_REAP_PROC_ROOT="$PROC_OK" WORKTREE_REAP_NOW="$NOW_TS" \
    bash "$REAP" --root "$ROOT_CARRY" --no-log --no-pr-proof 2>&1
)"
assert_exit "directory .worktreeinclude guard exits 0" 0 "$?"
assert_contains "directory .worktreeinclude keeps as carried-unreadable" "$OUT_CARRY" "carried-unreadable=1"
assert_dir_exists "worktree with directory .worktreeinclude stays on disk" "$ROOT_CARRY/wt-carry-dir"

assert_eq "record: workspace-down records the repo's worktree" "keep workspace-down kept" "$(row "$RUN_DOWN" /wt-down)"
assert_eq "record: a failed remove records its outcome" "remove landed remove-failed" "$(row "$RUN_ROLL" /wt-roll)"

all_parse=yes
for f in "$RUNS"/*.jsonl; do
  jq -s . "$f" >/dev/null 2>&1 || all_parse="no: $f"
done
assert_eq "record: every run file parses as JSON lines" "yes" "$all_parse"

[[ $FAILED -eq 0 ]] || exit 1
