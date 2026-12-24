#!/usr/bin/env bash
# test-scope: plugins/source-control/scripts/landed-work.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=landed-work-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/landed-work-test-fixtures.sh"

W="$(mkfixture)" || exit 2
WT_WA="$TEST_TMPDIR/wt-window-a"
WT_WB="$TEST_TMPDIR/wt-window-b"
WT_WC="$TEST_TMPDIR/wt-window-c"
SEED="$(git -C "$W" rev-parse HEAD)"
git -C "$W" worktree add -q -b feat-window-a "$WT_WA" main >/dev/null 2>&1
commit_in "$WT_WA" wa1.txt "window a one" "wa1"
commit_in "$WT_WA" wa2.txt "window a two" "wa2"
git -C "$W" merge --squash feat-window-a >/dev/null 2>&1
git -C "$W" commit -qm "squash feat-window-a" >/dev/null 2>&1
git -C "$W" push -q origin main >/dev/null 2>&1
git -C "$W" worktree add -q -b feat-window-b "$WT_WB" main >/dev/null 2>&1
commit_in "$WT_WB" wb1.txt "window b one" "wb1"
commit_in "$WT_WB" wb2.txt "window b two" "wb2"
commit_in "$W" wb1.txt "window b one" "wb1 on main"
commit_in "$W" wb2.txt "window b two" "wb2 on main"
git -C "$W" push -q origin main >/dev/null 2>&1
git -C "$W" worktree add -q -b feat-window-c "$WT_WC" main >/dev/null 2>&1
commit_in "$WT_WC" wc1.txt "window c one" "wc1"
commit_in "$W" wmain.txt "main moves on" "main advances"
git -C "$W" push -q origin main >/dev/null 2>&1

REAL_GIT="$(command -v git)"
SHIM_BIN="$TEST_TMPDIR/git-shim"
WINDOW_LOG="$TEST_TMPDIR/window-renders"
mkdir -p "$SHIM_BIN"
cat >"$SHIM_BIN/git" <<'SHIM'
#!/usr/bin/env bash
case " $* " in
*" --no-walk "*) tee -a "$GIT_SHIM_LOG" | "$REAL_GIT" "$@" ;;
*) exec "$REAL_GIT" "$@" ;;
esac
SHIM
chmod +x "$SHIM_BIN/git"

BASE_TOTAL="$(git -C "$W" rev-list --count --no-merges "$SEED..origin/main")"

