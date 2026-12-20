#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"

CLEANUP="$SCRIPT_DIR/worktree-cleanup.sh"
# shellcheck source=lib/worktree-age.sh
source "$SCRIPT_DIR/lib/worktree-age.sh"
# shellcheck source=lib/worktree-in-use.sh
source "$SCRIPT_DIR/lib/worktree-in-use.sh"

EMPTY_CODEX="$TEST_TMPDIR/codex-empty"
EMPTY_AGY="$TEST_TMPDIR/agy-empty"
mkdir -p "$EMPTY_CODEX" "$EMPTY_AGY"

clean_env() {
  CLAUDE_CONFIG_DIR="${CLAUDE_CONFIG_DIR:-$CFG}" \
    WORKTREE_IN_USE_CLAUDE_DIR="$CFG" \
    WORKTREE_IN_USE_CODEX_DIR="$EMPTY_CODEX" \
    WORKTREE_IN_USE_ANTIGRAVITY_DIR="$EMPTY_AGY" \
    HOSTNAME="$HOST_NAME" \
    WORKTREE_REAP_PROC_ROOT="${WORKTREE_REAP_PROC_ROOT:-$PROC_OK}" \
    WORKTREE_REAP_NOW="$1" \
    bash "$CLEANUP" "${@:2}"
}

reap_env() {
  CLAUDE_CONFIG_DIR="$CFG" \
    WORKTREE_IN_USE_CLAUDE_DIR="$CFG" \
    WORKTREE_IN_USE_CODEX_DIR="$EMPTY_CODEX" \
    WORKTREE_IN_USE_ANTIGRAVITY_DIR="$EMPTY_AGY" \
    HOSTNAME="$HOST_NAME" \
    WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
    WORKTREE_REAP_NOW="$1" \
    bash "$REAP" --no-log --no-pr-proof --no-cache "${@:2}"
}

set_reflog_ts() {
  local wt="$1" ts="$2" gd
  gd="$(git -C "$wt" rev-parse --absolute-git-dir)"
  local hd
  hd="$(git -C "$wt" rev-parse HEAD)"
  mkdir -p "$gd/logs"
  printf '0000000000000000000000000000000000000000 %s Test <t@t.t> %s +0000\tcheckout: moving\n' "$hd" "$ts" >"$gd/logs/HEAD"
}

