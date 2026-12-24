#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"
# shellcheck source=lib/worktree-holders.sh
source "$SCRIPT_DIR/lib/worktree-holders.sh"
# shellcheck source=lib/worktree-facts.sh
source "$SCRIPT_DIR/lib/worktree-facts.sh"

(
  holders_proc_targets_z() {
    printf '/elsewhere\0'
    return 1
  }
  holders_proc_hold /target "$PROC_OK" true
)
assert_exit "a truncated process stream is not a clean miss" 2 "$?"
(
  # shellcheck disable=SC2329 # false-positive: holders_win_listing calls it by name
  partial_win() {
    printf '%s\n' 'editor.exe'
    return 1
  }
  holders_win_listing partial_win >/dev/null
)
assert_exit "a failed Windows query with output cannot authorize cleanup" 1 "$?"
if command -v perl >/dev/null 2>&1; then
  mkdir -p "$TEST_TMPDIR/partial/33333/fd" "$TEST_TMPDIR/partial/44444/fd"
  ln -s /elsewhere "$TEST_TMPDIR/partial/33333/cwd"
  holders_live_targets_z "$TEST_TMPDIR/partial" all >/dev/null
  assert_exit "an unreadable user process cannot be hidden behind a valid one" 1 "$?"
  ln -s /elsewhere "$TEST_TMPDIR/partial/44444/cwd"
  holders_live_targets_z "$TEST_TMPDIR/partial" all >/dev/null
  assert_exit "two readable processes supply a complete snapshot" 0 "$?"
fi
if command -v perl >/dev/null 2>&1 && ((EUID != 0)); then
  mkdir -p "$TEST_TMPDIR/undump/55555/fd" "$TEST_TMPDIR/undump/66666/fd"
  ln -s / "$TEST_TMPDIR/undump/55555/environ"
  printf '55555 (agent) S 1 \n' >"$TEST_TMPDIR/undump/55555/stat"
  printf 'agent\0-a\0/work/tree/sock\0relative\0' >"$TEST_TMPDIR/undump/55555/cmdline"
  ln -s /elsewhere "$TEST_TMPDIR/undump/66666/cwd"
  undump_out="$(holders_live_targets_z "$TEST_TMPDIR/undump" cwd | tr '\0' '\n')"
  assert_exit "a non-dumpable user process does not void the snapshot" 0 "$?"
  assert_contains "a non-dumpable process is matched by its path arguments" "$undump_out" "$TEST_TMPDIR/undump/55555"$'\t'"/work/tree/sock"
  assert_not_contains "a non-dumpable process's relative arguments are not paths" "$undump_out" "relative"
  rm -f "$TEST_TMPDIR/undump/55555/environ"
  : >"$TEST_TMPDIR/undump/55555/environ"
  holders_live_targets_z "$TEST_TMPDIR/undump" cwd >/dev/null
  assert_exit "an unreadable process whose environ is the caller's still voids the snapshot" 1 "$?"
  rm -f "$TEST_TMPDIR/undump/55555/environ"
  holders_live_targets_z "$TEST_TMPDIR/undump" cwd >/dev/null
  assert_exit "an unreadable process with no environ still voids the snapshot" 1 "$?"
  mkdir -p "$TEST_TMPDIR/vanish/77777" "$TEST_TMPDIR/vanish/88888"
  ln -s /elsewhere "$TEST_TMPDIR/vanish/88888/cwd"
  mkfifo "$TEST_TMPDIR/vanish/77777/stat"
  (
    exec 3>"$TEST_TMPDIR/vanish/77777/stat"
    rm -rf "$TEST_TMPDIR/vanish/77777"
    printf '77777 (short) R 1 \n' >&3
    exec 3>&-
  ) &
  vanish_writer=$!
  vanish_out="$(holders_live_targets_z "$TEST_TMPDIR/vanish" cwd | tr '\0' '\n')"
  vanish_rc=$?
  wait "$vanish_writer"
  assert_exit "a process vanishing between stat and environ does not void the snapshot" 0 "$vanish_rc"
  assert_contains "the surviving process is still returned after a peer vanishes" "$vanish_out" "$TEST_TMPDIR/vanish/88888"$'\t'"/elsewhere"
fi

IFS=$'\t' read -r repo _ < <(mkrepo_with_origin) || exit 2
printf '*.env\n.work/\n' >"$repo/.gitignore"
printf '*.env\n' >"$repo/.worktreeinclude"
git -C "$repo" add .gitignore .worktreeinclude
GIT_AUTHOR_DATE="@$OLD_TS" GIT_COMMITTER_DATE="@$OLD_TS" git -C "$repo" commit -qm ignore
git -C "$repo" push -q origin main || exit 1
printf 'initial\n' >"$repo/app.env"
root="$TEST_TMPDIR/worktrees"
mkdir -p "$root" "$TEST_TMPDIR/bin"
export REAL_GIT RACE_ROOT="$root" RACE_PROC="$PROC_OK"
REAL_GIT="$(command -v git)"
for n in entered carried detached locked swapped lostref lostarchive resumed bisect advanced idle; do
  git -C "$repo" worktree add -q --no-track -b "feat/$n" "$root/$n" origin/main || exit 1
  bash "$SCRIPT_DIR/worktree-include.sh" copy --from "$repo" --to "$root/$n" >/dev/null || exit 1
  touch -d "@$OLD_TS" "$root/$n/.git"
