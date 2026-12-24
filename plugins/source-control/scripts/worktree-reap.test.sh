#!/usr/bin/env bash
# test-scope: plugins/source-control/lefthook/lib/automation-conventions-query.jq
# test-scope: plugins/source-control/scripts/worktree-*.sh plugins/source-control/scripts/lib/*
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"
# shellcheck source=worktree-reap-test-roots.sh
source "$SCRIPT_DIR/worktree-reap-test-roots.sh"

OUT="$(
  GIT_CONFIG_GLOBAL="$GCFG" GIT_CONFIG_NOSYSTEM=1 \
    CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" \
    WORKTREE_REAP_SCRIPTS="$WRAP_SCRIPTS" \
    WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
    WORKTREE_REAP_NOW="$NOW_TS" \
    bash "$REAP" --dry-run --no-log --no-pr-proof 2>&1
)"
assert_exit "dry-run exits 0" 0 "$?"
RUN_DRY="$(latest_run)"
assert_contains "dry-run proposes --no-track FF worktree 1" "$OUT" "would remove $WT1_PHYS"
assert_contains "dry-run counts the project-scope plugin record" "$OUT" "leaves 1 project-scope plugin record(s)"
assert_contains "dry-run keeps a landed worktree holding a local-scope plugin record" "$OUT" "skip local-plugin-records $WT_LOCAL_PHYS"
assert_eq "record: a local-scope plugin record keeps the worktree" "keep local-plugin-records kept" \
  "$(row "$RUN_DRY" /root1/wt-local)"

OUT_LIVE="$(
  GIT_CONFIG_GLOBAL="$GCFG" GIT_CONFIG_NOSYSTEM=1 \
    CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" \
    WORKTREE_REAP_SCRIPTS="$WRAP_SCRIPTS" \
    WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
    WORKTREE_REAP_NOW="$NOW_TS" \
    bash "$REAP" --no-log --no-pr-proof 2>&1
)"
assert_exit "live reap exits 0" 0 "$?"
assert_dir_absent "live reap removed wt-notrack-1" "$ROOT1/wt-notrack-1"
assert_dir_exists "live reap kept untracked-dirty worktree" "$ROOT1/wt-dirty"
assert_dir_exists "live reap kept the worktree holding a local-scope plugin record" "$ROOT1/wt-local"
assert_contains "live reap reaps the project-scope plugin record" "$OUT_LIVE" "reaped its 1 project-scope plugin record(s)"
assert_not_contains "a local-scope record is never reaped from a recreated path" "$(cat "$REAP_LOG")" "$WT_LOCAL_PHYS"
assert_contains "the records are reaped from a recreated path after the worktree goes" "$(cat "$REAP_LOG")" "reap-orphaned-plugin-records.sh --remove-on-failure $WT1_PHYS absent"
assert_not_contains "the records are not reaped while the worktree still stands" "$(cat "$REAP_LOG")" "reap-project-plugin-records.sh"
assert_contains "a stale record the next session start recreates is reaped" "$(cat "$REAP_LOG")" "reap-orphaned-plugin-records.sh --remove-on-failure $ROOT1_PHYS/gone-eligible"
assert_not_contains "a plugin not held at user scope is not reaped" "$(cat "$REAP_LOG")" "gone-unheld"
assert_contains "a plugin not held at user scope is reported" "$OUT_LIVE" "stale plugin records kept for $ROOT1_PHYS/gone-unheld"
assert_not_contains "a path under no worktree root is left alone" "$(cat "$REAP_LOG")" "no-root"

automation_root() {
  local repo="$TEST_TMPDIR/$1-repo" root="$TEST_TMPDIR/$1" work
  IFS=$'\t' read -r work _ < <(mkrepo_with_origin) || exit 2
  mv "$work" "$repo" && mkdir -p "$root"
  printf 'scratch/\n' >"$repo/.gitignore"
  git -C "$repo" add .gitignore
  commit_at "$repo" automation.json "$2" 'add automation.json' "$OLD_TS"
  git -C "$repo" push -q origin main >/dev/null 2>&1
  git -C "$repo" worktree add -q --no-track -b "feat/$1" "$root/wt" origin/main >/dev/null 2>&1
  touch -d "@$OLD_TS" "$root/wt/.git"
}
reaped_row() { row "$(run_reap --root "$TEST_TMPDIR/$1")" "/$1/wt"; }