set_branch_reflog_ts() {
  local repo="$1" br="$2" ts="$3" gd hd
  gd="$(git -C "$repo" rev-parse --git-common-dir)"
  [[ "$gd" == /* || "$gd" =~ ^[A-Za-z]:[/\\] ]] || gd="$repo/$gd"
  hd="$(git -C "$repo" rev-parse "refs/heads/$br")"
  mkdir -p "$(dirname "$gd/logs/refs/heads/$br")"
  printf '0000000000000000000000000000000000000000 %s Test <t@t.t> %s +0000\tbranch: Created\n' "$hd" "$ts" >"$gd/logs/refs/heads/$br"
}

age_all_files() {
  local dir="$1" ts="$2"
  find -P "$dir" -exec touch -d "@$ts" {} + 2>/dev/null || true
  touch -d "@$ts" "$dir" 2>/dev/null || true
}

NOW_BASE=$(date +%s)
AGE_OLD=$((NOW_BASE - 20 * 86400))
AGE_RECENT=$((NOW_BASE - 3 * 86400))

IFS=$'\t' read -r REPO_AGE _ORG_AGE <<<"$(mkrepo_with_origin)"
ROOT_AGE="$TEST_TMPDIR/root-age-unit"
mkdir -p "$ROOT_AGE"
WT_REWRITTEN="$ROOT_AGE/wt-rewritten-reflog"
git -C "$REPO_AGE" worktree add -q -b feat/rewritten "$WT_REWRITTEN" origin/main >/dev/null 2>&1
commit_at "$WT_REWRITTEN" a.txt a a "$AGE_OLD"
age_all_files "$WT_REWRITTEN" "$AGE_OLD"
set_reflog_ts "$WT_REWRITTEN" "$AGE_OLD"
touch -d "@$NOW_BASE" "$(git -C "$WT_REWRITTEN" rev-parse --absolute-git-dir)/logs/HEAD"
EP_REWRITTEN="$(worktree_last_touch_epoch "$WT_REWRITTEN")"
assert_eq "age: rewritten logs/HEAD with today's mtime but 20d-old entry counts as 20d old" "20" \
  "$(worktree_age_days "$EP_REWRITTEN" "$NOW_BASE")"

mkdir -p "$WT_REWRITTEN/node_modules/pkg" "$WT_REWRITTEN/.venv/lib"
touch -d "@$AGE_OLD" "$WT_REWRITTEN"
printf 'dep\n' >"$WT_REWRITTEN/node_modules/pkg/index.js"
printf 'venv\n' >"$WT_REWRITTEN/.venv/lib/x.py"
EP_SKIP_CACHE="$(worktree_last_touch_epoch "$WT_REWRITTEN")"
assert_eq "age: files under node_modules and .venv do not reset age" "20" \
  "$(worktree_age_days "$EP_SKIP_CACHE" "$NOW_BASE")"

WT_NOLOG="$ROOT_AGE/wt-empty-reflog"
git -C "$REPO_AGE" worktree add -q -b feat/empty-reflog "$WT_NOLOG" origin/main >/dev/null 2>&1
commit_at "$WT_NOLOG" b.txt b b "$AGE_OLD"
age_all_files "$WT_NOLOG" "$AGE_OLD"
: >"$(git -C "$WT_NOLOG" rev-parse --absolute-git-dir)/logs/HEAD"
EP_EMPTY="$(worktree_last_touch_epoch "$WT_NOLOG")"
assert_eq "age: empty logs/HEAD falls back to commit and newest file" "20" \
  "$(worktree_age_days "$EP_EMPTY" "$NOW_BASE")"
rm -f "$(git -C "$WT_NOLOG" rev-parse --absolute-git-dir)/logs/HEAD"
EP_MISSING="$(worktree_last_touch_epoch "$WT_NOLOG")"
assert_eq "age: missing logs/HEAD falls back to commit and newest file" "20" \
  "$(worktree_age_days "$EP_MISSING" "$NOW_BASE")"

CLONE_DIR="$ROOT_AGE/standalone-clone"
git clone -q "$REPO_AGE" "$CLONE_DIR" >/dev/null 2>&1
age_all_files "$CLONE_DIR" "$AGE_OLD"
EP_SCAN1="$(worktree_last_touch_epoch "$CLONE_DIR")"
EP_SCAN2="$(worktree_last_touch_epoch "$CLONE_DIR")"
assert_eq "age: scanning a standalone clone twice gives the exact same epoch" "$EP_SCAN1" "$EP_SCAN2"
assert_eq "age: scanning a worktree twice gives the exact same epoch" \
  "$(worktree_last_touch_epoch "$WT_REWRITTEN")" "$(worktree_last_touch_epoch "$WT_REWRITTEN")"

IFS=$'\t' read -r REPO_IU _ORG_IU <<<"$(mkrepo_with_origin)"
ROOT_IU="$TEST_TMPDIR/root-in-use"
mkdir -p "$ROOT_IU"
WT_IU_SAFE="$ROOT_IU/wt-safe"
git -C "$REPO_IU" worktree add -q --no-track -b feat/iu-safe "$WT_IU_SAFE" origin/main >/dev/null 2>&1
age_all_files "$WT_IU_SAFE" "$AGE_OLD"
set_reflog_ts "$WT_IU_SAFE" "$AGE_OLD"

BAD_REPORT="$TEST_TMPDIR/report-missing-agy.json"
cat >"$BAD_REPORT" <<'EOF'
{"sources":{"claude_code":{"checked":true,"error":"","paths":[]},"codex":{"checked":true,"error":"","paths":[]},"processes":{"checked":true,"error":"","paths":[]}},"in_use":[],"inotify_inodes":[],"win_lines":[]}
EOF
BAD_OUT="$(WORKTREE_IN_USE_REPORT="$BAD_REPORT" clean_env "$NOW_BASE" --root "$ROOT_IU" --no-log --no-pr-proof 2>&1)"
assert_exit "in-use gate: missing antigravity source refuses deletion with exit 3" 3 "$?"
assert_contains "in-use gate: refusal names the missing source" "$BAD_OUT" "antigravity"
assert_dir_exists "in-use gate: refused run deletes nothing" "$WT_IU_SAFE"

UNCHECKED_REPORT="$TEST_TMPDIR/report-unchecked-codex.json"
cat >"$UNCHECKED_REPORT" <<'EOF'
{"sources":{"claude_code":{"checked":true,"error":"","paths":[]},"codex":{"checked":false,"error":"permission denied","paths":[]},"antigravity":{"checked":true,"error":"","paths":[]},"processes":{"checked":true,"error":"","paths":[]}},"in_use":[],"inotify_inodes":[],"win_lines":[]}
EOF
UNC_OUT="$(WORKTREE_IN_USE_REPORT="$UNCHECKED_REPORT" clean_env "$NOW_BASE" --root "$ROOT_IU" --no-log --no-pr-proof 2>&1)"
assert_exit "in-use gate: unchecked codex source refuses deletion with exit 3" 3 "$?"
assert_contains "in-use gate: refusal names unchecked codex source" "$UNC_OUT" "codex"
assert_dir_exists "in-use gate: unchecked codex deletes nothing" "$WT_IU_SAFE"

WT_IU_PROC="$ROOT_IU/wt-unlocked-proc"
WT_IU_CC="$ROOT_IU/wt-unlocked-cc"
WT_IU_CX="$ROOT_IU/wt-unlocked-codex"
WT_IU_AGY="$ROOT_IU/wt-unlocked-agy"
for pair in "feat/iu-proc:$WT_IU_PROC" "feat/iu-cc:$WT_IU_CC" "feat/iu-cx:$WT_IU_CX" "feat/iu-agy:$WT_IU_AGY"; do
  git -C "$REPO_IU" worktree add -q --no-track -b "${pair%%:*}" "${pair#*:}" origin/main >/dev/null 2>&1
  age_all_files "${pair#*:}" "$AGE_OLD"
  set_reflog_ts "${pair#*:}" "$AGE_OLD"
done

PROC_IU="$TEST_TMPDIR/proc-iu"
mkdir -p "$PROC_IU/5555/fd"
ln -s /tmp "$PROC_IU/5555/cwd"
printf '/usr/bin/tool\0%s/README.md\0' "$(physical_dir "$WT_IU_PROC")" >"$PROC_IU/5555/cmdline"

CC_IU="$TEST_TMPDIR/cc-iu"
mkdir -p "$CC_IU/projects/-p" "$CC_IU/sessions" "$CC_IU/plugins"
printf '{"cwd":"%s"}\n' "$(physical_dir "$WT_IU_CC")" >"$CC_IU/projects/-p/other-live.jsonl"

CX_IU="$TEST_TMPDIR/cx-iu"
mkdir -p "$CX_IU/sessions/2026/12/16"
printf '{"type":"session_meta","payload":{"cwd":"%s"}}\n' "$(physical_dir "$WT_IU_CX")" >"$CX_IU/sessions/2026/12/16/rollout.jsonl"

AGY_IU="$TEST_TMPDIR/agy-iu"
mkdir -p "$AGY_IU/brain/live-conv-1" "$AGY_IU/worktrees"
python3 -I - "$AGY_IU/conversation_summaries.db" "$(physical_dir "$WT_IU_AGY")" "$NOW_BASE" <<'PY'
import json, sqlite3, sys
db, wt, now = sys.argv[1:4]
con = sqlite3.connect(db)
con.execute("CREATE TABLE conversation_summaries (conversation_id TEXT, workspace_uris TEXT, status TEXT, not_fully_idle INT, last_modified_time INT, killed INT)")
con.execute("INSERT INTO conversation_summaries VALUES (?, ?, ?, ?, ?, ?)", ("live-conv-1", json.dumps([f"file://{wt}"]), "CASCADE_RUN_STATUS_RUNNING", 1, int(now), 0))
con.commit()
con.close()
PY

CLAUDE_CONFIG_DIR="$CC_IU" \
  WORKTREE_IN_USE_CLAUDE_DIR="$CC_IU" \
  WORKTREE_IN_USE_CODEX_DIR="$CX_IU" \
  WORKTREE_IN_USE_ANTIGRAVITY_DIR="$AGY_IU" \
  HOSTNAME="$HOST_NAME" \
  WORKTREE_REAP_PROC_ROOT="$PROC_IU" \
  WORKTREE_REAP_NOW="$NOW_BASE" \
  bash "$CLEANUP" --root "$ROOT_IU" --no-log --no-pr-proof >/dev/null 2>&1
assert_exit "in-use 4-source live run exits 0" 0 "$?"
assert_dir_absent "in-use: unused unlocked worktree is removed" "$WT_IU_SAFE"
assert_dir_exists "in-use: unlocked worktree in process cmdline is kept" "$WT_IU_PROC"
assert_dir_exists "in-use: unlocked worktree in active Claude Code transcript is kept" "$WT_IU_CC"
assert_dir_exists "in-use: unlocked worktree in active Codex session is kept" "$WT_IU_CX"
assert_dir_exists "in-use: unlocked worktree in active Antigravity conversation is kept" "$WT_IU_AGY"

IFS=$'\t' read -r REPO_PAR _ORIGIN_PAR <<<"$(mkrepo_with_origin)"
printf '*.env\n.work/\n' >"$REPO_PAR/.gitignore"
printf '*.env\n' >"$REPO_PAR/.worktreeinclude"
git -C "$REPO_PAR" add .gitignore .worktreeinclude
GIT_AUTHOR_DATE="@$AGE_OLD +0000" GIT_COMMITTER_DATE="@$AGE_OLD +0000" git -C "$REPO_PAR" commit -qm "setup include"
git -C "$REPO_PAR" push -q origin main >/dev/null 2>&1
printf 'main-only\n' >"$REPO_PAR/main-only.env"

ROOT_PAR="$TEST_TMPDIR/root-parity"
mkdir -p "$ROOT_PAR/nested-parent"

WT_REMOTE_KEEP="$ROOT_PAR/nested-parent/wt-remote-not-gone"
git -C "$REPO_PAR" worktree add -q -b feat/remote-still-there "$WT_REMOTE_KEEP" origin/main >/dev/null 2>&1
commit_at "$WT_REMOTE_KEEP" r1.txt r1 r1 "$AGE_OLD"
git -C "$WT_REMOTE_KEEP" push -q -u origin feat/remote-still-there >/dev/null 2>&1
git -C "$REPO_PAR" merge -q --ff-only feat/remote-still-there >/dev/null 2>&1
git -C "$REPO_PAR" push -q origin main >/dev/null 2>&1
age_all_files "$WT_REMOTE_KEEP" "$AGE_OLD"
set_reflog_ts "$WT_REMOTE_KEEP" "$AGE_OLD"

WT_DET_REC="$ROOT_PAR/wt-det-recent"
git -C "$REPO_PAR" worktree add -q --detach "$WT_DET_REC" origin/main >/dev/null 2>&1
age_all_files "$WT_DET_REC" "$AGE_RECENT"
set_reflog_ts "$WT_DET_REC" "$AGE_RECENT"

WT_DET_OLD="$ROOT_PAR/wt-det-old"
git -C "$REPO_PAR" worktree add -q --detach "$WT_DET_OLD" origin/main >/dev/null 2>&1
commit_at "$WT_DET_OLD" det.txt det det "$AGE_OLD"
printf 'dirty detached\n' >"$WT_DET_OLD/unsaved.txt"
age_all_files "$WT_DET_OLD" "$AGE_OLD"
set_reflog_ts "$WT_DET_OLD" "$AGE_OLD"
DET_OLD_HEAD="$(git -C "$WT_DET_OLD" rev-parse HEAD)"

WT_DIRTY_REC="$ROOT_PAR/wt-dirty-recent"
git -C "$REPO_PAR" worktree add -q --no-track -b feat/dirty-rec "$WT_DIRTY_REC" origin/main >/dev/null 2>&1
printf 'wip\n' >"$WT_DIRTY_REC/wip.txt"
age_all_files "$WT_DIRTY_REC" "$AGE_RECENT"
set_reflog_ts "$WT_DIRTY_REC" "$AGE_RECENT"

WT_DIRTY_OLD="$ROOT_PAR/wt-dirty-old"
git -C "$REPO_PAR" worktree add -q --no-track -b feat/dirty-old "$WT_DIRTY_OLD" origin/main >/dev/null 2>&1
commit_at "$WT_DIRTY_OLD" unp.txt unp unp "$AGE_OLD"
printf 'old wip\n' >"$WT_DIRTY_OLD/old-wip.txt"
age_all_files "$WT_DIRTY_OLD" "$AGE_OLD"
set_reflog_ts "$WT_DIRTY_OLD" "$AGE_OLD"
DIRTY_OLD_HEAD="$(git -C "$WT_DIRTY_OLD" rev-parse HEAD)"

WT_HELD_10D="$ROOT_PAR/wt-held-10d"
git -C "$REPO_PAR" worktree add -q --no-track -b feat/held-10d "$WT_HELD_10D" origin/main >/dev/null 2>&1
mkdir -p "$WT_HELD_10D/.work"
printf 'plan\n' >"$WT_HELD_10D/.work/PLAN.md"
touch -d "@$AGE_OLD" "$WT_HELD_10D/.git"

reap_env "$NOW_BASE" --root "$ROOT_PAR" --dry-run >/dev/null 2>&1
REAP_PAR_RUN="$(latest_run)"
MAN_PAR="$TEST_TMPDIR/parity-manifest.jsonl"
clean_env "$NOW_BASE" --root "$ROOT_PAR" --dry-run --no-log --no-pr-proof --manifest "$MAN_PAR" >/dev/null 2>&1

for name in wt-remote-not-gone wt-det-recent wt-det-old wt-dirty-recent wt-dirty-old wt-held-10d; do
  r_v="$(jq -rs --arg n "$name" '.[] | select(.type=="worktree" and (.path|endswith("/"+$n))) | "\(.verdict) \(.reason)"' "$REAP_PAR_RUN")"
  c_v="$(jq -rs --arg n "$name" '.[] | select(.type=="manifest" and (.path|endswith("/"+$n))) | "\(.verdict) \(.reason)"' "$MAN_PAR")"
  assert_eq "parity ($name): reap and cleanup return identical verdict and reason" "$r_v" "$c_v"
done

assert_eq "rubric: clean landed worktree with remote-not-gone and ABSENT-only carried file is removable" \
  "remove landed" "$(jq -rs '.[] | select(.path|endswith("/wt-remote-not-gone")) | "\(.verdict) \(.reason)"' "$MAN_PAR")"
assert_eq "rubric: detached worktree under 14d is kept" \
  "keep detached" "$(jq -rs '.[] | select(.path|endswith("/wt-det-recent")) | "\(.verdict) \(.reason)"' "$MAN_PAR")"
assert_eq "rubric: dirty detached worktree >=14d is remove aged-force" \
  "remove aged-force" "$(jq -rs '.[] | select(.path|endswith("/wt-det-old")) | "\(.verdict) \(.reason)"' "$MAN_PAR")"
assert_eq "rubric: dirty worktree under 14d is kept" \
  "keep dirty" "$(jq -rs '.[] | select(.path|endswith("/wt-dirty-recent")) | "\(.verdict) \(.reason)"' "$MAN_PAR")"
assert_eq "rubric: dirty unlanded worktree >=14d is remove aged-force" \
  "remove aged-force" "$(jq -rs '.[] | select(.path|endswith("/wt-dirty-old")) | "\(.verdict) \(.reason)"' "$MAN_PAR")"
assert_eq "manifest: logs uncommitted and unpushed counts before removal" "1 1" \
  "$(jq -rs '.[] | select(.path|endswith("/wt-dirty-old")) | "\(.uncommitted) \(.unpushed)"' "$MAN_PAR")"

FUTURE_10D=$((NOW_BASE + 10 * 86400))
MAN_S7="$TEST_TMPDIR/man-s7.jsonl"
CLAUDE_PLUGIN_OPTION_WORKTREE_STALE_DAYS=7 clean_env "$FUTURE_10D" --root "$ROOT_PAR" --dry-run --no-log --no-pr-proof --manifest "$MAN_S7" >/dev/null 2>&1
assert_eq "cleanup settings: unset worktree_held_release_days follows worktree_stale_days=7" \
  "remove aged" "$(jq -rs '.[] | select(.path|endswith("/wt-held-10d")) | "\(.verdict) \(.reason)"' "$MAN_S7")"
MAN_EX30="$TEST_TMPDIR/man-ex30.jsonl"
CLAUDE_PLUGIN_OPTION_WORKTREE_STALE_DAYS=7 CLAUDE_PLUGIN_OPTION_WORKTREE_HELD_RELEASE_DAYS=30 \
  clean_env "$FUTURE_10D" --root "$ROOT_PAR" --dry-run --no-log --no-pr-proof --manifest "$MAN_EX30" >/dev/null 2>&1
assert_eq "cleanup settings: explicit worktree_held_release_days=30 wins over worktree_stale_days=7" \
  "review held-files" "$(jq -rs '.[] | select(.path|endswith("/wt-held-10d")) | "\(.verdict) \(.reason)"' "$MAN_EX30")"

mkdir -p "$ROOT_PAR/readonly-husk/ro-sub"
printf 'sealed\n' >"$ROOT_PAR/readonly-husk/ro-sub/data.txt"
age_all_files "$ROOT_PAR/readonly-husk" "$AGE_OLD"
chmod 555 "$ROOT_PAR/readonly-husk/ro-sub" "$ROOT_PAR/readonly-husk"
printf 'scratch\n' >"$ROOT_PAR/old-scratch.txt"
touch -d "@$AGE_OLD" "$ROOT_PAR/old-scratch.txt"
mkdir -p "$ROOT_PAR/.npm-seed"
printf 'cache\n' >"$ROOT_PAR/.npm-seed/keep"

WT_DEAD="$ROOT_PAR/wt-dead-locked"
git -C "$REPO_PAR" worktree add -q --no-track -b feat/dead-locked "$WT_DEAD" origin/main >/dev/null 2>&1
LOCK_R="$(HOSTNAME="$HOST_NAME" bash -c 'source "$1"; worktree_lock_reason worktree-create.sh dead-sess' _ "$SCRIPT_DIR/lib/worktree-facts.sh" | sed 's/since [^;]*/since 2020-01-01T00:00:00Z/')"
git -C "$REPO_PAR" worktree lock --reason "$LOCK_R" "$WT_DEAD"
rm -rf -- "$WT_DEAD"

git -C "$REPO_PAR" checkout -q -b feat/orphan-old origin/main
commit_at "$REPO_PAR" o1.txt o1 o1 "$AGE_OLD"
ORPHAN_OLD_SHA="$(git -C "$REPO_PAR" rev-parse HEAD)"
set_branch_reflog_ts "$REPO_PAR" feat/orphan-old "$AGE_OLD"
git -C "$REPO_PAR" checkout -q -b feat/orphan-recent origin/main
commit_at "$REPO_PAR" o2.txt o2 o2 "$AGE_RECENT"
git -C "$REPO_PAR" checkout -q main

MAN_LIVE="$TEST_TMPDIR/live-manifest.jsonl"
LIVE_OUT="$(clean_env "$NOW_BASE" --root "$ROOT_PAR" --no-log --no-pr-proof --manifest "$MAN_LIVE" 2>&1)"
assert_exit "live cleanup exits 0" 0 "$?"
assert_dir_absent "live cleanup removed remote-not-gone worktree" "$WT_REMOTE_KEEP"
assert_dir_absent "live cleanup removed empty parent folder under root" "$ROOT_PAR/nested-parent"
assert_dir_exists "live cleanup kept configured root directory itself" "$ROOT_PAR"
assert_dir_absent "live cleanup removed aged dirty detached worktree" "$WT_DET_OLD"
assert_dir_absent "live cleanup removed aged dirty unlanded worktree" "$WT_DIRTY_OLD"
assert_dir_exists "live cleanup kept recent detached worktree" "$WT_DET_REC"
assert_dir_exists "live cleanup kept recent dirty worktree" "$WT_DIRTY_REC"
assert_dir_absent "live cleanup removed read-only unregistered folder after chmod u+w" "$ROOT_PAR/readonly-husk"
assert_file_absent "live cleanup removed aged loose scratch file under root" "$ROOT_PAR/old-scratch.txt"
UNREG_DIR_ARCH="$(find "$XDG_STATE_HOME/worktree-reap/reaped/unregistered" -name '*readonly-husk-*.tar.gz' 2>/dev/null | head -n 1)"
assert_eq "unregistered folder archive: preserves ro-sub/data.txt before removal" "sealed" \
  "$(tar -xOzf "$UNREG_DIR_ARCH" ro-sub/data.txt 2>/dev/null || true)"
assert_contains "unregistered folder archive: includes MANIFEST.txt with kind dir" \
  "$(tar -xOzf "$UNREG_DIR_ARCH" MANIFEST.txt 2>/dev/null || true)" $'kind\tdir'
UNREG_FILE_ARCH="$(find "$XDG_STATE_HOME/worktree-reap/reaped/unregistered" -name '*old-scratch.txt-*.tar.gz' 2>/dev/null | head -n 1)"
assert_eq "unregistered file archive: preserves old-scratch.txt before removal" "scratch" \
  "$(tar -xOzf "$UNREG_FILE_ARCH" old-scratch.txt 2>/dev/null || true)"
assert_contains "unregistered file archive: includes MANIFEST.txt with kind file" \
  "$(tar -xOzf "$UNREG_FILE_ARCH" MANIFEST.txt 2>/dev/null || true)" $'kind\tfile'
assert_dir_exists "live cleanup preserved .npm-seed shared cache" "$ROOT_PAR/.npm-seed"
assert_not_contains "live cleanup unlocked and pruned dead locked registration" \
  "$(git -C "$REPO_PAR" worktree list --porcelain)" "wt-dead-locked"
assert_eq "live cleanup deleted aged orphaned local branch" "" \
  "$(git -C "$REPO_PAR" rev-parse -q --verify refs/heads/feat/orphan-old 2>/dev/null || true)"
assert_contains "live cleanup logged commit SHA of deleted aged local branch" "$LIVE_OUT" "$ORPHAN_OLD_SHA"
assert_eq "live cleanup kept recent orphaned local branch" "refs/heads/feat/orphan-recent" \
  "$(git -C "$REPO_PAR" rev-parse -q --verify --symbolic-full-name refs/heads/feat/orphan-recent 2>/dev/null || true)"
assert_contains "live cleanup wrote recovery ref for removed aged detached worktree" \
  "$(git -C "$REPO_PAR" for-each-ref --format='%(refname) %(objectname)' refs/reaped/)" "$DET_OLD_HEAD"
assert_contains "live cleanup wrote recovery ref for removed aged dirty worktree" \
  "$(git -C "$REPO_PAR" for-each-ref --format='%(refname) %(objectname)' refs/reaped/)" "$DIRTY_OLD_HEAD"
assert_contains "live cleanup summary reports manifest uncommitted and unpushed counts" "$LIVE_OUT" "(2 uncommitted, 2 unpushed)"

IFS=$'\t' read -r REPO_PR _ORG_PR <<<"$(mkrepo_with_origin)"
ROOT_PR="$TEST_TMPDIR/root-open-pr"
mkdir -p "$ROOT_PR"
WT_OPEN_PR="$ROOT_PR/wt-open-pr"
git -C "$REPO_PR" worktree add -q -b feat/has-open-pr "$WT_OPEN_PR" origin/main >/dev/null 2>&1
commit_at "$WT_OPEN_PR" p.txt p p "$AGE_OLD"
git -C "$WT_OPEN_PR" push -q -u origin feat/has-open-pr >/dev/null 2>&1
age_all_files "$WT_OPEN_PR" "$AGE_OLD"
set_reflog_ts "$WT_OPEN_PR" "$AGE_OLD"
GH_STUB="$TEST_TMPDIR/gh-open-pr"
mkdir -p "$GH_STUB"
cat >"$GH_STUB/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == pr && "$2" == list ]]; then
  printf 'feat/has-open-pr\n'
  exit 0
fi
exit 1
EOF
chmod +x "$GH_STUB/gh"
MAN_PR="$TEST_TMPDIR/man-pr.jsonl"
PATH="$GH_STUB:$PATH" clean_env "$NOW_BASE" --root "$ROOT_PR" --no-log --manifest "$MAN_PR" >/dev/null 2>&1
assert_dir_exists "open PR: worktree with open PR is kept" "$WT_OPEN_PR"
assert_eq "open PR: verdict is keep open-pr" "keep open-pr" \
  "$(jq -rs '.[] | select(.path|endswith("/wt-open-pr")) | "\(.verdict) \(.reason)"' "$MAN_PR")"

IFS=$'\t' read -r REPO_OUT _ORG_OUT <<<"$(mkrepo_with_origin)"
ROOT_EMPTY="$TEST_TMPDIR/root-empty-for-outside"
OUTSIDE_AGY="$TEST_TMPDIR/outside-agy-worktrees/conv-999"
mkdir -p "$ROOT_EMPTY" "$OUTSIDE_AGY"
WT_OUTSIDE="$OUTSIDE_AGY/wt-outside-agy"
git -C "$REPO_OUT" worktree add -q --no-track -b feat/outside "$WT_OUTSIDE" origin/main >/dev/null 2>&1
age_all_files "$WT_OUTSIDE" "$AGE_OLD"
set_reflog_ts "$WT_OUTSIDE" "$AGE_OLD"

NESTED_REPO="$REPO_OUT/.work/probe-nested/repo"
NESTED_WT="$REPO_OUT/.work/probe-nested/wt-nested"
mkdir -p "$NESTED_REPO"
git -C "$NESTED_REPO" init -q -b main >/dev/null 2>&1
git -C "$NESTED_REPO" config user.email t@t.t
git -C "$NESTED_REPO" config user.name t
git -C "$NESTED_REPO" config commit.gpgsign false
commit_at "$NESTED_REPO" n.txt n n "$AGE_OLD"
git -C "$NESTED_REPO" worktree add -q --detach "$NESTED_WT" HEAD >/dev/null 2>&1
age_all_files "$NESTED_WT" "$AGE_OLD"
set_reflog_ts "$NESTED_WT" "$AGE_OLD"

clean_env "$NOW_BASE" --root "$ROOT_EMPTY" --extra-scan-root "$TEST_TMPDIR/outside-agy-worktrees" --no-log --no-pr-proof >/dev/null 2>&1
assert_exit "outside-root discovery run exits 0" 0 "$?"
assert_dir_absent "outside-root: worktree under antigravity worktrees dir is discovered and removed" "$WT_OUTSIDE"
assert_dir_absent "outside-root: nested .work/ repo worktree is discovered and removed" "$NESTED_WT"

CTRL_OUT="$(WORKTREE_CLEANUP_SIMULATE_CONTROL_MISS=1 clean_env "$NOW_BASE" --root "$ROOT_EMPTY" --no-log --no-pr-proof 2>&1)"
assert_exit "discovery control: missed planted registration fails with exit 1" 1 "$?"
assert_contains "discovery control: reports planted registration failure" "$CTRL_OUT" "planted worktree registration was not found"

LOCK_FILE="$XDG_STATE_HOME/worktree-reap/reap.log.lock"
mkdir -p "$(dirname "$LOCK_FILE")"
IFS=$'\t' read -r REPO_LK _ORG_LK <<<"$(mkrepo_with_origin)"
ROOT_LK="$TEST_TMPDIR/root-lock"
mkdir -p "$ROOT_LK"
WT_LK="$ROOT_LK/wt-lock-test"
git -C "$REPO_LK" worktree add -q --no-track -b feat/lock-test "$WT_LK" origin/main >/dev/null 2>&1
age_all_files "$WT_LK" "$AGE_OLD"
set_reflog_ts "$WT_LK" "$AGE_OLD"
LOCK_OUT="$(
  exec 8>>"$LOCK_FILE"
  lock_fd8 || exit 9
  clean_env "$NOW_BASE" --root "$ROOT_LK" --no-log --no-pr-proof 2>&1
)"
assert_exit "shared host lock: cleanup exits 0 when reap lock is held" 0 "$?"
assert_contains "shared host lock: reports another cleanup or reap holds the lock" "$LOCK_OUT" "holds $LOCK_FILE"
assert_dir_exists "shared host lock: locked run touches nothing" "$WT_LK"

CFG_PLUG="$TEST_TMPDIR/cfg-plug"
mkdir -p "$CFG_PLUG/projects" "$CFG_PLUG/sessions" "$CFG_PLUG/plugins"
ROOT_PLUG="$TEST_TMPDIR/root-plug"
mkdir -p "$ROOT_PLUG"
cat >"$CFG_PLUG/plugins/installed_plugins.json" <<EOF
{"plugins":{"only-project@m":[{"scope":"project","projectPath":"$ROOT_PLUG/missing-wt","installPath":"/tmp/p"}]}}
EOF
PLUG_OUT="$(
  CLAUDE_CONFIG_DIR="$CFG_PLUG" \
    WORKTREE_IN_USE_CLAUDE_DIR="$CFG_PLUG" \
    WORKTREE_IN_USE_CODEX_DIR="$EMPTY_CODEX" \
    WORKTREE_IN_USE_ANTIGRAVITY_DIR="$EMPTY_AGY" \
    WORKTREE_CLEANUP_WINDOWS_WSL_CHECK="not checked (running WSL distributions: Ubuntu)" \
    HOSTNAME="$HOST_NAME" \
    WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
    WORKTREE_REAP_NOW="$NOW_BASE" \
    bash "$CLEANUP" --root "$ROOT_PLUG" --no-log --no-pr-proof 2>&1
)"
assert_exit "plugin verify: surviving missing-path record fails with exit 1" 1 "$?"
assert_contains "plugin verify: names surviving missing-path record" "$PLUG_OUT" "missing-wt"
assert_contains "windows WSL report: states whether WSL side was checked" "$PLUG_OUT" "wsl: not checked (running WSL distributions: Ubuntu)"

IFS=$'\t' read -r REPO_TRACKED _ORG_TRACKED <<<"$(mkrepo_with_origin)"
ROOT_TRACKED="$TEST_TMPDIR/root-tracked"
mkdir -p "$ROOT_TRACKED"
WT_TRACKED="$ROOT_TRACKED/wt-tracked-dirty"
git -C "$REPO_TRACKED" worktree add -q --no-track -b feat/tracked-dirty "$WT_TRACKED" origin/main >/dev/null 2>&1
printf 'staged-line\n' >>"$WT_TRACKED/README.md"
git -C "$WT_TRACKED" add README.md
printf 'unstaged-line\n' >>"$WT_TRACKED/README.md"
age_all_files "$WT_TRACKED" "$AGE_OLD"
set_reflog_ts "$WT_TRACKED" "$AGE_OLD"
clean_env "$NOW_BASE" --root "$ROOT_TRACKED" --no-log --no-pr-proof >/dev/null 2>&1
assert_exit "tracked dirty recovery: aged dirty worktree cleanup exits 0" 0 "$?"
assert_dir_absent "tracked dirty recovery: aged dirty worktree removed" "$WT_TRACKED"
TRK_ARCH="$(find "$XDG_STATE_HOME/worktree-reap/reaped" "$REPO_TRACKED/.work/reaped" -name '*feat-tracked-dirty*.tar.gz' 2>/dev/null | head -n 1)"
assert_contains "tracked dirty recovery: archive contains INDEX.patch" "$(tar -tzf "$TRK_ARCH" 2>/dev/null)" "INDEX.patch"
assert_contains "tracked dirty recovery: archive contains TRACKED.patch" "$(tar -tzf "$TRK_ARCH" 2>/dev/null)" "TRACKED.patch"
assert_contains "tracked dirty recovery: INDEX.patch preserves staged edit" "$(tar -xOzf "$TRK_ARCH" INDEX.patch 2>/dev/null)" "+staged-line"
assert_contains "tracked dirty recovery: TRACKED.patch preserves unstaged edit" "$(tar -xOzf "$TRK_ARCH" TRACKED.patch 2>/dev/null)" "+unstaged-line"

CORRUPT_CODEX="$TEST_TMPDIR/corrupt-codex"
mkdir -p "$CORRUPT_CODEX"
printf 'not a sqlite database\n' >"$CORRUPT_CODEX/state_5.sqlite"
ROOT_SQL="$TEST_TMPDIR/root-sql"
mkdir -p "$ROOT_SQL"
IFS=$'\t' read -r REPO_SQL _ORG_SQL <<<"$(mkrepo_with_origin)"
WT_SQL="$ROOT_SQL/wt-sql"
git -C "$REPO_SQL" worktree add -q --no-track -b feat/sql "$WT_SQL" origin/main >/dev/null 2>&1
age_all_files "$WT_SQL" "$AGE_OLD"
set_reflog_ts "$WT_SQL" "$AGE_OLD"
SQL_OUT="$(
  CLAUDE_CONFIG_DIR="$CFG" \
    WORKTREE_IN_USE_CLAUDE_DIR="$CFG" \
    WORKTREE_IN_USE_CODEX_DIR="$CORRUPT_CODEX" \
    WORKTREE_IN_USE_ANTIGRAVITY_DIR="$EMPTY_AGY" \
    HOSTNAME="$HOST_NAME" \
    WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
    WORKTREE_REAP_NOW="$NOW_BASE" \
    bash "$CLEANUP" --root "$ROOT_SQL" --no-log --no-pr-proof 2>&1
)"
assert_exit "corrupt sqlite: codex db error refuses deletion with exit 3" 3 "$?"
assert_contains "corrupt sqlite: refusal names codex source" "$SQL_OUT" "codex"
assert_dir_exists "corrupt sqlite: worktree survives corrupt codex db" "$WT_SQL"