done
old_claim() {
  HOSTNAME="$HOST_NAME" worktree_lock_reason worktree-create.sh "$1" | sed 's/since [^;]*/since 2020-01-01T00:00:00Z/'
}
git -C "$repo" worktree lock --reason "$(old_claim changed)" "$root/swapped"
git -C "$repo" worktree lock --reason "$(old_claim awake)" "$root/resumed"
NEW_OWNER="$(old_claim different)"
export NEW_OWNER
(
  worktree_claim_guard "$repo" || exit 9
  bash "$SCRIPT_DIR/worktree-claim.sh" claim "$root/idle" --repo-dir "$repo" --session-id arriving 8>&- >/dev/null 2>&1
)
assert_exit "claim cannot race a guarded handoff" 5 "$?"

cat >"$TEST_TMPDIR/bin/git" <<'EOF'
#!/usr/bin/env bash
if [[ "$2" == */resumed && "$3" == ls-files && "$4" == -o && -f "$RACE_ROOT/resuming" ]]; then
  touch "$CLAUDE_CONFIG_DIR/projects/-proj/awake.jsonl"
fi
if [[ "$2" == */lostarchive && "$3" == ls-files && "$4" == -o && -f "$RACE_ROOT/archive-ready" ]]; then
  rm -f -- "$(<"$RACE_ROOT/archive-ready")"/.work/reaped/*-feat-lostarchive-*.tar.gz
  touch "$RACE_ROOT/archive-gone"
fi
if [[ "$3" == branch && "${!#}" == feat/advanced && -f "$RACE_ROOT/advancing" ]]; then
  tip="$("$REAL_GIT" -C "$2" commit-tree 'HEAD^{tree}' -p HEAD -m unpublished)" || exit 1
  "$REAL_GIT" -C "$2" update-ref refs/heads/feat/advanced "$tip" || exit 1
  printf '%s\n' "$tip" >"$RACE_ROOT/new-tip"
fi
if [[ " $* " == *' update-ref '* && " $* " == *' refs/reaped/'* ]]; then
  "$REAL_GIT" "$@" || exit 1
  for arg in "$@"; do
    [[ "$arg" == refs/reaped/*/feat/* ]] || continue
    name="${arg##*/}"
    wt="$RACE_ROOT/$name"
    case "$name" in
      entered) ln -s "$wt" "$RACE_PROC/9999/fd/7" ;;
      resumed) touch "$RACE_ROOT/resuming" ;;
      bisect) touch "$("$REAL_GIT" -C "$wt" rev-parse --absolute-git-dir)/BISECT_LOG" ;;
      advanced) touch "$RACE_ROOT/advancing" ;;
      carried) printf 'after archive\n' >"$wt/app.env" ;;
      detached) "$REAL_GIT" -C "$wt" switch --quiet --detach ;;
      locked) "$REAL_GIT" -C "$wt" worktree lock --reason "ongoing work" "$wt" ;;
      lostref) "$REAL_GIT" -C "$wt" update-ref -d "$arg" ;;
      lostarchive) printf '%s\n' "$2" >"$RACE_ROOT/archive-ready" ;;
      swapped)
        "$REAL_GIT" -C "$wt" worktree unlock "$wt"
        "$REAL_GIT" -C "$wt" worktree lock --reason "$NEW_OWNER" "$wt"
        ;;
      *) ;;
    esac
    printf '%s\n' "$name" >>"$RACE_ROOT/injected"
  done
  exit 0
fi
exec "$REAL_GIT" "$@"
EOF
chmod +x "$TEST_TMPDIR/bin/git"
run="$(PATH="$TEST_TMPDIR/bin:$PATH" run_reap --root "$root")"
assert_eq "all post-archive hooks ran" "11" "$(wc -l <"$root/injected" | tr -d ' ')"
assert_file_exists "the owner resumed during the final held-file scan" "$CFG/projects/-proj/awake.jsonl"
assert_file_exists "the archive disappeared during the final held-file scan" "$root/archive-gone"
assert_file_exists "the branch advanced at deletion" "$root/new-tip"
assert_eq "an unpublished tip survives" "$(cat "$root/new-tip")" "$(git -C "$repo" rev-parse --verify -q refs/heads/feat/advanced)"
for n in entered carried detached locked swapped lostref lostarchive resumed bisect; do
  assert_dir_exists "a late change protects $n" "$root/$n"
  assert_contains "a late change is reported as kept for $n" "$(row "$run" "/$n")" " kept"
done
assert_eq "late ignored edit survives" "after archive" "$(cat "$root/carried/app.env" 2>/dev/null)"
assert_dir_absent "idle control remains eligible" "$root/idle"
[[ $FAILED -eq 0 ]] || exit 1