for ORDER in newest-first oldest-first; do
  : >"$WINDOW_LOG"
  if [[ "$ORDER" == "newest-first" ]]; then
    TARGETS=(--worktree "$WT_WC" --worktree "$WT_WB" --worktree "$WT_WA")
  else
    TARGETS=(--worktree "$WT_WA" --worktree "$WT_WB" --worktree "$WT_WC")
  fi
  OUT="$(PATH="$SHIM_BIN:$PATH" REAL_GIT="$REAL_GIT" GIT_SHIM_LOG="$WINDOW_LOG" \
    bash "$ENGINE" "${TARGETS[@]}" --no-peers)"
  assert_eq "window ($ORDER): the squash worktree is landed by range patch-id" \
    "range-patchid" "$(col "$(row "$OUT" "wt-window-a")" $C_METHOD)"
  assert_eq "window ($ORDER): the twin-commit worktree is landed per commit" \
    "per-commit-patchid" "$(col "$(row "$OUT" "wt-window-b")" $C_METHOD)"
  assert_eq "window ($ORDER): the unlanded worktree is not landed" \
    "no" "$(col "$(row "$OUT" "wt-window-c")" $C_LANDED)"
  assert_eq "window ($ORDER): every base commit back to the oldest merge-base is hashed" \
    "$BASE_TOTAL" "$(sort -u "$WINDOW_LOG" | grep -c .)"
  assert_eq "window ($ORDER): no base commit is hashed twice across the worktrees" \
    "$BASE_TOTAL" "$(grep -c . "$WINDOW_LOG")"

  for WT in "$WT_WA" "$WT_WB" "$WT_WC"; do
    ALONE="$(bash "$ENGINE" --worktree "$WT" --no-peers | sed -n 2p)"
    assert_eq "window ($ORDER): ${WT##*/} classifies the same alone as beside the others" \
      "$ALONE" "$(row "$OUT" "${WT##*/}")"
  done
done

W="$(mkfixture)" || exit 2
WT_UNTRACKED="$TEST_TMPDIR/wt-untracked-only"
git -C "$W" worktree add -q -b feat-untracked "$WT_UNTRACKED" main >/dev/null 2>&1
commit_in "$WT_UNTRACKED" tracked.txt "pushed" "pushed commit"
git -C "$WT_UNTRACKED" push -q -u origin feat-untracked >/dev/null 2>&1
printf 'untracked\n' >"$WT_UNTRACKED/loose.txt"
OUT="$(bash "$ENGINE" --repo-dir "$W" --no-peers)"
R="$(row "$OUT" "wt-untracked-only")"
assert_eq "untracked-only: unpushed is 0" "0" "$(col "$R" $C_UNPUSHED)"
assert_eq "untracked-only: untracked count is 1" "1" "$(col "$R" 12)"
assert_eq "untracked-only: risk is dirty, never ok" "dirty" "$(col "$R" $C_RISK)"

WT_LANDED_DIRTY="$TEST_TMPDIR/wt-landed-dirty"
git -C "$W" worktree add -q -b feat-landed-dirty "$WT_LANDED_DIRTY" main >/dev/null 2>&1
commit_in "$WT_LANDED_DIRTY" ld.txt "landed" "add ld.txt"
git -C "$W" merge --squash feat-landed-dirty >/dev/null 2>&1
git -C "$W" commit -qm "squash feat-landed-dirty" >/dev/null 2>&1
git -C "$W" push -q origin main >/dev/null 2>&1
printf 'uncommitted edit\n' >>"$WT_LANDED_DIRTY/ld.txt"
OUT="$(bash "$ENGINE" --repo-dir "$W" --no-peers)"
R="$(row "$OUT" "wt-landed-dirty")"
assert_eq "landed+dirty: landed is yes" "yes" "$(col "$R" $C_LANDED)"
assert_eq "landed+dirty: dirty outranks landed" "dirty" "$(col "$R" $C_RISK)"

git -C "$WT_LANDED_DIRTY" checkout -- ld.txt >/dev/null 2>&1
printf 'untracked on landed\n' >"$WT_LANDED_DIRTY/untracked-landed.txt"
OUT="$(bash "$ENGINE" --repo-dir "$W" --no-peers)"
R="$(row "$OUT" "wt-landed-dirty")"
assert_eq "landed+untracked: landed is yes" "yes" "$(col "$R" $C_LANDED)"
assert_eq "landed+untracked: untracked outranks landed" "dirty" "$(col "$R" $C_RISK)"

BAD_STATUS_BIN="$TEST_TMPDIR/bad-status-bin"
mkdir -p "$BAD_STATUS_BIN"
cat >"$BAD_STATUS_BIN/git" <<'SHIM'
#!/usr/bin/env bash
case " $* " in
*" status --porcelain "*) exit 128 ;;
*) exec "$REAL_GIT" "$@" ;;
esac
SHIM
chmod +x "$BAD_STATUS_BIN/git"
OUT="$(PATH="$BAD_STATUS_BIN:$PATH" REAL_GIT="$REAL_GIT" \
  bash "$ENGINE" --worktree "$WT_LANDED_DIRTY" --no-peers)"
R="$(row "$OUT" "wt-landed-dirty")"
assert_eq "unreadable status: counts emit ?" "?" "$(col "$R" 9)"
assert_eq "unreadable status: risk is UNKNOWN, outranking landed and dirty" "UNKNOWN" "$(col "$R" $C_RISK)"

W="$(mkfixture)" || exit 2
WT_NOTRACK_FF="$TEST_TMPDIR/wt-notrack-ff"
git -C "$W" worktree add -q --no-track -b feat-notrack-ff "$WT_NOTRACK_FF" origin/main >/dev/null 2>&1
commit_in "$WT_NOTRACK_FF" ff.txt "fast-forward" "ff commit"
git -C "$W" merge -q --ff-only feat-notrack-ff >/dev/null 2>&1
git -C "$W" push -q origin main >/dev/null 2>&1

WT_NOTRACK_MC="$TEST_TMPDIR/wt-notrack-mc"
git -C "$W" worktree add -q --no-track -b feat-notrack-mc "$WT_NOTRACK_MC" origin/main >/dev/null 2>&1
commit_in "$WT_NOTRACK_MC" mc.txt "merge-commit" "mc commit"
commit_in "$W" base-side.txt "base side" "advance main"
git -C "$W" merge -q --no-ff --no-edit feat-notrack-mc >/dev/null 2>&1
git -C "$W" push -q origin main >/dev/null 2>&1