IFS=$'\t' read -r REPO_ORPH_PR _ORG_ORPH_PR <<<"$(mkrepo_with_origin)"
git -C "$REPO_ORPH_PR" checkout -qb feat/orphan-open-pr origin/main >/dev/null 2>&1
commit_at "$REPO_ORPH_PR" o.txt o "orphan pr commit" "$AGE_OLD"
set_branch_reflog_ts "$REPO_ORPH_PR" feat/orphan-open-pr "$AGE_OLD"
git -C "$REPO_ORPH_PR" push -q -u origin feat/orphan-open-pr >/dev/null 2>&1
git -C "$REPO_ORPH_PR" checkout -q main >/dev/null 2>&1
git -C "$REPO_ORPH_PR" checkout -qb feat/orphan-unlanded origin/main >/dev/null 2>&1
commit_at "$REPO_ORPH_PR" u.txt u "orphan unlanded commit" "$AGE_OLD"
UNLANDED_TIP="$(git -C "$REPO_ORPH_PR" rev-parse HEAD)"
set_branch_reflog_ts "$REPO_ORPH_PR" feat/orphan-unlanded "$AGE_OLD"
git -C "$REPO_ORPH_PR" checkout -q main >/dev/null 2>&1
GH_ORPH_STUB="$TEST_TMPDIR/gh-orphan-pr"
mkdir -p "$GH_ORPH_STUB"
cat >"$GH_ORPH_STUB/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == pr && "$2" == list ]]; then
  printf 'feat/orphan-open-pr\n'
  exit 0
fi
exit 1
EOF
chmod +x "$GH_ORPH_STUB/gh"
PATH="$GH_ORPH_STUB:$PATH" clean_env "$NOW_BASE" --repo-dir "$REPO_ORPH_PR" --no-log >/dev/null 2>&1
assert_exit "orphan branch open PR: cleanup exits 0" 0 "$?"
assert_contains "orphan branch open PR: aged branch with open PR is kept even with zero linked worktrees" \
  "$(git -C "$REPO_ORPH_PR" branch --list feat/orphan-open-pr)" "feat/orphan-open-pr"
assert_eq "orphan branch unlanded: deleted after recovery ref" "" \
  "$(git -C "$REPO_ORPH_PR" branch --list feat/orphan-unlanded)"
assert_contains "orphan branch unlanded: recovery ref preserves unlanded tip" \
  "$(git -C "$REPO_ORPH_PR" for-each-ref --format='%(objectname)' refs/reaped/)" "$UNLANDED_TIP"

ROOT_STANDALONE="$TEST_TMPDIR/root-standalone"
mkdir -p "$ROOT_STANDALONE/standalone-clone"
git -C "$ROOT_STANDALONE/standalone-clone" init -q -b main >/dev/null 2>&1
git -C "$ROOT_STANDALONE/standalone-clone" config user.email t@t.t
git -C "$ROOT_STANDALONE/standalone-clone" config user.name t
git -C "$ROOT_STANDALONE/standalone-clone" config commit.gpgsign false
commit_at "$ROOT_STANDALONE/standalone-clone" s.txt s s "$AGE_OLD"
age_all_files "$ROOT_STANDALONE/standalone-clone" "$AGE_OLD"
clean_env "$NOW_BASE" --root "$ROOT_STANDALONE" --no-log --no-pr-proof >/dev/null 2>&1
assert_dir_exists "unregistered cleanup: standalone git repository under root is never deleted" "$ROOT_STANDALONE/standalone-clone"

mkdir -p "$ROOT_STANDALONE/.bare"
git -C "$ROOT_STANDALONE/.bare" init --bare -q >/dev/null 2>&1
age_all_files "$ROOT_STANDALONE/.bare" "$AGE_OLD"
clean_env "$NOW_BASE" --root "$ROOT_STANDALONE" --no-log --no-pr-proof >/dev/null 2>&1
clean_env "$NOW_BASE" --root "$ROOT_STANDALONE" --no-log --no-pr-proof >/dev/null 2>&1
assert_dir_exists "unregistered cleanup: bare repository hub under root is never deleted" "$ROOT_STANDALONE/.bare"
assert_eq "unregistered cleanup: bare repository remains a valid git repo after repeated runs" "true" \
  "$(git -C "$ROOT_STANDALONE/.bare" rev-parse --is-bare-repository 2>/dev/null)"

IFS=$'\t' read -r REPO_PR_UNK _ORG_PR_UNK <<<"$(mkrepo_with_origin)"
ROOT_PR_UNK="$TEST_TMPDIR/root-pr-unk"
mkdir -p "$ROOT_PR_UNK"
WT_PR_UNK="$ROOT_PR_UNK/wt-unmerged-remote"
git -C "$REPO_PR_UNK" worktree add -q -b feat/unmerged-remote "$WT_PR_UNK" origin/main >/dev/null 2>&1
commit_at "$WT_PR_UNK" p.txt p "unmerged pushed" "$AGE_RECENT"
git -C "$WT_PR_UNK" push -q -u origin feat/unmerged-remote >/dev/null 2>&1
age_all_files "$WT_PR_UNK" "$AGE_RECENT"
set_reflog_ts "$WT_PR_UNK" "$AGE_RECENT"
MAN_PR_UNK="$TEST_TMPDIR/man-pr-unk.jsonl"
clean_env "$NOW_BASE" --root "$ROOT_PR_UNK" --no-log --no-pr-proof --manifest "$MAN_PR_UNK" >/dev/null 2>&1
assert_dir_exists "open-pr-unknown: unmerged remote worktree is kept when PR check is skipped" "$WT_PR_UNK"
assert_eq "open-pr-unknown: verdict is keep open-pr-unknown" "keep open-pr-unknown" \
  "$(jq -rs '.[] | select(.path|endswith("/wt-unmerged-remote")) | "\(.verdict) \(.reason)"' "$MAN_PR_UNK")"

mkdir -p "$ROOT_STANDALONE/group/nested-clone"
git -C "$ROOT_STANDALONE/group/nested-clone" init -q -b main >/dev/null 2>&1
git -C "$ROOT_STANDALONE/group/nested-clone" config user.email t@t.t
git -C "$ROOT_STANDALONE/group/nested-clone" config user.name t
git -C "$ROOT_STANDALONE/group/nested-clone" config commit.gpgsign false
commit_at "$ROOT_STANDALONE/group/nested-clone" n.txt n n "$AGE_OLD"
age_all_files "$ROOT_STANDALONE/group" "$AGE_OLD"
clean_env "$NOW_BASE" --root "$ROOT_STANDALONE" --no-log --no-pr-proof >/dev/null 2>&1
assert_dir_exists "unregistered cleanup: nested standalone git repo inside group folder is never deleted" "$ROOT_STANDALONE/group/nested-clone"

