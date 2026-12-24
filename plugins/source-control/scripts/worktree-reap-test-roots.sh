# shellcheck shell=bash
# Two worktree roots holding landed, dirty, carried and locked worktrees; sourced, never run.
# shellcheck disable=SC2034,SC2153,SC2154 # the suites and worktree-reap-test-fixtures.sh hold the other side
IFS=$'\t' read -r REPO ORIGIN < <(mkrepo_with_origin) || exit 2
printf '*.env\n' >"$REPO/.gitignore"
printf '*.env' >"$REPO/.worktreeinclude"
git -C "$REPO" add .gitignore .worktreeinclude
GIT_AUTHOR_DATE="@$OLD_TS +0000" GIT_COMMITTER_DATE="@$OLD_TS +0000" \
  git -C "$REPO" commit -qm "add worktreeinclude"
git -C "$REPO" push -q origin main
printf 'main-env\n' >"$REPO/app.env"

ROOT1="$TEST_TMPDIR/root1"
ROOT2="$TEST_TMPDIR/root2-chezmoi"
mkdir -p "$ROOT1" "$ROOT2"

git -C "$REPO" worktree add -q --detach "$ROOT1/wt-detached" main >/dev/null 2>&1
touch -d "@$OLD_TS" "$ROOT1/wt-detached/.git"

for i in 1 2 3; do
  wt="$ROOT1/wt-notrack-$i"
  git -C "$REPO" worktree add -q --no-track -b "feat/notrack-$i" "$wt" origin/main >/dev/null 2>&1
  commit_at "$wt" "nt-$i.txt" "nt $i" "nt $i" "$OLD_TS"
  git -C "$REPO" merge -q --ff-only "feat/notrack-$i" >/dev/null 2>&1
  git -C "$REPO" push -q origin main >/dev/null 2>&1
  touch -d "@$OLD_TS" "$wt/.git"
  git -C "$REPO" worktree lock --reason "$(make_lock_reason "stale-sess-$i")" "$wt"
done

git -C "$REPO" worktree add -q -b feat/dirty-untracked "$ROOT1/wt-dirty" main >/dev/null 2>&1
commit_at "$ROOT1/wt-dirty" "d.txt" "d" "d" "$OLD_TS"
git -C "$ROOT1/wt-dirty" push -q -u origin feat/dirty-untracked >/dev/null 2>&1
git -C "$REPO" merge -q --ff-only feat/dirty-untracked >/dev/null 2>&1
git -C "$REPO" push -q origin main >/dev/null 2>&1
git -C "$ORIGIN" branch -D feat/dirty-untracked >/dev/null 2>&1
printf 'untracked!\n' >"$ROOT1/wt-dirty/keep-me.txt"
touch -d "@$OLD_TS" "$ROOT1/wt-dirty/.git"

git -C "$REPO" worktree add -q -b feat/carried-diff "$ROOT1/wt-carried" main >/dev/null 2>&1
commit_at "$ROOT1/wt-carried" "c.txt" "c" "c" "$OLD_TS"
git -C "$ROOT1/wt-carried" push -q -u origin feat/carried-diff >/dev/null 2>&1
git -C "$REPO" merge -q --ff-only feat/carried-diff >/dev/null 2>&1
git -C "$REPO" push -q origin main >/dev/null 2>&1
git -C "$ORIGIN" branch -D feat/carried-diff >/dev/null 2>&1
printf 'edited-in-wt\n' >"$ROOT1/wt-carried/app.env"
touch -d "@$OLD_TS" "$ROOT1/wt-carried/.git"

git -C "$REPO" worktree add -q --no-track -b feat/local-record "$ROOT1/wt-local" origin/main >/dev/null 2>&1
touch -d "@$OLD_TS" "$ROOT1/wt-local/.git"

git -C "$REPO" worktree add -q --no-track -b feat/reasonless "$ROOT1/wt-reasonless" origin/main >/dev/null 2>&1
touch -d "@$OLD_TS" "$ROOT1/wt-reasonless/.git"
git -C "$REPO" worktree lock "$ROOT1/wt-reasonless"

IFS=$'\t' read -r REPO2 _ORIGIN2 < <(mkrepo_with_origin) || exit 2
git -C "$REPO2" worktree add -q --no-track -b feat/chez-landed "$ROOT2/wt-chez" origin/main >/dev/null 2>&1
touch -d "@$OLD_TS" "$ROOT2/wt-chez/.git"

INC_FILE="$TEST_TMPDIR/chez.gitconfig"
printf '[worktreeroot]\n\tpath = %s\n' "$ROOT2" >"$INC_FILE"
GCFG="$TEST_TMPDIR/gitconfig"
{
  printf '[worktreeroot]\n\tpath = %s\n' "$ROOT1"
  printf '[includeIf "gitdir:%s/"]\n\tpath = %s\n' "$REPO2" "$INC_FILE"
} >"$GCFG"

WT1_PHYS="$(physical_dir "$ROOT1/wt-notrack-1")"
WT_LOCAL_PHYS="$(physical_dir "$ROOT1/wt-local")"
ROOT1_PHYS="$(physical_dir "$ROOT1")"
cat >"$CFG/plugins/installed_plugins.json" <<EOF
{
  "plugins": {
    "source-control@melodic-software": [
      {"scope": "project", "projectPath": "$WT1_PHYS", "installPath": "/tmp/p1"},
      {"scope": "local", "projectPath": "$WT_LOCAL_PHYS", "installPath": "/tmp/p2"}
    ],
    "kept@m": [
      {"scope": "user", "installPath": "/tmp/p3"},
      {"scope": "project", "projectPath": "$ROOT1_PHYS/gone-eligible", "installPath": "/tmp/p3"}
    ],
    "unheld@m": [
      {"scope": "project", "projectPath": "$ROOT1_PHYS/gone-unheld", "installPath": "/tmp/p4"}
    ],
    "elsewhere@m": [
      {"scope": "user", "installPath": "/tmp/p5"},
      {"scope": "project", "projectPath": "$TEST_TMPDIR/no-root/gone", "installPath": "/tmp/p5"}
    ]
  }
}
EOF

wrap_reap_scripts