automation_root auto-down '{"conventions": {"sourceControl": {"workspaceEnvironmentDown": true}}}'
assert_eq "automation.json: workspaceEnvironmentDown keeps the worktree" "keep workspace-down kept" "$(reaped_row auto-down)"
automation_root auto-down-text '{"conventions": {"sourceControl": {"workspaceEnvironmentDown": "yes"}}}'
assert_eq "automation.json: a value that is neither true nor false keeps the worktree" "keep workspace-down kept" "$(reaped_row auto-down-text)"
automation_root auto-down-broken '{"conventions": {"sourceControl": {"workspaceEnvironmentDown": false'
assert_eq "automation.json: broken JSON that names the key keeps the worktree" "keep workspace-down kept" "$(reaped_row auto-down-broken)"
automation_root auto-down-false '{"conventions": {"sourceControl": {"workspaceEnvironmentDown": false}}}'
assert_eq "automation.json: false does not keep the worktree" "remove landed removed" "$(reaped_row auto-down-false)"
automation_root auto-held '{}'
automation_root auto-regen '{"conventions": {"sourceControl": {"worktreeRegenerableFolders": ["scratch"]}}}'
for name in auto-held auto-regen; do
  mkdir "$TEST_TMPDIR/$name/wt/scratch"
  printf 'x\n' >"$TEST_TMPDIR/$name/wt/scratch/out.txt"
  reaped_row "$name" >/dev/null
done
assert_dir_exists "a file in an ignored folder holds the worktree" "$TEST_TMPDIR/auto-held/wt"
assert_dir_absent "automation.json: a file in a worktreeRegenerableFolders folder does not" "$TEST_TMPDIR/auto-regen/wt"

RL_BIN="$TEST_TMPDIR/rl-bin"
RL_LOG="$TEST_TMPDIR/rl.log"
mkdir -p "$RL_BIN" "$TEST_TMPDIR/root-rl"
printf '#!/usr/bin/env bash\necho call >>%q\necho "GraphQL: API rate limit exceeded" >&2\nexit 1\n' "$RL_LOG" >"$RL_BIN/gh"
chmod +x "$RL_BIN/gh"
for name in rl1 rl2; do
  automation_root "$name" '{}'
  commit_at "$TEST_TMPDIR/$name/wt" "$name.txt" "$name" "$name" "$OLD_TS"
  git -C "$TEST_TMPDIR/$name-repo" worktree move "$TEST_TMPDIR/$name/wt" "$TEST_TMPDIR/root-rl/$name"
  touch -d "@$OLD_TS" "$TEST_TMPDIR/root-rl/$name/.git"
done
OUT_RL="$(PATH="$RL_BIN:$PATH" reap_env env WORKTREE_REAP_PROC_ROOT="$PROC_OK" bash "$REAP" --root "$TEST_TMPDIR/root-rl" --dry-run --no-log 2>&1)"
assert_contains "a rate limit turns the merged-PR proof off" "$OUT_RL" "rate limit; the merged-PR proof is off"
assert_eq "a rate limit in one repository stops the calls for the next" 1 "$(wc -l <"$RL_LOG" | tr -d ' ')"

for text in 'lane active on %s' 'line#worktree '; do
  assert_eq "'$text' has one home" "$SCRIPT_DIR/lib/worktree-facts.sh" \
    "$(grep -Rl --include='*.sh' --exclude='*.test.sh' -- "$text" "$SCRIPT_DIR"/worktree-*.sh "$SCRIPT_DIR/lib")"
done

LONE="$TEST_TMPDIR/lone-reap"
mkdir -p "$LONE/lib"
cp -p "$SCRIPT_DIR"/worktree-reap*.sh "$LONE/"
for f in "$SCRIPT_DIR"/lib/*; do [[ "$f" == */worktree-holders.sh || -d "$f" ]] || cp -p "$f" "$LONE/lib/"; done
LONE_ERR="$(reap_env env WORKTREE_REAP_SCRIPTS="$SCRIPT_DIR" bash "$LONE/worktree-reap.sh" --root "$ROOT1" --no-log --no-pr-proof 2>&1 >/dev/null)"
assert_exit "a reap without lib/worktree-holders.sh beside it refuses with exit 2" 2 "$?"
assert_contains "the refusal names the missing holder library" "$LONE_ERR" "lib/worktree-holders.sh not found"

RECORDS="$SCRIPT_DIR/worktree-reap-plugin-records.sh"
printf '{broken\n' >"$CFG/plugins/installed_plugins.json"
CLAUDE_CONFIG_DIR="$CFG" bash "$RECORDS" check "$ROOT1/wt-dirty" >/dev/null 2>&1
assert_exit "an unreadable record file does not pass the check" 3 "$?"
UNREAD_ROOT="$TEST_TMPDIR/root-unread"
landed_root root-unread >/dev/null
reap_env env WORKTREE_REAP_PROC_ROOT="$PROC_OK" bash "$REAP" --root "$UNREAD_ROOT" --no-log --no-pr-proof >/dev/null 2>&1
assert_eq "an unreadable record file keeps the landed worktree" "keep extension-failed kept" "$(row "$(latest_run)" /root-unread/wt)"
assert_dir_exists "that worktree stays on disk" "$UNREAD_ROOT/wt"

assert_eq "the reaper's gh calls go through the budget library" "$(cd "$SCRIPT_DIR/../lib" && pwd)/gh-reads.sh" \
  "$(env -u RUNNER_TEMP bash -c '. "$1" && printf %s "$_gh_seam_reads"' _ "$SCRIPT_DIR/lib/gh.sh")"

[[ $FAILED -eq 0 ]] || exit 1