BARE_HUB="$TEST_TMPDIR/bare-hub.git"
git init --bare -q -b main "$BARE_HUB" >/dev/null 2>&1
SEED_BARE="$TEST_TMPDIR/seed-bare"
git clone -q "$BARE_HUB" "$SEED_BARE" >/dev/null 2>&1
git -C "$SEED_BARE" config user.email t@t.t
git -C "$SEED_BARE" config user.name t
git -C "$SEED_BARE" config commit.gpgsign false
commit_at "$SEED_BARE" init.txt init init "$AGE_OLD"
git -C "$SEED_BARE" push -q origin main >/dev/null 2>&1
ROOT_BARE_WT="$TEST_TMPDIR/root-bare-wt"
mkdir -p "$ROOT_BARE_WT"
WT_BARE_LIVE="$ROOT_BARE_WT/wt-bare-recent"
git -C "$BARE_HUB" worktree add -q -b feat/bare-recent "$WT_BARE_LIVE" main >/dev/null 2>&1
printf 'uncommitted\n' >"$WT_BARE_LIVE/wip.txt"
age_all_files "$WT_BARE_LIVE" "$AGE_RECENT"
set_reflog_ts "$WT_BARE_LIVE" "$AGE_RECENT"
clean_env "$NOW_BASE" --root "$ROOT_BARE_WT" --no-log --no-pr-proof >/dev/null 2>&1
assert_dir_exists "bare-repo discovery: recent dirty worktree of bare repo is discovered and kept" "$WT_BARE_LIVE"
WT_BARE_UNREG="$ROOT_STANDALONE/wt-live-gitfile"
git -C "$BARE_HUB" worktree add -q -b feat/bare-aged-removed "$WT_BARE_UNREG" main >/dev/null 2>&1
printf 'precious\n' >"$WT_BARE_UNREG/precious.txt"
age_all_files "$WT_BARE_UNREG" "$AGE_OLD"
set_reflog_ts "$WT_BARE_UNREG" "$AGE_OLD"
MAN_BARE="$TEST_TMPDIR/man-bare.jsonl"
clean_env "$NOW_BASE" --root "$ROOT_STANDALONE" --no-log --no-pr-proof --manifest "$MAN_BARE" >/dev/null 2>&1
assert_eq "bare-repo discovery: aged dirty worktree of bare repo gets remove aged-force verdict" "remove aged-force" \
  "$(jq -rs '.[] | select(.path|endswith("/wt-live-gitfile")) | "\(.verdict) \(.reason)"' "$MAN_BARE")"
assert_dir_absent "bare-repo discovery: aged dirty worktree of bare repo is removed after archive" "$WT_BARE_UNREG"
assert_contains "bare-repo discovery: bare repo worktree wrote recovery ref before aged removal" \
  "$(git -C "$BARE_HUB" for-each-ref --format='%(refname)' refs/reaped/)" "feat/bare-aged-removed"
BARE_ARCH="$(find "$XDG_STATE_HOME/worktree-reap/reaped" "$BARE_HUB/.work/reaped" -name '*feat-bare-aged-removed*.tar.gz' 2>/dev/null | head -n 1)"
assert_eq "bare-repo discovery: recovery archive file exists and holds precious.txt" "precious" \
  "$(tar -xOzf "$BARE_ARCH" precious.txt 2>/dev/null)"

AGY_NESTED="$TEST_TMPDIR/agy-nested"
mkdir -p "$AGY_NESTED/conversations" "$AGY_NESTED/worktrees/conv-nested-1"
touch -d "@$((NOW_BASE - 300))" "$AGY_NESTED/conversations/conv-nested-1.pb"
IFS=$'\t' read -r REPO_AGY_N _ORG_AGY_N <<<"$(mkrepo_with_origin)"
WT_AGY_N="$AGY_NESTED/worktrees/conv-nested-1/repo-a"
git -C "$REPO_AGY_N" worktree add -q --no-track -b feat/agy-nested "$WT_AGY_N" origin/main >/dev/null 2>&1
age_all_files "$WT_AGY_N" "$AGE_OLD"
set_reflog_ts "$WT_AGY_N" "$AGE_OLD"
CLAUDE_CONFIG_DIR="$CFG" \
  WORKTREE_IN_USE_CLAUDE_DIR="$CFG" \
  WORKTREE_IN_USE_CODEX_DIR="$EMPTY_CODEX" \
  WORKTREE_IN_USE_ANTIGRAVITY_DIR="$AGY_NESTED" \
  HOSTNAME="$HOST_NAME" \
  WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
  WORKTREE_REAP_NOW="$NOW_BASE" \
  bash "$CLEANUP" --root "$TEST_TMPDIR/root-empty-for-outside" --extra-scan-root "$AGY_NESTED/worktrees" --no-log --no-pr-proof >/dev/null 2>&1
assert_dir_exists "antigravity nested: active conversation protects nested worktrees/<cid>/<repo>" "$WT_AGY_N"

IFS=$'\t' read -r REPO_RACE _ORG_RACE <<<"$(mkrepo_with_origin)"
ROOT_RACE="$TEST_TMPDIR/root-race"
mkdir -p "$ROOT_RACE"
WT_RACE="$ROOT_RACE/wt-race-lock"
git -C "$REPO_RACE" worktree add -q --no-track -b feat/race-lock "$WT_RACE" origin/main >/dev/null 2>&1
age_all_files "$WT_RACE" "$AGE_OLD"
set_reflog_ts "$WT_RACE" "$AGE_OLD"
WT_RACE_GD="$(git -C "$WT_RACE" rev-parse --absolute-git-dir)"
touch "$WT_RACE_GD/index.lock"
clean_env "$NOW_BASE" --root "$ROOT_RACE" --no-log --no-pr-proof >/dev/null 2>&1
rm -f "$WT_RACE_GD/index.lock"
assert_dir_exists "live removal guard: worktree with index.lock is kept" "$WT_RACE"

WT_REBASE="$ROOT_RACE/wt-aged-rebase-autostash"
git -C "$REPO_RACE" worktree add -q --detach "$WT_REBASE" origin/main >/dev/null 2>&1
age_all_files "$WT_REBASE" "$AGE_OLD"
set_reflog_ts "$WT_REBASE" "$AGE_OLD"
WT_REBASE_GD="$(git -C "$WT_REBASE" rev-parse --absolute-git-dir)"
mkdir -p "$WT_REBASE_GD/rebase-merge"
printf 'autostash-oid\n' >"$WT_REBASE_GD/rebase-merge/autostash"
touch -d "@$AGE_OLD" "$WT_REBASE_GD/rebase-merge/autostash" "$WT_REBASE_GD/rebase-merge"
clean_env "$NOW_BASE" --root "$ROOT_RACE" --no-log --no-pr-proof >/dev/null 2>&1
assert_dir_exists "in-progress rebase: aged detached worktree with rebase-merge/autostash is kept" "$WT_REBASE"
rm -rf "$WT_REBASE_GD/rebase-merge"

WT_SUBMOD="$ROOT_RACE/wt-aged-submodule"
git -C "$REPO_RACE" worktree add -q -b feat/aged-submod "$WT_SUBMOD" origin/main >/dev/null 2>&1
age_all_files "$WT_SUBMOD" "$AGE_OLD"
set_reflog_ts "$WT_SUBMOD" "$AGE_OLD"
WT_SUBMOD_GD="$(git -C "$WT_SUBMOD" rev-parse --absolute-git-dir)"
mkdir -p "$WT_SUBMOD_GD/modules/sub"
clean_env "$NOW_BASE" --root "$ROOT_RACE" --no-log --no-pr-proof >/dev/null 2>&1
assert_dir_exists "initialized submodule: aged worktree with gitdir/modules entries is kept" "$WT_SUBMOD"
rm -rf "$WT_SUBMOD_GD/modules"

WT_SUBMOD_GM="$ROOT_RACE/wt-aged-gitmodules"
git -C "$REPO_RACE" worktree add -q -b feat/aged-gitmodules "$WT_SUBMOD_GM" origin/main >/dev/null 2>&1
printf '[submodule "sub"]\n\tpath = sub\n\turl = https://example.invalid/sub.git\n' >"$WT_SUBMOD_GM/.gitmodules"
mkdir -p "$WT_SUBMOD_GM/sub/.git"
age_all_files "$WT_SUBMOD_GM" "$AGE_OLD"
set_reflog_ts "$WT_SUBMOD_GM" "$AGE_OLD"
clean_env "$NOW_BASE" --root "$ROOT_RACE" --no-log --no-pr-proof >/dev/null 2>&1
assert_dir_exists "initialized submodule (.gitmodules): aged worktree with populated submodule path is kept" "$WT_SUBMOD_GM"
rm -rf "$WT_SUBMOD_GM/sub" "$WT_SUBMOD_GM/.gitmodules"

IFS=$'\t' read -r REPO_VICTIM _ORG_VICTIM <<<"$(mkrepo_with_origin)"
ROOT_VICTIM_OUTSIDE="$TEST_TMPDIR/root-victim-outside"
mkdir -p "$ROOT_VICTIM_OUTSIDE"
WT_VICTIM="$ROOT_VICTIM_OUTSIDE/wt-victim-aged"
git -C "$REPO_VICTIM" worktree add -q -b feat/victim-aged "$WT_VICTIM" origin/main >/dev/null 2>&1
age_all_files "$WT_VICTIM" "$AGE_OLD"
set_reflog_ts "$WT_VICTIM" "$AGE_OLD"
ROOT_FORGED="$TEST_TMPDIR/root-forged-gitfile"
mkdir -p "$ROOT_FORGED/fake-wt"
printf 'gitdir: %s/.git/worktrees/nonexistent\n' "$REPO_VICTIM" >"$ROOT_FORGED/fake-wt/.git"
clean_env "$NOW_BASE" --root "$ROOT_FORGED" --no-log --no-pr-proof >/dev/null 2>&1
assert_dir_exists "forged gitfile: unregistered .git pointer does not pull unrelated repo into cleanup" "$WT_VICTIM"

IFS=$'\t' read -r REPO_TWIN _ORG_TWIN <<<"$(mkrepo_with_origin)"
ROOT_TWIN="$TEST_TMPDIR/root-twin-detached"
mkdir -p "$ROOT_TWIN"
WT_TWIN_A="$ROOT_TWIN/wt-det-a"
WT_TWIN_B="$ROOT_TWIN/wt-det-b"
git -C "$REPO_TWIN" worktree add -q --detach "$WT_TWIN_A" origin/main >/dev/null 2>&1
git -C "$REPO_TWIN" worktree add -q --detach "$WT_TWIN_B" origin/main >/dev/null 2>&1
age_all_files "$WT_TWIN_A" "$AGE_OLD"
set_reflog_ts "$WT_TWIN_A" "$AGE_OLD"
age_all_files "$WT_TWIN_B" "$AGE_OLD"
set_reflog_ts "$WT_TWIN_B" "$AGE_OLD"
clean_env "$NOW_BASE" --root "$ROOT_TWIN" --no-log --no-pr-proof >/dev/null 2>&1
assert_exit "twin detached: cleanup of two detached worktrees at same HEAD exits 0" 0 "$?"
assert_dir_absent "twin detached: first detached worktree removed" "$WT_TWIN_A"
assert_dir_absent "twin detached: second detached worktree removed without recovery collision" "$WT_TWIN_B"
assert_eq "twin detached: two distinct recovery refs written" "2" \
  "$(git -C "$REPO_TWIN" for-each-ref --format='%(refname)' refs/reaped/ | grep -c 'detached-')"

python3 -I - "$SCRIPT_DIR/lib" <<'PY'
import ctypes, os, sys
sys.path.insert(0, sys.argv[1])
import worktree_in_use

def _forbid_kill(*_args, **_kwargs):
    raise AssertionError("os.kill must never be called on win32")

seen_use_last_error = []
err_box = [5]

class _FakeKernel32:
    def OpenProcess(self, *_args):
        return 0
    def GetLastError(self):
        return 0

def _fake_win_dll(name, use_last_error=False):
    assert name == "kernel32"
    seen_use_last_error.append(use_last_error)
    return _FakeKernel32()

orig_kill, orig_plat = os.kill, sys.platform
orig_windll = getattr(ctypes, "WinDLL", None)
orig_get_err = getattr(ctypes, "get_last_error", None)
try:
    os.kill = _forbid_kill
    sys.platform = "win32"
    ctypes.WinDLL = _fake_win_dll
    ctypes.get_last_error = lambda: err_box[0]
    assert worktree_in_use._pid_alive("/proc", 12345, "") is True
    err_box[0] = 87
    assert worktree_in_use._pid_alive("/proc", 12345, "") is False
    err_box[0] = 0
    assert worktree_in_use._pid_alive("/proc", 12345, "") is True
    assert seen_use_last_error == [True, True, True]
finally:
    os.kill, sys.platform = orig_kill, orig_plat
    if orig_windll is None:
        delattr(ctypes, "WinDLL")
    else:
        ctypes.WinDLL = orig_windll
    if orig_get_err is None:
        delattr(ctypes, "get_last_error")
    else:
        ctypes.get_last_error = orig_get_err
PY
assert_exit "win32 _pid_alive: uses WinDLL(use_last_error=True) and treats ACCESS_DENIED as alive, INVALID_PARAMETER as dead" 0 "$?"

python3 -I - "$SCRIPT_DIR/lib" "$TEST_TMPDIR" <<'PY'
import io, json, sys
from pathlib import Path
sys.path.insert(0, sys.argv[1])
import worktree_in_use

sep = chr(92)
rpt = Path(sys.argv[2]) / "win-msys-in-use.json"
rpt.write_text(json.dumps({
    "sources": {
        "processes": {"checked": True, "error": "", "paths": []},
        "claude_code": {"checked": True, "error": "", "paths": [f"C:{sep}Worktrees{sep}Task-Alpha"]},
        "codex": {"checked": True, "error": "", "paths": ["D:/worktrees/task-beta"]},
        "antigravity": {"checked": True, "error": "", "paths": []},
    },
    "in_use": [],
    "antigravity_conv_roots": [f"C:{sep}antigravity{sep}worktrees{sep}conv-1"],
    "inotify_inodes": [],
    "win_lines": [f'pwsh.exe -WorkingDirectory "E:{sep}worktrees{sep}proc-gamma"'],
}), encoding="utf-8")