OUT="$(bash "$ENGINE" --repo-dir "$W" --no-peers)"
R_FF="$(row "$OUT" "wt-notrack-ff")"
assert_eq "no-track FF: unpushed is 0" "0" "$(col "$R_FF" $C_UNPUSHED)"
assert_eq "no-track FF: landed is yes" "yes" "$(col "$R_FF" $C_LANDED)"
assert_eq "no-track FF: method is ancestor" "ancestor" "$(col "$R_FF" $C_METHOD)"
assert_eq "no-track FF: risk is landed" "landed" "$(col "$R_FF" $C_RISK)"
R_MC="$(row "$OUT" "wt-notrack-mc")"
assert_eq "no-track merge-commit: unpushed is 0" "0" "$(col "$R_MC" $C_UNPUSHED)"
assert_eq "no-track merge-commit: landed is yes" "yes" "$(col "$R_MC" $C_LANDED)"
assert_eq "no-track merge-commit: method is ancestor" "ancestor" "$(col "$R_MC" $C_METHOD)"
assert_eq "no-track merge-commit: risk is landed" "landed" "$(col "$R_MC" $C_RISK)"

STATS_OFFLINE="$TEST_TMPDIR/stats-offline.txt"
bash "$ENGINE" --repo-dir "$W" --no-peers --stats-file "$STATS_OFFLINE" >/dev/null
assert_contains "stats-file offline: gh_calls=0" "$(cat "$STATS_OFFLINE")" "gh_calls=0"
assert_contains "stats-file offline: rate_limited=no" "$(cat "$STATS_OFFLINE")" "rate_limited=no"

W_RL="$(mkfixture)" || exit 2
WT_RL="$TEST_TMPDIR/wt-rl"
git -C "$W_RL" worktree add -q -b feat-rl "$WT_RL" main >/dev/null 2>&1
commit_in "$WT_RL" rl.txt "rl" "rl commit"
RL_BIN="$TEST_TMPDIR/rl-bin"
mkdir -p "$RL_BIN"
cat >"$RL_BIN/gh" <<'STUB'
#!/usr/bin/env bash
echo "GraphQL: API rate limit already exceeded for user ID 1" >&2
exit 1
STUB
chmod +x "$RL_BIN/gh"
STATS_RL="$TEST_TMPDIR/stats-rl.txt"
PATH="$RL_BIN:$PATH" bash "$ENGINE" --repo-dir "$W_RL" --no-peers --merged-pr-proof \
  --stats-file "$STATS_RL" >/dev/null 2>/dev/null
assert_contains "stats-file rate-limited: gh_calls=1" "$(cat "$STATS_RL")" "gh_calls=1"
assert_contains "stats-file rate-limited: rate_limited=yes" "$(cat "$STATS_RL")" "rate_limited=yes"

bash "$ENGINE" --repo-dir "$W" --stats-file >/dev/null 2>&1
assert_eq "stats-file without value is usage (exit 2)" "2" "$?"

W_PAR="$(mkfixture)" || exit 2
WT_PAR_LANDED="$TEST_TMPDIR/wt-par-landed"
WT_PAR_STRANDED="$TEST_TMPDIR/wt-par-stranded"
WT_PAR_PEER="$TEST_TMPDIR/wt-par-peer"
git -C "$W_PAR" worktree add -q -b feat-par-landed "$WT_PAR_LANDED" main >/dev/null 2>&1
git -C "$W_PAR" worktree add -q -b feat-par-stranded "$WT_PAR_STRANDED" main >/dev/null 2>&1
commit_in "$WT_PAR_STRANDED" strand.txt "strand" "strand commit"
STRAND_OID="$(git -C "$WT_PAR_STRANDED" rev-parse HEAD)"
git -C "$W_PAR" worktree add -q --detach "$WT_PAR_PEER" "$STRAND_OID" >/dev/null 2>&1
OUT_PAR="$(bash "$ENGINE" --repo-dir "$W_PAR" --jobs 4)"
assert_eq "parallel --jobs 4: landed row skips peer detection" "-" "$(col "$(row "$OUT_PAR" "wt-par-landed")" $C_PEERS)"
assert_contains "parallel --jobs 4: stranded row still detects peer worktree" \
  "$(col "$(row "$OUT_PAR" "wt-par-stranded")" $C_PEERS)" "wt-par-peer"

[[ $FAILED -eq 0 ]] || exit 1