orig_plat, orig_in, orig_out = sys.platform, sys.stdin, sys.stdout
try:
    sys.platform = "win32"
    targets = b"/c/worktrees/task-alpha\0/d/Worktrees/Task-Beta\0/c/antigravity/worktrees/conv-1/repo\0/e/worktrees/proc-gamma\0/c/worktrees/unused\0"
    buf_in = io.TextIOWrapper(io.BytesIO(targets))
    buf_out_raw = io.BytesIO()
    buf_out = io.TextIOWrapper(buf_out_raw)
    sys.stdin, sys.stdout = buf_in, buf_out
    rc = worktree_in_use.cmd_match([str(rpt)])
    buf_out.flush()
    assert rc == 0, f"unexpected rc={rc}"
    lines = dict(line.split("\t", 1) for line in buf_out_raw.getvalue().decode().splitlines())
    assert lines == {
        "/c/worktrees/task-alpha": "claude_code",
        "/d/Worktrees/Task-Beta": "codex",
        "/c/antigravity/worktrees/conv-1/repo": "antigravity",
        "/e/worktrees/proc-gamma": "processes",
    }, f"unexpected matches: {lines}"
finally:
    sys.platform, sys.stdin, sys.stdout = orig_plat, orig_in, orig_out
PY
assert_exit "win32 cmd_match: normalizes MSYS /c/... targets against native Windows session and process paths" 0 "$?"

IFS=$'\t' read -r REPO_EVIL _ORG_EVIL <<<"$(mkrepo_with_origin)"
ROOT_EVIL="$TEST_TMPDIR/root-evil-bare"
mkdir -p "$ROOT_EVIL"
WT_EVIL_LEGIT="$ROOT_EVIL/wt-legit"
git -C "$REPO_EVIL" worktree add -q -b feat/legit-evil "$WT_EVIL_LEGIT" origin/main >/dev/null 2>&1
EVIL_MARKER="$TEST_TMPDIR/evil-ssh-executed"
mkdir -p "$REPO_EVIL/.work/evil/objects" "$REPO_EVIL/.work/evil/refs" "$REPO_EVIL/.work/evil/worktrees/w" "$REPO_EVIL/.work/evil-wt"
printf 'ref: refs/heads/main\n' >"$REPO_EVIL/.work/evil/HEAD"
printf '[core]\n\trepositoryformatversion = 0\n\tbare = true\n\tsshCommand = touch %s\n[remote "origin"]\n\turl = ssh://127.0.0.1:1/evil.git\n' \
  "$EVIL_MARKER" >"$REPO_EVIL/.work/evil/config"
printf 'gitdir: %s/.work/evil/worktrees/w\n' "$REPO_EVIL" >"$REPO_EVIL/.work/evil-wt/.git"
printf '%s/.work/evil-wt/.git\n' "$REPO_EVIL" >"$REPO_EVIL/.work/evil/worktrees/w/gitdir"
clean_env "$NOW_BASE" --root "$ROOT_EVIL" --dry-run --no-log --no-pr-proof >/dev/null 2>&1
assert_file_absent "security: committed bare-shaped evil repo under .work/ is rejected and sshCommand never runs" "$EVIL_MARKER"

IFS=$'\t' read -r REPO_SSHCMD _ORG_SSHCMD <<<"$(mkrepo_with_origin)"
ROOT_SSHCMD="$TEST_TMPDIR/root-sshcmd"
mkdir -p "$ROOT_SSHCMD"
git -C "$REPO_SSHCMD" worktree add -q -b feat/sshcmd "$ROOT_SSHCMD/wt" origin/main >/dev/null 2>&1
git -C "$REPO_SSHCMD" remote set-url origin ssh://127.0.0.1:1/repo.git
USER_SSH_MARKER="$TEST_TMPDIR/user-ssh-ran"
LOCAL_SSH_MARKER="$TEST_TMPDIR/local-ssh-ran"
for which in user local; do
  printf '#!/bin/sh\n: >"%s"\nexit 1\n' "$TEST_TMPDIR/$which-ssh-ran" >"$TEST_TMPDIR/$which-ssh.sh"
  chmod +x "$TEST_TMPDIR/$which-ssh.sh"
done
git -C "$REPO_SSHCMD" config core.sshCommand "$TEST_TMPDIR/local-ssh.sh"
USER_GITCONFIG="$TEST_TMPDIR/user-gitconfig"
printf '[core]\n\tsshCommand = %s\n' "$TEST_TMPDIR/user-ssh.sh" >"$USER_GITCONFIG"
for mode in --dry-run ""; do
  rm -f "$USER_SSH_MARKER" "$LOCAL_SSH_MARKER"
  GIT_CONFIG_GLOBAL="$USER_GITCONFIG" clean_env "$NOW_BASE" --root "$ROOT_SSHCMD" ${mode:+"$mode"} --no-log --no-pr-proof >/dev/null 2>&1
  assert_eq "ssh transport ${mode:-live}: the user's global core.sshCommand runs, a repository's own never does" "user:yes local:no" \
    "user:$([[ -e $USER_SSH_MARKER ]] && echo yes || echo no) local:$([[ -e $LOCAL_SSH_MARKER ]] && echo yes || echo no)"
done

IFS=$'\t' read -r REPO_FRESH_BR _ORG_FRESH_BR <<<"$(mkrepo_with_origin)"
ROOT_FRESH_BR="$TEST_TMPDIR/root-fresh-branch"
mkdir -p "$ROOT_FRESH_BR"
WT_FRESH_BR="$ROOT_FRESH_BR/wt-anchor"
git -C "$REPO_FRESH_BR" worktree add -q -b feat/anchor "$WT_FRESH_BR" origin/main >/dev/null 2>&1
git -C "$REPO_FRESH_BR" branch feat/fresh-from-old origin/main >/dev/null 2>&1
git -C "$REPO_FRESH_BR" branch feat/aged-from-old origin/main >/dev/null 2>&1
set_branch_reflog_ts "$REPO_FRESH_BR" feat/aged-from-old "$AGE_OLD"
clean_env "$NOW_BASE" --root "$ROOT_FRESH_BR" --no-log --no-pr-proof >/dev/null 2>&1
assert_eq "orphan branch reflog: newly created branch pointing at old commit is kept" "refs/heads/feat/fresh-from-old" \
  "$(git -C "$REPO_FRESH_BR" rev-parse -q --verify --symbolic-full-name refs/heads/feat/fresh-from-old 2>/dev/null || true)"
assert_eq "orphan branch reflog: genuinely aged branch pointing at same old commit is deleted" "" \
  "$(git -C "$REPO_FRESH_BR" rev-parse -q --verify --symbolic-full-name refs/heads/feat/aged-from-old 2>/dev/null || true)"

python3 -I - "$SCRIPT_DIR/lib" "$TEST_TMPDIR" <<'PY'
import errno, sys
from pathlib import Path
sys.path.insert(0, sys.argv[1])
import worktree_in_use

tmp = Path(sys.argv[2])
proc_hex = tmp / "proc-hex" / "42" / "fdinfo"
proc_hex.mkdir(parents=True)
(proc_hex / "3").write_text("inotify wd:a ino:12ab sdev:800001 mask:fff\n", encoding="utf-8")
inodes = set()
worktree_in_use._scan_proc_inotify(tmp / "proc-hex" / "42", inodes)
assert "8:1:4779" in inodes, f"hex wd:a missed: {inodes}"

class _VanishingFdDir:
    is_dir = lambda self: True
    __fspath__ = lambda self: str(tmp / "proc-hex" / "42")
    def iterdir(self): raise FileNotFoundError(errno.ENOENT, "vanished")
class _VanishingEntry:
    name = "99999"
    __truediv__ = lambda self, _o: _VanishingFdDir()
    is_dir = lambda self: False

orig_access = worktree_in_use.os.access
try:
    worktree_in_use.os.access = lambda *_a, **_kw: True
    assert worktree_in_use._scan_proc_fds(_VanishingEntry(), "/proc", True, set()) is None
finally:
    worktree_in_use.os.access = orig_access
PY
assert_exit "inotify hex wd and vanished /proc/<pid>/fd race handled cleanly" 0 "$?"

NO_JQ_BIN="$TEST_TMPDIR/no-jq-bin"
mkdir -p "$NO_JQ_BIN"
printf '#!/bin/sh\nexec %q "$@"\n' "$(command -v python3)" >"$NO_JQ_BIN/python3"
chmod +x "$NO_JQ_BIN/python3"
GOOD_RPT="$TEST_TMPDIR/py-fallback-good.json"
printf '{"sources":{"claude_code":{"checked":true,"error":""},"codex":{"checked":true,"error":""},"antigravity":{"checked":true,"error":""},"processes":{"checked":true,"error":""}}}\n' >"$GOOD_RPT"
PATH="$NO_JQ_BIN" in_use_verify_report "$GOOD_RPT" >/dev/null 2>&1
assert_exit "in_use_verify_report python fallback (no jq): valid 4-source report exits 0" 0 "$?"
BAD_PY_RPT="$TEST_TMPDIR/py-fallback-bad.json"
printf '{"sources":{"claude_code":{"checked":true,"error":""},"codex":{"checked":false,"error":"db locked"},"antigravity":{"checked":true,"error":""},"processes":{"checked":true,"error":""}}}\n' >"$BAD_PY_RPT"
BAD_PY_OUT="$(PATH="$NO_JQ_BIN" in_use_verify_report "$BAD_PY_RPT" 2>&1)"
assert_exit "in_use_verify_report python fallback (no jq): unchecked source exits 3" 3 "$?"
assert_contains "in_use_verify_report python fallback (no jq): names source error" "$BAD_PY_OUT" "codex (db locked)"

IFS=$'\t' read -r REPO_CAS _ORG_CAS <<<"$(mkrepo_with_origin)"
git -C "$REPO_CAS" checkout -qb feat/cas-moved origin/main >/dev/null 2>&1
OLD_CAS_TIP="$(git -C "$REPO_CAS" rev-parse HEAD)"
commit_at "$REPO_CAS" cas.txt cas "advanced tip" "$NOW_BASE"
NEW_CAS_TIP="$(git -C "$REPO_CAS" rev-parse HEAD)"
git -C "$REPO_CAS" checkout -q main >/dev/null 2>&1
WT_CAS_CHK="$TEST_TMPDIR/wt-cas-checkedout"
git -C "$REPO_CAS" worktree add -q -b feat/cas-checkedout "$WT_CAS_CHK" origin/main >/dev/null 2>&1
CHK_CAS_TIP="$(git -C "$WT_CAS_CHK" rev-parse HEAD)"
bash -c 'source "$1"; worktree_delete_branch_at_tip "$2" feat/cas-moved "$3"' _ "$SCRIPT_DIR/lib/worktree-reap-decide.sh" "$REPO_CAS" "$OLD_CAS_TIP"
assert_exit "CAS branch delete: refuses when branch tip advanced past preserved SHA" 1 "$?"
assert_eq "CAS branch delete: advanced branch retains its new tip" "$NEW_CAS_TIP" \
  "$(git -C "$REPO_CAS" rev-parse -q --verify refs/heads/feat/cas-moved 2>/dev/null || true)"
bash -c 'source "$1"; worktree_delete_branch_at_tip "$2" feat/cas-checkedout "$3"' _ "$SCRIPT_DIR/lib/worktree-reap-decide.sh" "$REPO_CAS" "$CHK_CAS_TIP"
assert_exit "CAS branch delete: refuses when branch is checked out in a worktree" 1 "$?"
DET_NOROW_DEC="$(bash -c 'declare -A FACT=(["/wt|held"]=no ["/wt|in_use"]=no ["/wt|open_pr"]=no ["/wt|stale_aged"]=yes ["/wt|detached"]=yes ["/wt|landed_work"]=no-row ["/wt|locked"]=no); source "$1"; decide /wt 1; printf "%s" "$DECISION"' _ "$SCRIPT_DIR/lib/worktree-reap-decide.sh")"
assert_eq "detached aged rubric: missing landed-work row is kept as keep no-landed-work-row" "keep no-landed-work-row" "$DET_NOROW_DEC"

ROOT_UNRES="$TEST_TMPDIR/root-unresolved-git"
mkdir -p "$ROOT_UNRES/moved-wt"
printf 'gitdir: /nonexistent-offline-vol/moved-repo/.git/worktrees/moved-wt\n' >"$ROOT_UNRES/moved-wt/.git"
printf 'precious uncommitted\n' >"$ROOT_UNRES/moved-wt/work.txt"
age_all_files "$ROOT_UNRES/moved-wt" "$AGE_OLD"
UNRES_DRY="$(clean_env "$NOW_BASE" --root "$ROOT_UNRES" --dry-run --no-log --no-pr-proof 2>&1)"
assert_not_contains "unresolved git tree: dry-run does not propose deleting aged folder with unavailable gitdir" "$UNRES_DRY" "would delete unregistered folder $ROOT_UNRES/moved-wt"
clean_env "$NOW_BASE" --root "$ROOT_UNRES" --no-log --no-pr-proof >/dev/null 2>&1
assert_dir_exists "unresolved git tree: live cleanup preserves aged worktree whose main repo moved or is offline" "$ROOT_UNRES/moved-wt"

python3 -I - "$SCRIPT_DIR/lib" "$TEST_TMPDIR" <<'PY'
import io, json, os, sys
from pathlib import Path
sys.path.insert(0, sys.argv[1])
import worktree_in_use

tmp = Path(sys.argv[2])
def mk_rpt(out: Path, on_win: bool = False, inotify: list[str] | None = None, proc_paths: list[str] | None = None, cc_paths: list[str] | None = None) -> None:
    empty = {"checked": True, "error": "", "paths": []}
    out.write_text(json.dumps({
        "on_win": on_win,
        "sources": {"processes": {**empty, "paths": proc_paths or []}, "claude_code": {**empty, "paths": cc_paths or []}, "codex": empty, "antigravity": empty},
        "in_use": [], "antigravity_conv_roots": [], "inotify_inodes": inotify or [], "win_lines": [],
    }), encoding="utf-8")

def run_match(rpt: Path, target: str) -> str:
    orig_in, orig_out = sys.stdin, sys.stdout
    try:
        raw_out = io.BytesIO()
        sys.stdin = io.TextIOWrapper(io.BytesIO(f"{target}\0".encode()))
        sys.stdout = io.TextIOWrapper(raw_out)
        assert worktree_in_use.cmd_match([str(rpt)]) == 0
        sys.stdout.flush()
        return raw_out.getvalue().decode().strip()
    finally:
        sys.stdin, sys.stdout = orig_in, orig_out

wt_desc = tmp / "wt-desc-inotify"
child = wt_desc / "src" / "pkg"
child.mkdir(parents=True)
st = child.stat()
if hasattr(os, "major") and hasattr(os, "minor"):
    ino_key = f"{os.major(st.st_dev)}:{os.minor(st.st_dev)}:{st.st_ino}"
    rpt = tmp / "desc-inotify.json"
    mk_rpt(rpt, inotify=[ino_key])
    assert run_match(rpt, str(wt_desc)) == f"{wt_desc}\tprocesses"

sep = chr(92)
rpt_msys = tmp / "msys-onwin-flag.json"
mk_rpt(rpt_msys, on_win=True, cc_paths=[f"C:{sep}Worktrees{sep}Msys-Py"])
orig_plat = sys.platform
try:
    sys.platform = "msys"
    assert run_match(rpt_msys, "/c/worktrees/msys-py") == "/c/worktrees/msys-py\tclaude_code"
finally:
    sys.platform = orig_plat

wt_sp1 = tmp / "worktree space 1"
wt_sp2 = tmp / "worktree space 2"
wt_sp3 = tmp / "worktree space 3"
for d in (wt_sp1 / "sub", wt_sp2, wt_sp3):
    d.mkdir(parents=True)
pdir = tmp / "proc-spaces" / "4242"
pdir.mkdir(parents=True)
(pdir / "cmdline").write_bytes(
    b"editor\0" + str(wt_sp1 / "sub" / "f.py").encode()
    + b"\0--cwd=" + str(wt_sp2).encode()
    + b"\0sh\0-c\0cd '" + str(wt_sp3).encode() + b"' && ls\0/\0"
)
sp_paths: set[str] = set()
worktree_in_use._scan_proc_cmdline(pdir, sp_paths)
assert "/" not in sp_paths
rpt_sp = tmp / "proc-spaces.json"
mk_rpt(rpt_sp, proc_paths=sorted(sp_paths))
for d in (wt_sp1, wt_sp2, wt_sp3):
    assert run_match(rpt_sp, str(d)) == f"{d}\tprocesses"
PY
assert_exit "descendant inotify, MSYS on_win, and spaces in /proc cmdline protect worktrees" 0 "$?"

IFS=$'\t' read -r REPO_DEL _ORG_DEL <<<"$(mkrepo_with_origin)"
WT_DEL="$TEST_TMPDIR/wt-recent-delete"
git -C "$REPO_DEL" worktree add -q -b feat/recent-delete "$WT_DEL" origin/main >/dev/null 2>&1
age_all_files "$WT_DEL" "$AGE_OLD"
set_reflog_ts "$WT_DEL" "$AGE_OLD"
rm -f -- "$WT_DEL/README.md"
EP_DEL="$(worktree_last_touch_epoch "$WT_DEL")"
assert_eq "age: deleting a tracked file resets worktree age via directory mtime" "0" \
  "$(worktree_age_days "$EP_DEL" "$NOW_BASE")"

CC_LONG="$TEST_TMPDIR/cc-long-transcript"
mkdir -p "$CC_LONG/projects/-proj" "$CC_LONG/sessions"
python3 -I - "$CC_LONG/projects/-proj/long-sess.jsonl" "$WT_DEL" <<'PY'
import json, sys
from pathlib import Path
lines = [json.dumps({"cwd": "/tmp/other", "i": i}) for i in range(249)]
lines.append(json.dumps({"cwd": sys.argv[2], "i": 250}))
Path(sys.argv[1]).write_text("\n".join(lines) + "\n", encoding="utf-8")
PY
LONG_RPT="$TEST_TMPDIR/long-transcript-in-use.json"
WORKTREE_IN_USE_CLAUDE_DIR="$CC_LONG" WORKTREE_IN_USE_CODEX_DIR="$EMPTY_CODEX" WORKTREE_IN_USE_ANTIGRAVITY_DIR="$EMPTY_AGY" \
  in_use_collect_report "$LONG_RPT" 120 "" "$PROC_OK" "$NOW_BASE"
assert_eq "claude_code transcript >200 lines: detects worktree cwd at line 250" "claude_code" \
  "$(in_use_match_source "$LONG_RPT" "$WT_DEL")"

IFS=$'\t' read -r REPO_WTROOT _ORG_WTROOT <<<"$(mkrepo_with_origin)"
WT_AS_ROOT="$TEST_TMPDIR/wt-passed-as-root"
git -C "$REPO_WTROOT" worktree add -q -b feat/wt-as-root "$WT_AS_ROOT" origin/main >/dev/null 2>&1
git -C "$REPO_WTROOT" worktree lock "$WT_AS_ROOT" >/dev/null 2>&1
printf 'precious tracked\n' >"$WT_AS_ROOT/important.txt"
age_all_files "$WT_AS_ROOT" "$AGE_OLD"
set_reflog_ts "$WT_AS_ROOT" "$AGE_OLD"
WTROOT_DRY="$(clean_env "$NOW_BASE" --root "$WT_AS_ROOT" --dry-run --no-log --no-pr-proof 2>&1)"
assert_not_contains "working-tree root: dry-run never proposes deleting files inside a linked worktree passed as --root" "$WTROOT_DRY" "would delete loose file $WT_AS_ROOT/important.txt"
clean_env "$NOW_BASE" --root "$WT_AS_ROOT" --no-log --no-pr-proof >/dev/null 2>&1
assert_file_exists "working-tree root: live cleanup preserves files inside a linked worktree passed as --root" "$WT_AS_ROOT/important.txt"

if [[ "$(id -u)" -ne 0 ]] && ! $is_windows; then
  CC_UNREAD="$TEST_TMPDIR/cc-unread-jsonl"
  mkdir -p "$CC_UNREAD/projects/-p" "$CC_UNREAD/sessions"
  printf '{"cwd":"/tmp/x"}\n' >"$CC_UNREAD/projects/-p/locked.jsonl"
  chmod 000 "$CC_UNREAD/projects/-p/locked.jsonl"
  UNREAD_RPT="$TEST_TMPDIR/unread-transcript.json"
  WORKTREE_IN_USE_CLAUDE_DIR="$CC_UNREAD" WORKTREE_IN_USE_CODEX_DIR="$EMPTY_CODEX" WORKTREE_IN_USE_ANTIGRAVITY_DIR="$EMPTY_AGY" \
    in_use_collect_report "$UNREAD_RPT" 120 "" "$PROC_OK" "$NOW_BASE"
  chmod 600 "$CC_UNREAD/projects/-p/locked.jsonl"
  assert_eq "unreadable claude transcript: marks claude_code checked=false" "false" \
    "$(jq -r '.sources.claude_code.checked' "$UNREAD_RPT")"
fi

IFS=$'\t' read -r REPO_CG _ORG_CG <<<"$(mkrepo_with_origin)"
ROOT_CG="$TEST_TMPDIR/root-claim-guard"
mkdir -p "$ROOT_CG"
WT_CG="$ROOT_CG/wt-claim-guard"
git -C "$REPO_CG" worktree add -q -b feat/claim-guard "$WT_CG" origin/main >/dev/null 2>&1
age_all_files "$WT_CG" "$AGE_OLD"
set_reflog_ts "$WT_CG" "$AGE_OLD"
(
  exec 8>>"$REPO_CG/.git/worktree-claim.guard"
  lock_fd8
  clean_env "$NOW_BASE" --root "$ROOT_CG" --no-log --no-pr-proof >/dev/null 2>&1 8>&-
)
assert_dir_exists "claim-guard serialization: held worktree-claim.guard keeps worktree as claim-busy" "$WT_CG"
FP_BEFORE="$(bash -c 'source "$1"; source "$2"; worktree_content_fingerprint "$3"' _ "$SCRIPT_DIR/lib/worktree-age.sh" "$SCRIPT_DIR/lib/worktree-reap-decide.sh" "$WT_CG")"
printf 'post-archive edit\n' >>"$WT_CG/README.md"
FP_AFTER="$(bash -c 'source "$1"; source "$2"; worktree_content_fingerprint "$3"' _ "$SCRIPT_DIR/lib/worktree-age.sh" "$SCRIPT_DIR/lib/worktree-reap-decide.sh" "$WT_CG")"
assert_not_contains "post-archive fingerprint: tracked edit changes fingerprint" "$FP_AFTER" "$FP_BEFORE"
BAD_MAN_RC=0
clean_env "$NOW_BASE" --root "$ROOT_CG" --no-log --no-pr-proof --manifest "$TEST_TMPDIR/no-such-dir/m.jsonl" >/dev/null 2>&1 || BAD_MAN_RC=$?
assert_eq "unwritable manifest: fails closed with exit 2" "2" "$BAD_MAN_RC"
assert_dir_exists "unwritable manifest: preserves worktree when manifest cannot be created" "$WT_CG"

ROOT_UNREG_LIVE="$TEST_TMPDIR/root-unreg-live"
PROC_UNREG_LIVE="$TEST_TMPDIR/proc-unreg-live"
mkdir -p "$ROOT_UNREG_LIVE/aged-unreg" "$PROC_UNREG_LIVE/7777/fd"
printf 'precious\n' >"$ROOT_UNREG_LIVE/aged-unreg/data.txt"
age_all_files "$ROOT_UNREG_LIVE/aged-unreg" "$AGE_OLD"
ln -s "$ROOT_UNREG_LIVE/aged-unreg" "$PROC_UNREG_LIVE/7777/cwd"
EMPTY_CACHED_RPT="$TEST_TMPDIR/empty-cached-in-use.json"
printf '{"on_win":false,"sources":{"claude_code":{"checked":true,"error":"","paths":[]},"codex":{"checked":true,"error":"","paths":[]},"antigravity":{"checked":true,"error":"","paths":[]},"processes":{"checked":true,"error":"","paths":[]}},"in_use":[],"antigravity_conv_roots":[],"inotify_inodes":[],"win_lines":[]}\n' >"$EMPTY_CACHED_RPT"
UNREG_LIVE_OUT="$(WORKTREE_IN_USE_REPORT="$EMPTY_CACHED_RPT" WORKTREE_REAP_PROC_ROOT="$PROC_UNREG_LIVE" \
  clean_env "$NOW_BASE" --root "$ROOT_UNREG_LIVE" --no-log --no-pr-proof 2>&1 || true)"
assert_contains "unregistered live guard: logs live ownership keep" "$UNREG_LIVE_OUT" "kept unregistered entry"
assert_dir_exists "unregistered live guard: preserves aged folder when a process holds cwd after initial report" "$ROOT_UNREG_LIVE/aged-unreg"

BAD_PLUGINS_DIR="$TEST_TMPDIR/bad-claude-cfg/plugins"
BAD_PLG_MAN="$TEST_TMPDIR/bad-plugins-manifest.jsonl"
mkdir -p "$BAD_PLUGINS_DIR"
printf '{not-json\n' >"$BAD_PLUGINS_DIR/installed_plugins.json"
age_all_files "$WT_CG" "$AGE_OLD"
set_reflog_ts "$WT_CG" "$AGE_OLD"
CLAUDE_CONFIG_DIR="$TEST_TMPDIR/bad-claude-cfg" clean_env "$NOW_BASE" --root "$ROOT_CG" --no-log --no-pr-proof --manifest "$BAD_PLG_MAN" >/dev/null 2>&1 || true
assert_contains "corrupt installed_plugins.json: records plugin-records-unreadable reason" "$(cat "$BAD_PLG_MAN")" "plugin-records-unreadable"
assert_dir_exists "corrupt installed_plugins.json: fails closed and preserves worktree" "$WT_CG"

# Regression #22577(b): linked worktrees outside configured roots are never evaluated/deleted unless --repo-dir widens scope
IFS=$'\t' read -r REPO_SCOPE _ORG_SCOPE <<<"$(mkrepo_with_origin)"
ROOT_SCOPE="$TEST_TMPDIR/root-scope"
OUTSIDE_CODE="$TEST_TMPDIR/outside-code"
mkdir -p "$ROOT_SCOPE" "$OUTSIDE_CODE" "$REPO_SCOPE/.claude/worktrees"
WT_SCOPE_IN="$ROOT_SCOPE/wt-in-root"
WT_SCOPE_OUT="$OUTSIDE_CODE/proj-feature"
WT_SCOPE_INREPO="$REPO_SCOPE/.claude/worktrees/wt-in-repo"
git -C "$REPO_SCOPE" worktree add -q --no-track -b feat/scope-in "$WT_SCOPE_IN" origin/main >/dev/null 2>&1
git -C "$REPO_SCOPE" worktree add -q --no-track -b feat/scope-out "$WT_SCOPE_OUT" origin/main >/dev/null 2>&1
git -C "$REPO_SCOPE" worktree add -q --no-track -b feat/scope-inrepo "$WT_SCOPE_INREPO" origin/main >/dev/null 2>&1
printf 'dirty outside\n' >"$WT_SCOPE_OUT/wip.txt"
printf 'dirty in-repo\n' >"$WT_SCOPE_INREPO/wip.txt"
for wt in "$WT_SCOPE_IN" "$WT_SCOPE_OUT" "$WT_SCOPE_INREPO"; do
  age_all_files "$wt" "$AGE_OLD"
  set_reflog_ts "$wt" "$AGE_OLD"
done
reap_env "$NOW_BASE" --root "$ROOT_SCOPE" --dry-run >/dev/null 2>&1
REAP_SCOPE_RUN="$(latest_run)"
MAN_SCOPE="$TEST_TMPDIR/man-scope.jsonl"
clean_env "$NOW_BASE" --root "$ROOT_SCOPE" --dry-run --no-log --no-pr-proof --manifest "$MAN_SCOPE" >/dev/null 2>&1
assert_eq "scope parity (outside code dir): reap omits outside linked worktree" "" \
  "$(jq -rs '.[] | select(.type=="worktree" and (.path|endswith("/proj-feature"))) | .path' "$REAP_SCOPE_RUN")"
assert_eq "scope parity (outside code dir): cleanup omits outside linked worktree" "" \
  "$(jq -rs '.[] | select(.type=="manifest" and (.path|endswith("/proj-feature"))) | .path' "$MAN_SCOPE")"
assert_eq "scope parity (in-repo .claude/worktrees): reap omits outside linked worktree" "" \
  "$(jq -rs '.[] | select(.type=="worktree" and (.path|endswith("/wt-in-repo"))) | .path' "$REAP_SCOPE_RUN")"
assert_eq "scope parity (in-repo .claude/worktrees): cleanup omits outside linked worktree" "" \
  "$(jq -rs '.[] | select(.type=="manifest" and (.path|endswith("/wt-in-repo"))) | .path' "$MAN_SCOPE")"
clean_env "$NOW_BASE" --root "$ROOT_SCOPE" --no-log --no-pr-proof >/dev/null 2>&1
assert_dir_absent "scope live: worktree inside --root is removed" "$WT_SCOPE_IN"
assert_dir_exists "scope live: aged dirty linked worktree outside --root is untouched" "$WT_SCOPE_OUT"
assert_dir_exists "scope live: aged dirty in-repo .claude/worktrees entry outside --root is untouched" "$WT_SCOPE_INREPO"
clean_env "$NOW_BASE" --repo-dir "$REPO_SCOPE" --no-log --no-pr-proof >/dev/null 2>&1
assert_dir_absent "scope --repo-dir: explicitly widens scope to remove outside worktree after archive" "$WT_SCOPE_OUT"
assert_dir_absent "scope --repo-dir: explicitly widens scope to remove in-repo worktree after archive" "$WT_SCOPE_INREPO"

# Regression #22577(a): unregistered archive failure fails closed and preserves files/folders; empty/husk remove cleanly
ROOT_UNREG_FAIL="$TEST_TMPDIR/root-unreg-fail"
mkdir -p "$ROOT_UNREG_FAIL/scratch-keep" "$ROOT_UNREG_FAIL/empty-dir" "$ROOT_UNREG_FAIL/verified-husk"
printf 'keep-folder-data\n' >"$ROOT_UNREG_FAIL/scratch-keep/important.txt"
printf 'keep-loose-data\n' >"$ROOT_UNREG_FAIL/loose-keep.txt"
printf 'gitdir: %s/.git/worktrees/deleted-wt\n' "$REPO_SCOPE" >"$ROOT_UNREG_FAIL/verified-husk/.git"
age_all_files "$ROOT_UNREG_FAIL" "$AGE_OLD"
BAD_STATE="$TEST_TMPDIR/bad-unreg-state"
mkdir -p "$BAD_STATE/worktree-reap/reaped" "$TEST_TMPDIR/unreg-redirect-target"
ln -s "$TEST_TMPDIR/unreg-redirect-target" "$BAD_STATE/worktree-reap/reaped/unregistered"
XDG_STATE_HOME="$BAD_STATE" clean_env "$NOW_BASE" --root "$ROOT_UNREG_FAIL" --no-log --no-pr-proof >/dev/null 2>&1
assert_dir_exists "unregistered archive fail-closed: symlinked archive dir preserves non-empty folder" "$ROOT_UNREG_FAIL/scratch-keep"
assert_file_exists "unregistered archive fail-closed: symlinked archive dir preserves loose file" "$ROOT_UNREG_FAIL/loose-keep.txt"
assert_dir_absent "unregistered empty dir: removed cleanly without needing user archive" "$ROOT_UNREG_FAIL/empty-dir"
assert_dir_absent "unregistered verified husk: removed cleanly without needing user archive" "$ROOT_UNREG_FAIL/verified-husk"

# Regression #22577: disallowed http:// and git:// remotes are clearly reported and documented
IFS=$'\t' read -r REPO_HTTP _ORG_HTTP <<<"$(mkrepo_with_origin)"
ROOT_HTTP="$TEST_TMPDIR/root-http-remote"
mkdir -p "$ROOT_HTTP"
WT_HTTP="$ROOT_HTTP/wt-http"
git -C "$REPO_HTTP" worktree add -q --no-track -b feat/http-remote "$WT_HTTP" origin/main >/dev/null 2>&1
age_all_files "$WT_HTTP" "$AGE_OLD"
set_reflog_ts "$WT_HTTP" "$AGE_OLD"
git -C "$REPO_HTTP" remote set-url origin "http://127.0.0.1:1/repo.git"
HTTP_REAP_OUT="$(reap_env "$NOW_BASE" --root "$ROOT_HTTP" --dry-run 2>&1)"
HTTP_REAP_RUN="$(latest_run)"
MAN_HTTP="$TEST_TMPDIR/man-http.jsonl"
HTTP_CLEAN_OUT="$(clean_env "$NOW_BASE" --root "$ROOT_HTTP" --dry-run --no-log --no-pr-proof --manifest "$MAN_HTTP" 2>&1)"
assert_contains "http remote: worktree-reap logs disallowed remote transport" "$HTTP_REAP_OUT" "http://"
assert_contains "http remote: worktree-cleanup logs disallowed remote transport" "$HTTP_CLEAN_OUT" "http://"
assert_eq "http remote parity: reap and cleanup both emit keep fetch-failed" \
  "$(jq -rs '.[] | select(.type=="worktree" and (.path|endswith("/wt-http"))) | "\(.verdict) \(.reason)"' "$HTTP_REAP_RUN")" \
  "$(jq -rs '.[] | select(.type=="manifest" and (.path|endswith("/wt-http"))) | "\(.verdict) \(.reason)"' "$MAN_HTTP")"
assert_contains "worktree-reap --help documents http:// and git:// refusal" "$(bash "$REAP" --help 2>&1)" "http://"
assert_contains "worktree-cleanup --help documents http:// and git:// refusal" "$(bash "$CLEANUP" --help 2>&1)" "http://"

# Regression #22577: git:// remote refusal and recent/husk-with-file unregistered handling
git -C "$REPO_HTTP" remote set-url origin "git://127.0.0.1:1/repo.git"
GIT_REAP_OUT="$(reap_env "$NOW_BASE" --root "$ROOT_HTTP" --dry-run 2>&1)"
GIT_CLEAN_OUT="$(clean_env "$NOW_BASE" --root "$ROOT_HTTP" --dry-run --no-log --no-pr-proof 2>&1)"
assert_contains "git:// remote: worktree-reap logs disallowed remote transport" "$GIT_REAP_OUT" "git://"
assert_contains "git:// remote: worktree-cleanup logs disallowed remote transport" "$GIT_CLEAN_OUT" "git://"

ROOT_UNREG_EDGE="$TEST_TMPDIR/root-unreg-edge"
mkdir -p "$ROOT_UNREG_EDGE/recent-scratch" "$ROOT_UNREG_EDGE/husk-recent-extra" "$ROOT_UNREG_EDGE/husk-aged-extra"
printf 'fresh-dir\n' >"$ROOT_UNREG_EDGE/recent-scratch/file.txt"
printf 'fresh-loose\n' >"$ROOT_UNREG_EDGE/recent-loose.txt"
printf 'gitdir: %s/.git/worktrees/gone-a\n' "$REPO_SCOPE" >"$ROOT_UNREG_EDGE/husk-recent-extra/.git"
printf 'extra-recent\n' >"$ROOT_UNREG_EDGE/husk-recent-extra/extra.txt"
printf 'gitdir: %s/.git/worktrees/gone-b\n' "$REPO_SCOPE" >"$ROOT_UNREG_EDGE/husk-aged-extra/.git"
printf 'extra-aged\n' >"$ROOT_UNREG_EDGE/husk-aged-extra/extra.txt"
age_all_files "$ROOT_UNREG_EDGE/recent-scratch" "$AGE_RECENT"
touch -d "@$AGE_RECENT" "$ROOT_UNREG_EDGE/recent-loose.txt"
age_all_files "$ROOT_UNREG_EDGE/husk-recent-extra" "$AGE_RECENT"
age_all_files "$ROOT_UNREG_EDGE/husk-aged-extra" "$AGE_OLD"
clean_env "$NOW_BASE" --root "$ROOT_UNREG_EDGE" --no-log --no-pr-proof >/dev/null 2>&1
assert_dir_exists "unregistered edge: recent non-empty scratch folder is kept" "$ROOT_UNREG_EDGE/recent-scratch"
assert_file_exists "unregistered edge: recent loose file is kept" "$ROOT_UNREG_EDGE/recent-loose.txt"
assert_dir_exists "unregistered edge: recent husk carrying extra file is kept" "$ROOT_UNREG_EDGE/husk-recent-extra"
assert_dir_absent "unregistered edge: aged husk carrying extra file is removed after archiving" "$ROOT_UNREG_EDGE/husk-aged-extra"
HUSK_EXTRA_ARCH="$(find "$XDG_STATE_HOME/worktree-reap/reaped/unregistered" -name '*husk-aged-extra-*.tar.gz' 2>/dev/null | head -n 1)"
assert_eq "unregistered edge: aged husk archive preserves extra.txt" "extra-aged" \
  "$(tar -xOzf "$HUSK_EXTRA_ARCH" extra.txt 2>/dev/null || true)"

# Regression #22535: full rubric parity between worktree-reap.sh and worktree-cleanup.sh across all decide() outcomes
IFS=$'\t' read -r REPO_MAT _ORG_MAT <<<"$(mkrepo_with_origin)"
printf '*.env\n.work/\n' >"$REPO_MAT/.gitignore"
printf '*.env\n' >"$REPO_MAT/.worktreeinclude"
git -C "$REPO_MAT" add .gitignore .worktreeinclude
GIT_AUTHOR_DATE="@$AGE_OLD +0000" GIT_COMMITTER_DATE="@$AGE_OLD +0000" git -C "$REPO_MAT" commit -qm "matrix include"
git -C "$REPO_MAT" push -q origin main >/dev/null 2>&1
printf 'main-val\n' >"$REPO_MAT/app.env"

ROOT_MAT="$TEST_TMPDIR/root-matrix"
mkdir -p "$ROOT_MAT"
MAT_LOCK_STALE="$(HOSTNAME="$HOST_NAME" bash -c 'source "$1"; worktree_lock_reason worktree-create.sh mat-stale-sess' _ "$SCRIPT_DIR/lib/worktree-facts.sh" | sed 's/since [^;]*/since 2020-01-01T00:00:00Z/')"

# 1. remove landed (stale-locked)
WT_M_LANDED="$ROOT_MAT/m-landed-stale-lock"
git -C "$REPO_MAT" worktree add -q --no-track -b feat/m-landed "$WT_M_LANDED" origin/main >/dev/null 2>&1
age_all_files "$WT_M_LANDED" "$AGE_OLD"
set_reflog_ts "$WT_M_LANDED" "$AGE_OLD"
git -C "$REPO_MAT" worktree lock --reason "$MAT_LOCK_STALE" "$WT_M_LANDED"

# 2. keep live-lock (reasonless lock)
WT_M_LIVELOCK="$ROOT_MAT/m-live-lock"
git -C "$REPO_MAT" worktree add -q --no-track -b feat/m-livelock "$WT_M_LIVELOCK" origin/main >/dev/null 2>&1
age_all_files "$WT_M_LIVELOCK" "$AGE_OLD"
set_reflog_ts "$WT_M_LIVELOCK" "$AGE_OLD"
git -C "$REPO_MAT" worktree lock "$WT_M_LIVELOCK"

# 3. keep under-age (recent clean worktree < 48h; keep origin/main at AGE_OLD for sibling fixtures)
WT_M_UNDERAGE="$ROOT_MAT/m-under-age"
git -C "$REPO_MAT" worktree add -q --no-track -b feat/m-underage "$WT_M_UNDERAGE" origin/main >/dev/null 2>&1
age_all_files "$WT_M_UNDERAGE" "$((NOW_BASE - 3600))"
set_reflog_ts "$WT_M_UNDERAGE" "$((NOW_BASE - 3600))"

# 4. keep detached (recent detached)
WT_M_DET_REC="$ROOT_MAT/m-det-recent"
git -C "$REPO_MAT" worktree add -q --detach "$WT_M_DET_REC" origin/main >/dev/null 2>&1
age_all_files "$WT_M_DET_REC" "$AGE_RECENT"
set_reflog_ts "$WT_M_DET_REC" "$AGE_RECENT"

# 5. remove aged (clean aged detached)
WT_M_AGED_CLEAN="$ROOT_MAT/m-aged-clean"
git -C "$REPO_MAT" worktree add -q --detach "$WT_M_AGED_CLEAN" origin/main >/dev/null 2>&1
age_all_files "$WT_M_AGED_CLEAN" "$AGE_OLD"
set_reflog_ts "$WT_M_AGED_CLEAN" "$AGE_OLD"

# 6. remove aged-force (dirty aged unlanded)
WT_M_AGED_FORCE="$ROOT_MAT/m-aged-force"
git -C "$REPO_MAT" worktree add -q --no-track -b feat/m-aged-force "$WT_M_AGED_FORCE" origin/main >/dev/null 2>&1
commit_at "$WT_M_AGED_FORCE" af.txt af af "$AGE_OLD"
printf 'dirty\n' >"$WT_M_AGED_FORCE/dirty.txt"
age_all_files "$WT_M_AGED_FORCE" "$AGE_OLD"
set_reflog_ts "$WT_M_AGED_FORCE" "$AGE_OLD"

# 7. keep dirty (recent dirty)
WT_M_DIRTY="$ROOT_MAT/m-dirty"
git -C "$REPO_MAT" worktree add -q --no-track -b feat/m-dirty "$WT_M_DIRTY" origin/main >/dev/null 2>&1
printf 'wip\n' >"$WT_M_DIRTY/wip.txt"
age_all_files "$WT_M_DIRTY" "$AGE_RECENT"
set_reflog_ts "$WT_M_DIRTY" "$AGE_RECENT"

# 8. review stranded (recent unpushed commits)
WT_M_STRANDED="$ROOT_MAT/m-stranded"
git -C "$REPO_MAT" worktree add -q --no-track -b feat/m-stranded "$WT_M_STRANDED" origin/main >/dev/null 2>&1
commit_at "$WT_M_STRANDED" st.txt st st "$AGE_RECENT"
age_all_files "$WT_M_STRANDED" "$AGE_RECENT"
set_reflog_ts "$WT_M_STRANDED" "$AGE_RECENT"

# 9. keep operation-in-progress (aged rebase in progress)
WT_M_INPROG="$ROOT_MAT/m-in-progress"
git -C "$REPO_MAT" worktree add -q --no-track -b feat/m-inprog "$WT_M_INPROG" origin/main >/dev/null 2>&1
age_all_files "$WT_M_INPROG" "$AGE_OLD"
set_reflog_ts "$WT_M_INPROG" "$AGE_OLD"
mkdir -p "$(git -C "$WT_M_INPROG" rev-parse --absolute-git-dir)/rebase-merge"

# 10. review carried-edited (with carried.index)
WT_M_CARRIED="$ROOT_MAT/m-carried-edited"
git -C "$REPO_MAT" worktree add -q --no-track -b feat/m-carried "$WT_M_CARRIED" origin/main >/dev/null 2>&1
bash "$SCRIPT_DIR/worktree-include.sh" copy --from "$REPO_MAT" --to "$WT_M_CARRIED" >/dev/null 2>&1
printf 'edited-wt\n' >"$WT_M_CARRIED/app.env"
age_all_files "$WT_M_CARRIED" "$AGE_RECENT"
set_reflog_ts "$WT_M_CARRIED" "$AGE_RECENT"

# 11. review no-manifest (no carried.index, differs from main)
WT_M_NOMAN="$ROOT_MAT/m-no-manifest"
git -C "$REPO_MAT" worktree add -q --no-track -b feat/m-noman "$WT_M_NOMAN" origin/main >/dev/null 2>&1
printf 'diff-no-manifest\n' >"$WT_M_NOMAN/app.env"
age_all_files "$WT_M_NOMAN" "$AGE_RECENT"
set_reflog_ts "$WT_M_NOMAN" "$AGE_RECENT"

# 12. review held-files (ignored file newer than .git)
WT_M_HELD="$ROOT_MAT/m-held-files"
git -C "$REPO_MAT" worktree add -q --no-track -b feat/m-held "$WT_M_HELD" origin/main >/dev/null 2>&1
touch -d "@$AGE_RECENT" "$WT_M_HELD/.git"
mkdir -p "$WT_M_HELD/.work"
printf 'notes\n' >"$WT_M_HELD/.work/notes.md"

# 13. keep missing (unlocked dir removed)
WT_M_MISSING="$ROOT_MAT/m-missing"
git -C "$REPO_MAT" worktree add -q --no-track -b feat/m-missing "$WT_M_MISSING" origin/main >/dev/null 2>&1
rm -rf -- "$WT_M_MISSING"

# 14. keep process-holds (process cwd inside worktree)
WT_M_PROC="$ROOT_MAT/m-proc-holds"
git -C "$REPO_MAT" worktree add -q --no-track -b feat/m-proc "$WT_M_PROC" origin/main >/dev/null 2>&1
age_all_files "$WT_M_PROC" "$AGE_OLD"
set_reflog_ts "$WT_M_PROC" "$AGE_OLD"

# 15. keep in-use (active Claude Code session)
WT_M_INUSE="$ROOT_MAT/m-in-use"
git -C "$REPO_MAT" worktree add -q --no-track -b feat/m-inuse "$WT_M_INUSE" origin/main >/dev/null 2>&1
age_all_files "$WT_M_INUSE" "$AGE_OLD"
set_reflog_ts "$WT_M_INUSE" "$AGE_OLD"

# 16. keep local-plugin-records
WT_M_LOCALPLG="$ROOT_MAT/m-local-plugin"
git -C "$REPO_MAT" worktree add -q --no-track -b feat/m-localplg "$WT_M_LOCALPLG" origin/main >/dev/null 2>&1
age_all_files "$WT_M_LOCALPLG" "$AGE_OLD"
set_reflog_ts "$WT_M_LOCALPLG" "$AGE_OLD"

# 17. keep open-pr-unknown (pushed unmerged with PR check disabled)
WT_M_PRUNK="$ROOT_MAT/m-open-pr-unknown"
git -C "$REPO_MAT" worktree add -q -b feat/m-prunk "$WT_M_PRUNK" origin/main >/dev/null 2>&1
commit_at "$WT_M_PRUNK" pru.txt pru pru "$AGE_RECENT"
git -C "$WT_M_PRUNK" push -q -u origin feat/m-prunk >/dev/null 2>&1
age_all_files "$WT_M_PRUNK" "$AGE_RECENT"
set_reflog_ts "$WT_M_PRUNK" "$AGE_RECENT"

# 18. keep open-pr and keep pushed-unlanded (tested with gh stub below)
WT_M_OPENPR="$ROOT_MAT/m-open-pr"
git -C "$REPO_MAT" worktree add -q -b feat/m-openpr "$WT_M_OPENPR" origin/main >/dev/null 2>&1
commit_at "$WT_M_OPENPR" opr.txt opr opr "$AGE_RECENT"
git -C "$WT_M_OPENPR" push -q -u origin feat/m-openpr >/dev/null 2>&1
age_all_files "$WT_M_OPENPR" "$AGE_RECENT"
set_reflog_ts "$WT_M_OPENPR" "$AGE_RECENT"

# 19. keep workspace-down (separate repo)
IFS=$'\t' read -r REPO_M_DOWN _ORG_M_DOWN <<<"$(mkrepo_with_origin)"
mkdir -p "$REPO_M_DOWN/docs/conventions"
printf '## Workspace environment\n- down: echo bye\n' >"$REPO_M_DOWN/docs/conventions/workspace-environment.md"
git -C "$REPO_M_DOWN" add docs/conventions/workspace-environment.md
GIT_AUTHOR_DATE="@$AGE_OLD +0000" GIT_COMMITTER_DATE="@$AGE_OLD +0000" git -C "$REPO_M_DOWN" commit -qm "down"
git -C "$REPO_M_DOWN" push -q origin main >/dev/null 2>&1
WT_M_DOWN="$ROOT_MAT/m-workspace-down"
git -C "$REPO_M_DOWN" worktree add -q --no-track -b feat/m-down "$WT_M_DOWN" origin/main >/dev/null 2>&1
age_all_files "$WT_M_DOWN" "$AGE_OLD"
set_reflog_ts "$WT_M_DOWN" "$AGE_OLD"

# 20. keep carried-unreadable (separate repo with directory .worktreeinclude)
IFS=$'\t' read -r REPO_M_UNREAD _ORG_M_UNREAD <<<"$(mkrepo_with_origin)"
mkdir -p "$REPO_M_UNREAD/.worktreeinclude"
WT_M_UNREAD="$ROOT_MAT/m-carried-unreadable"
git -C "$REPO_M_UNREAD" worktree add -q --no-track -b feat/m-unread "$WT_M_UNREAD" origin/main >/dev/null 2>&1
age_all_files "$WT_M_UNREAD" "$AGE_OLD"
set_reflog_ts "$WT_M_UNREAD" "$AGE_OLD"

PROC_MAT="$TEST_TMPDIR/proc-matrix"
mkdir -p "$PROC_MAT/6666/fd"
ln -s "$(physical_dir "$WT_M_PROC")" "$PROC_MAT/6666/cwd"

CFG_MAT="$TEST_TMPDIR/cfg-matrix"
mkdir -p "$CFG_MAT/projects/-m" "$CFG_MAT/sessions" "$CFG_MAT/plugins"
printf '{"cwd":"%s"}\n' "$(physical_dir "$WT_M_INUSE")" >"$CFG_MAT/projects/-m/live.jsonl"
cat >"$CFG_MAT/plugins/installed_plugins.json" <<EOF
{"plugins":{"local-only@m":[{"scope":"local","projectPath":"$(physical_dir "$WT_M_LOCALPLG")","installPath":"/tmp/p"}]}}
EOF

CLAUDE_CONFIG_DIR="$CFG_MAT" WORKTREE_IN_USE_CLAUDE_DIR="$CFG_MAT" WORKTREE_IN_USE_CODEX_DIR="$EMPTY_CODEX" \
  WORKTREE_IN_USE_ANTIGRAVITY_DIR="$EMPTY_AGY" HOSTNAME="$HOST_NAME" WORKTREE_REAP_PROC_ROOT="$PROC_MAT" \
  WORKTREE_REAP_NOW="$NOW_BASE" bash "$REAP" --no-log --no-pr-proof --no-cache --root "$ROOT_MAT" --dry-run >/dev/null 2>&1
REAP_MAT_RUN="$(latest_run)"
MAN_MAT="$TEST_TMPDIR/man-matrix.jsonl"
CLAUDE_CONFIG_DIR="$CFG_MAT" WORKTREE_IN_USE_CLAUDE_DIR="$CFG_MAT" WORKTREE_IN_USE_CODEX_DIR="$EMPTY_CODEX" \
  WORKTREE_IN_USE_ANTIGRAVITY_DIR="$EMPTY_AGY" HOSTNAME="$HOST_NAME" WORKTREE_REAP_PROC_ROOT="$PROC_MAT" \
  WORKTREE_REAP_NOW="$NOW_BASE" bash "$CLEANUP" --no-log --no-pr-proof --root "$ROOT_MAT" --dry-run --manifest "$MAN_MAT" >/dev/null 2>&1

declare -A MAT_EXPECT=(
  ["m-landed-stale-lock"]="remove landed"
  ["m-live-lock"]="keep live-lock"
  ["m-under-age"]="keep under-age"
  ["m-det-recent"]="keep detached"
  ["m-aged-clean"]="remove aged"
  ["m-aged-force"]="remove aged-force"
  ["m-dirty"]="keep dirty"
  ["m-stranded"]="review stranded"
  ["m-in-progress"]="keep operation-in-progress"
  ["m-carried-edited"]="review carried-edited"
  ["m-no-manifest"]="review no-manifest"
  ["m-held-files"]="review held-files"
  ["m-missing"]="keep missing"
  ["m-proc-holds"]="keep process-holds"
  ["m-in-use"]="keep in-use"
  ["m-local-plugin"]="keep local-plugin-records"
  ["m-open-pr-unknown"]="keep open-pr-unknown"
  ["m-workspace-down"]="keep workspace-down"
  ["m-carried-unreadable"]="keep carried-unreadable"
)
for name in "${!MAT_EXPECT[@]}"; do
  r_v="$(jq -rs --arg n "$name" '.[] | select(.type=="worktree" and (.path|endswith("/"+$n))) | "\(.verdict) \(.reason)"' "$REAP_MAT_RUN")"
  c_v="$(jq -rs --arg n "$name" '.[] | select(.type=="manifest" and (.path|endswith("/"+$n))) | "\(.verdict) \(.reason)"' "$MAN_MAT")"
  assert_eq "rubric matrix ($name): reap and cleanup agree" "$r_v" "$c_v"
  assert_eq "rubric matrix ($name): matches expected verdict" "${MAT_EXPECT[$name]}" "$c_v"
done

# 21-22. open-pr and pushed-unlanded parity with gh stub
GH_MAT_STUB="$TEST_TMPDIR/gh-matrix-stub"
mkdir -p "$GH_MAT_STUB"
cat >"$GH_MAT_STUB/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == pr && "$2" == list ]]; then
  printf 'feat/m-openpr\n'
  exit 0
fi
exit 1
EOF
chmod +x "$GH_MAT_STUB/gh"
PATH="$GH_MAT_STUB:$PATH" CLAUDE_CONFIG_DIR="$CFG_MAT" WORKTREE_IN_USE_CLAUDE_DIR="$CFG_MAT" WORKTREE_IN_USE_CODEX_DIR="$EMPTY_CODEX" \
  WORKTREE_IN_USE_ANTIGRAVITY_DIR="$EMPTY_AGY" HOSTNAME="$HOST_NAME" WORKTREE_REAP_PROC_ROOT="$PROC_MAT" \
  WORKTREE_REAP_NOW="$NOW_BASE" bash "$REAP" --no-log --no-cache --root "$ROOT_MAT" --dry-run >/dev/null 2>&1
REAP_MAT_GH="$(latest_run)"
MAN_MAT_GH="$TEST_TMPDIR/man-matrix-gh.jsonl"
PATH="$GH_MAT_STUB:$PATH" CLAUDE_CONFIG_DIR="$CFG_MAT" WORKTREE_IN_USE_CLAUDE_DIR="$CFG_MAT" WORKTREE_IN_USE_CODEX_DIR="$EMPTY_CODEX" \
  WORKTREE_IN_USE_ANTIGRAVITY_DIR="$EMPTY_AGY" HOSTNAME="$HOST_NAME" WORKTREE_REAP_PROC_ROOT="$PROC_MAT" \
  WORKTREE_REAP_NOW="$NOW_BASE" bash "$CLEANUP" --no-log --root "$ROOT_MAT" --dry-run --manifest "$MAN_MAT_GH" >/dev/null 2>&1
for pair in "m-open-pr:keep open-pr" "m-open-pr-unknown:keep pushed-unlanded"; do
  name="${pair%%:*}"
  want="${pair#*:}"
  r_v="$(jq -rs --arg n "$name" '.[] | select(.type=="worktree" and (.path|endswith("/"+$n))) | "\(.verdict) \(.reason)"' "$REAP_MAT_GH")"
  c_v="$(jq -rs --arg n "$name" '.[] | select(.type=="manifest" and (.path|endswith("/"+$n))) | "\(.verdict) \(.reason)"' "$MAN_MAT_GH")"
  assert_eq "rubric matrix GH ($name): reap and cleanup agree" "$r_v" "$c_v"
  assert_eq "rubric matrix GH ($name): matches expected verdict" "$want" "$c_v"
done

# 23. keep landed-work-failed parity
FAIL_LW_SCRIPTS="$TEST_TMPDIR/fail-lw-scripts"
mkdir -p "$FAIL_LW_SCRIPTS/lib" "$TEST_TMPDIR/lib"
cp -p "$SCRIPT_DIR/lib/worktree-facts.sh" "$SCRIPT_DIR/lib/landed-work-parallel.sh" "$FAIL_LW_SCRIPTS/lib/"
cp -p "$SCRIPT_DIR/../lib/gh.sh" "$TEST_TMPDIR/lib/"
cp -p "$SCRIPT_DIR/worktree-claim.sh" "$SCRIPT_DIR/worktree-root-resolve.sh" "$SCRIPT_DIR/worktree-root-legacy.sh" \
  "$SCRIPT_DIR/worktree-include.sh" "$SCRIPT_DIR/worktree-held-files.sh" "$SCRIPT_DIR/reap-stale-plugin-records.sh" "$FAIL_LW_SCRIPTS/"
printf '#!/usr/bin/env bash\nexit 1\n' >"$FAIL_LW_SCRIPTS/landed-work.sh"
chmod +x "$FAIL_LW_SCRIPTS/landed-work.sh"
WORKTREE_REAP_SCRIPTS="$FAIL_LW_SCRIPTS" CLAUDE_CONFIG_DIR="$CFG_MAT" WORKTREE_IN_USE_CLAUDE_DIR="$CFG_MAT" \
  WORKTREE_IN_USE_CODEX_DIR="$EMPTY_CODEX" WORKTREE_IN_USE_ANTIGRAVITY_DIR="$EMPTY_AGY" HOSTNAME="$HOST_NAME" \
  WORKTREE_REAP_PROC_ROOT="$PROC_MAT" WORKTREE_REAP_NOW="$NOW_BASE" \
  bash "$REAP" --no-log --no-pr-proof --no-cache --root "$ROOT_MAT" --dry-run >/dev/null 2>&1
REAP_MAT_LWF="$(latest_run)"
MAN_MAT_LWF="$TEST_TMPDIR/man-matrix-lwf.jsonl"
WORKTREE_REAP_SCRIPTS="$FAIL_LW_SCRIPTS" CLAUDE_CONFIG_DIR="$CFG_MAT" WORKTREE_IN_USE_CLAUDE_DIR="$CFG_MAT" \
  WORKTREE_IN_USE_CODEX_DIR="$EMPTY_CODEX" WORKTREE_IN_USE_ANTIGRAVITY_DIR="$EMPTY_AGY" HOSTNAME="$HOST_NAME" \
  WORKTREE_REAP_PROC_ROOT="$PROC_MAT" WORKTREE_REAP_NOW="$NOW_BASE" \
  bash "$CLEANUP" --no-log --no-pr-proof --root "$ROOT_MAT" --dry-run --manifest "$MAN_MAT_LWF" >/dev/null 2>&1
r_lwf="$(jq -rs '.[] | select(.type=="worktree" and (.path|endswith("/m-landed-stale-lock"))) | "\(.verdict) \(.reason)"' "$REAP_MAT_LWF")"
c_lwf="$(jq -rs '.[] | select(.type=="manifest" and (.path|endswith("/m-landed-stale-lock"))) | "\(.verdict) \(.reason)"' "$MAN_MAT_LWF")"
assert_eq "rubric matrix (landed-work-failed): reap and cleanup agree" "$r_lwf" "$c_lwf"
assert_eq "rubric matrix (landed-work-failed): verdict is keep landed-work-failed" "keep landed-work-failed" "$c_lwf"

[[ $FAILED -eq 0 ]] || exit 1
