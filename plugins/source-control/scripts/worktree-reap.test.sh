#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REAP="$SCRIPT_DIR/worktree-reap.sh"

FAILED=0
# shellcheck disable=SC2034
CASE_NUM=0
# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"

is_windows=false
case "$(uname -s 2>/dev/null || true)" in
  MINGW* | MSYS* | CYGWIN*)
    is_windows=true
    export MSYS="winsymlinks:nativestrict${MSYS:+ $MSYS}"
    ;;
  *) ;;
esac

command -v git >/dev/null 2>&1 || skip_suite "git not available"
command -v jq >/dev/null 2>&1 || skip_suite "jq not installed"

TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT
export XDG_STATE_HOME="$TEST_TMPDIR/state"
RUNS="$XDG_STATE_HOME/worktree-reap/runs"

OLD_TS=1700000000
NOW_TS=$((OLD_TS + 72 * 3600))

latest_run() { find "$RUNS" -maxdepth 1 -type f -name '*.jsonl' 2>/dev/null | sort | tail -n 1; }
row() {
  jq -rs --arg p "${2#/}" '.[] | select(.type == "worktree" and (.path | endswith("/" + $p)))
    | "\(.verdict) \(.reason) \(.outcome)"' "$1"
}
wt_lines() { jq -s '[.[] | select(.type == "worktree")] | length' "$1"; }
lock_fd8() {
  if command -v flock >/dev/null 2>&1; then
    flock -n 8
  else
    perl -MFcntl=:flock -e 'open(my $fh, ">&=", 8) or exit 2; flock($fh, LOCK_EX | LOCK_NB) or exit 1'
  fi
}

assert_dir_exists() {
  local label="$1" path="$2"
  if [[ -d "$path" ]]; then
    pass "$label"
  else
    _fail_with "$label" "expected directory $path"
  fi
}

assert_dir_absent() {
  local label="$1" path="$2"
  if [[ ! -e "$path" ]]; then
    pass "$label"
  else
    _fail_with "$label" "expected absent, found $path"
  fi
}

mkrepo_with_origin() {
  local origin work
  origin="$(mktemp -d "$TEST_TMPDIR/originXXXXXX")"
  work="$(mktemp -d "$TEST_TMPDIR/workXXXXXX")"
  {
    git init -q --bare -b main "$origin"
    git init -q -b main "$work"
    git -C "$work" config user.email t@t.t
    git -C "$work" config user.name t
    git -C "$work" config commit.gpgsign false
    printf 'seed\n' >"$work/README.md"
    git -C "$work" add README.md
    GIT_AUTHOR_DATE="@$OLD_TS +0000" GIT_COMMITTER_DATE="@$OLD_TS +0000" \
      git -C "$work" commit -qm init
    git -C "$work" remote add origin "$origin"
    git -C "$work" push -q -u origin main
    git -C "$work" remote set-head origin main
  } >/dev/null 2>&1
  printf '%s\t%s' "$work" "$origin"
}

commit_at() {
  local dir="$1" file="$2" content="$3" msg="$4" ts="$5"
  printf '%s\n' "$content" >"$dir/$file"
  git -C "$dir" add "$file" >/dev/null 2>&1
  GIT_AUTHOR_DATE="@$ts +0000" GIT_COMMITTER_DATE="@$ts +0000" \
    git -C "$dir" commit -qm "$msg" >/dev/null 2>&1
}

PROC_OK="$TEST_TMPDIR/proc-ok"
mkdir -p "$PROC_OK/9999/fd"
ln -s /tmp "$PROC_OK/9999/cwd"

CFG="$TEST_TMPDIR/claude-cfg"
mkdir -p "$CFG/projects/-proj" "$CFG/sessions" "$CFG/plugins"
HOST_NAME="reaphost"
make_lock_reason() {
  HOSTNAME="$HOST_NAME" bash -c 'source "$1"; worktree_lock_reason worktree-create.sh "$2"' \
    _ "$SCRIPT_DIR/lib/worktree-facts.sh" "$1"
}

IFS=$'\t' read -r REPO ORIGIN <<<"$(mkrepo_with_origin)"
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

git -C "$REPO" worktree add -q --no-track -b feat/reasonless "$ROOT1/wt-reasonless" origin/main >/dev/null 2>&1
touch -d "@$OLD_TS" "$ROOT1/wt-reasonless/.git"
git -C "$REPO" worktree lock "$ROOT1/wt-reasonless"

IFS=$'\t' read -r REPO2 _ORIGIN2 <<<"$(mkrepo_with_origin)"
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
ROOT1_PHYS="$(physical_dir "$ROOT1")"
cat >"$CFG/plugins/installed_plugins.json" <<EOF
{
  "plugins": {
    "source-control@melodic-software": [
      {"scope": "project", "projectPath": "$WT1_PHYS", "installPath": "/tmp/p1"},
      {"scope": "local", "projectPath": "$WT1_PHYS", "installPath": "/tmp/p2"}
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

WRAP_SCRIPTS="$TEST_TMPDIR/wrap-scripts"
STALE_LOG="$TEST_TMPDIR/stale-calls.log"
mkdir -p "$WRAP_SCRIPTS/lib" "$TEST_TMPDIR/lib"
cp -p "$SCRIPT_DIR/lib/worktree-facts.sh" "$WRAP_SCRIPTS/lib/"
cp -p "$SCRIPT_DIR/../lib/gh.sh" "$TEST_TMPDIR/lib/"
cp -p "$SCRIPT_DIR/landed-work.sh" "$SCRIPT_DIR/worktree-root-resolve.sh" \
  "$SCRIPT_DIR/worktree-root-legacy.sh" "$SCRIPT_DIR/worktree-include.sh" "$SCRIPT_DIR/worktree-held-files.sh" "$SCRIPT_DIR/reap-stale-plugin-records.sh" "$WRAP_SCRIPTS/"
cat >"$WRAP_SCRIPTS/worktree-claim.sh" <<EOF
#!/usr/bin/env bash
if [[ "\${1:-}" == stale ]]; then
  printf '%s\n' "\$*" >>"$STALE_LOG"
fi
exec bash "$SCRIPT_DIR/worktree-claim.sh" "\$@"
EOF
chmod +x "$WRAP_SCRIPTS/worktree-claim.sh"
REAP_LOG="$TEST_TMPDIR/reap-calls.log"
: >"$REAP_LOG"
for helper in reap-project-plugin-records.sh reap-orphaned-plugin-records.sh; do
  cat >"$WRAP_SCRIPTS/$helper" <<EOF
#!/usr/bin/env bash
printf '%s %s\n' "$helper" "\$*" >>"$REAP_LOG"
EOF
  chmod +x "$WRAP_SCRIPTS/$helper"
done

: >"$STALE_LOG"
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
assert_contains "dry-run discovers root1 and includeIf root2" "$OUT" "$(physical_dir "$ROOT2")"
assert_contains "dry-run proposes --no-track FF worktree 1" "$OUT" "would remove $WT1_PHYS"
assert_contains "dry-run counts BOTH project and local plugin records (2)" "$OUT" "leaves 2 project/local-scope plugin record(s)"
assert_contains "dry-run proposes worktree under includeIf root2" "$OUT" "would remove $(physical_dir "$ROOT2/wt-chez")"
assert_contains "dry-run skips detached HEAD cleanly" "$OUT" "detached=1"
assert_contains "dry-run skips untracked-dirty worktree" "$OUT" "skip dirty"
assert_contains "dry-run routes a carried worktree with no manifest to review" "$OUT" "skip no-manifest"
assert_contains "dry-run skips reasonless lock as live-lock" "$OUT" "skip live-lock"
assert_eq "dry-run: 4 locked candidates (3 stale + 1 reasonless) make exactly 1 stale --batch call (vs 4 in old reap.sh)" \
  "1" "$(wc -l <"$STALE_LOG" | tr -d ' ')"
assert_contains "dry-run stale call uses --batch" "$(cat "$STALE_LOG")" "stale --batch"

cat >"$CFG/settings.json" <<'EOF'
{"pluginConfigs":{"source-control@melodic-software":{"options":{"worktree_reap_after_hours":100}}}}
EOF
OUT_SETTINGS="$(
  GIT_CONFIG_GLOBAL="$GCFG" GIT_CONFIG_NOSYSTEM=1 \
    CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" \
    WORKTREE_REAP_PROC_ROOT="$PROC_OK" WORKTREE_REAP_NOW="$NOW_TS" \
    bash "$REAP" --dry-run --no-log --no-pr-proof 2>&1
)"
assert_contains "settings.json pluginConfigs sets reap age to 100h" "$OUT_SETTINGS" "reap age 100 h"
assert_contains "100h threshold skips 72h worktrees as under-age" "$OUT_SETTINGS" "would remove 0 worktrees"

OUT_ENV="$(
  GIT_CONFIG_GLOBAL="$GCFG" GIT_CONFIG_NOSYSTEM=1 \
    CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" \
    CLAUDE_PLUGIN_OPTION_WORKTREE_REAP_AFTER_HOURS=24 \
    WORKTREE_REAP_PROC_ROOT="$PROC_OK" WORKTREE_REAP_NOW="$NOW_TS" \
    bash "$REAP" --dry-run --no-log --no-pr-proof 2>&1
)"
assert_contains "CLAUDE_PLUGIN_OPTION_WORKTREE_REAP_AFTER_HOURS overrides settings.json" "$OUT_ENV" "reap age 24 h"

OUT_CLI="$(
  GIT_CONFIG_GLOBAL="$GCFG" GIT_CONFIG_NOSYSTEM=1 \
    CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" \
    CLAUDE_PLUGIN_OPTION_WORKTREE_REAP_AFTER_HOURS=24 \
    WORKTREE_REAP_PROC_ROOT="$PROC_OK" WORKTREE_REAP_NOW="$NOW_TS" \
    bash "$REAP" --dry-run --no-log --no-pr-proof --reap-after-hours 12 2>&1
)"
assert_contains "CLI --reap-after-hours overrides env and settings.json" "$OUT_CLI" "reap age 12 h"
rm -f "$CFG/settings.json"

: >"$STALE_LOG"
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
assert_dir_absent "live reap removed wt-notrack-2" "$ROOT1/wt-notrack-2"
assert_dir_absent "live reap removed wt-notrack-3" "$ROOT1/wt-notrack-3"
assert_dir_absent "live reap removed includeIf root2 wt-chez" "$ROOT2/wt-chez"
assert_dir_exists "live reap kept detached worktree" "$ROOT1/wt-detached"
assert_dir_exists "live reap kept untracked-dirty worktree" "$ROOT1/wt-dirty"
assert_dir_exists "live reap kept carried-file-diff worktree" "$ROOT1/wt-carried"
assert_dir_exists "live reap kept reasonless-locked worktree" "$ROOT1/wt-reasonless"
assert_contains "live reap reports 4 removed worktrees" "$OUT_LIVE" "removed 4 worktrees"
assert_contains "live reap reaps the 2 project/local plugin records" "$OUT_LIVE" "reaped its 2 project/local-scope plugin record(s)"
assert_contains "the records are reaped before the worktree goes" "$(cat "$REAP_LOG")" "reap-project-plugin-records.sh --worktree-path $WT1_PHYS"
assert_contains "a stale record the next session start recreates is reaped" "$(cat "$REAP_LOG")" "reap-orphaned-plugin-records.sh --remove-on-failure $ROOT1_PHYS/gone-eligible"
assert_not_contains "a plugin not held at user scope is not reaped" "$(cat "$REAP_LOG")" "gone-unheld"
assert_contains "a plugin not held at user scope is reported" "$OUT_LIVE" "stale plugin records kept for $ROOT1_PHYS/gone-unheld"
assert_not_contains "a path under no worktree root is left alone" "$(cat "$REAP_LOG")" "no-root"
assert_eq "live reap: 1 batch call + 3 survivor pre-unlock re-checks = 4 calls (not 2*4=8)" \
  "4" "$(wc -l <"$STALE_LOG" | tr -d ' ')"

IFS=$'\t' read -r REPO_DOWN _ORIGIN_DOWN <<<"$(mkrepo_with_origin)"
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

IFS=$'\t' read -r REPO_PROC _ORIGIN_PROC <<<"$(mkrepo_with_origin)"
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
OUT_EMPTY="$(
  CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" \
    WORKTREE_REAP_PROC_ROOT="$PROC_EMPTY" WORKTREE_REAP_NOW="$NOW_TS" \
    bash "$REAP" --root "$ROOT_PROC" --no-log --no-pr-proof 2>&1
)"
assert_contains "unreadable/empty /proc fails closed with process-scan skip" "$OUT_EMPTY" "process-scan=1"
assert_dir_exists "worktree survives unreadable /proc" "$ROOT_PROC/wt-held"

IFS=$'\t' read -r REPO_ROLL _ORIGIN_ROLL <<<"$(mkrepo_with_origin)"
ROOT_ROLL="$TEST_TMPDIR/root-roll"
mkdir -p "$ROOT_ROLL"
git -C "$REPO_ROLL" worktree add -q --no-track -b feat/roll "$ROOT_ROLL/wt-roll" origin/main >/dev/null 2>&1
touch -d "@$OLD_TS" "$ROOT_ROLL/wt-roll/.git"
ROLL_REASON="$(make_lock_reason "roll-stale")"
git -C "$REPO_ROLL" worktree lock --reason "$ROLL_REASON" "$ROOT_ROLL/wt-roll"

FAIL_RM_BIN="$TEST_TMPDIR/fail-rm-bin"
mkdir -p "$FAIL_RM_BIN"
REAL_GIT="$(command -v git)"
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

IFS=$'\t' read -r REPO_RL1 _ORIGIN_RL1 <<<"$(mkrepo_with_origin)"
IFS=$'\t' read -r REPO_RL2 _ORIGIN_RL2 <<<"$(mkrepo_with_origin)"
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

IFS=$'\t' read -r REPO_CARRY _ORIGIN_CARRY <<<"$(mkrepo_with_origin)"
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

run_reap() {
  CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" \
    WORKTREE_REAP_PROC_ROOT="$PROC_OK" WORKTREE_REAP_NOW="$NOW_TS" \
    bash "$REAP" --no-log --no-pr-proof "$@" >/dev/null 2>&1
  latest_run
}

assert_eq "record: dry run writes one line per examined worktree (8)" "8" "$(wt_lines "$RUN_DRY")"
assert_eq "record: dry run records 4 would-remove outcomes" "4" \
  "$(jq -s '[.[] | select(.outcome == "would-remove")] | length' "$RUN_DRY")"
assert_eq "record: a carried worktree with no manifest is review" "review no-manifest kept" "$(row "$RUN_DRY" /wt-carried)"
assert_eq "record: a no-manifest row records its held-file age" "number" \
  "$(jq -rs '.[] | select(.type == "worktree" and (.path | endswith("/wt-carried"))) | .facts["worktree-held-files"].held_age_days | tonumber | type' "$RUN_DRY")"
assert_eq "record: workspace-down records the repo's worktree" "keep workspace-down kept" "$(row "$RUN_DOWN" /wt-down)"
assert_eq "record: a failed remove records its outcome" "remove landed remove-failed" "$(row "$RUN_ROLL" /wt-roll)"
assert_eq "record: the run line closes the file" "run" "$(tail -n 1 "$RUN_DRY" | jq -r .type)"

IFS=$'\t' read -r REPO_FF _ORIGIN_FF <<<"$(mkrepo_with_origin)"
ROOT_FF="$TEST_TMPDIR/root-ff"
mkdir -p "$ROOT_FF"
git -C "$REPO_FF" worktree add -q --no-track -b feat/ff "$ROOT_FF/wt-ff" origin/main >/dev/null 2>&1
git -C "$REPO_FF" remote set-url origin "$TEST_TMPDIR/no-such-origin"
RUN_FF="$(run_reap --root "$ROOT_FF")"
assert_eq "record: a failed fetch records the repo's worktree" "keep fetch-failed kept" "$(row "$RUN_FF" /wt-ff)"

IFS=$'\t' read -r REPO_MISS _ORIGIN_MISS <<<"$(mkrepo_with_origin)"
ROOT_MISS="$TEST_TMPDIR/root-miss"
mkdir -p "$ROOT_MISS"
git -C "$REPO_MISS" worktree add -q --no-track -b feat/miss "$ROOT_MISS/wt-miss" origin/main >/dev/null 2>&1
git -C "$REPO_MISS" worktree add -q --no-track -b feat/present "$ROOT_MISS/wt-present" origin/main >/dev/null 2>&1
rm -rf "${ROOT_MISS:?}/wt-miss"
RUN_MISS="$(run_reap --root "$ROOT_MISS" --dry-run)"
assert_eq "record: a missing directory is keep missing" "keep missing kept" "$(row "$RUN_MISS" /wt-miss)"

IFS=$'\t' read -r REPO_ST _ORIGIN_ST <<<"$(mkrepo_with_origin)"
ROOT_ST="$TEST_TMPDIR/root-st"
mkdir -p "$ROOT_ST"
git -C "$REPO_ST" worktree add -q --no-track -b feat/st "$ROOT_ST/wt-st" origin/main >/dev/null 2>&1
commit_at "$ROOT_ST/wt-st" "st.txt" "st" "st" "$OLD_TS"
touch -d "@$OLD_TS" "$ROOT_ST/wt-st/.git"
RUN_ST="$(run_reap --root "$ROOT_ST" --dry-run)"
assert_eq "record: stranded work is review" "review stranded kept" "$(row "$RUN_ST" /wt-st)"

WEIRD_SCRIPTS="$TEST_TMPDIR/weird-scripts"
mkdir -p "$WEIRD_SCRIPTS/lib"
cp -p "$SCRIPT_DIR/lib/worktree-facts.sh" "$WEIRD_SCRIPTS/lib/"
cp -p "$SCRIPT_DIR/worktree-root-resolve.sh" "$SCRIPT_DIR/worktree-root-legacy.sh" \
  "$SCRIPT_DIR/worktree-include.sh" "$SCRIPT_DIR/worktree-claim.sh" "$SCRIPT_DIR/worktree-held-files.sh" "$WEIRD_SCRIPTS/"
cat >"$WEIRD_SCRIPTS/landed-work.sh" <<EOF
#!/usr/bin/env bash
bash "$SCRIPT_DIR/landed-work.sh" "\$@" | awk 'BEGIN { FS = OFS = "\t" } NR > 1 { \$14 = "weird" } { print }'
exit "\${PIPESTATUS[0]}"
EOF
RUN_WEIRD="$(WORKTREE_REAP_SCRIPTS="$WEIRD_SCRIPTS" run_reap --root "$ROOT_ST" --dry-run)"
assert_eq "record: a fact value no case names is keep unknown" "keep unknown kept" "$(row "$RUN_WEIRD" /wt-st)"

IFS=$'\t' read -r REPO_OK _ORIGIN_OK <<<"$(mkrepo_with_origin)"
ROOT_OK="$TEST_TMPDIR/root-ok"
mkdir -p "$ROOT_OK"
git -C "$REPO_OK" worktree add -q -b feat/ok "$ROOT_OK/wt-ok" origin/main >/dev/null 2>&1
commit_at "$ROOT_OK/wt-ok" "ok.txt" "ok" "ok" "$OLD_TS"
{
  git -C "$ROOT_OK/wt-ok" push -q -u origin feat/ok
  git -C "$ROOT_OK/wt-ok" push -q origin HEAD:refs/heads/keep-ok
  git -C "$REPO_OK" push -q origin --delete feat/ok
} >/dev/null 2>&1
touch -d "@$OLD_TS" "$ROOT_OK/wt-ok/.git"
RUN_OK="$(run_reap --root "$ROOT_OK" --dry-run)"
assert_eq "record: a [gone] worktree whose commits a remote holds (risk ok) is removable" \
  "remove landed would-remove" "$(row "$RUN_OK" /wt-ok)"

ODD_SCRIPTS="$TEST_TMPDIR/odd-scripts"
mkdir -p "$ODD_SCRIPTS/lib"
cp -p "$SCRIPT_DIR/lib/worktree-facts.sh" "$ODD_SCRIPTS/lib/"
cp -p "$SCRIPT_DIR/worktree-root-resolve.sh" "$SCRIPT_DIR/worktree-root-legacy.sh" \
  "$SCRIPT_DIR/landed-work.sh" "$SCRIPT_DIR/worktree-claim.sh" "$SCRIPT_DIR/worktree-held-files.sh" "$ODD_SCRIPTS/"
printf '#!/usr/bin/env bash\nprintf '"'"'ODDSTATUS\\tx\\ty\\n'"'"'\nexit 1\n' >"$ODD_SCRIPTS/worktree-include.sh"
RUN_ODD="$(WORKTREE_REAP_SCRIPTS="$ODD_SCRIPTS" run_reap --root "$ROOT_OK" --dry-run)"
assert_eq "record: carried diff exit 1 with an unlisted status is keep carried-unreadable" \
  "keep carried-unreadable kept" "$(row "$RUN_ODD" /wt-ok)"

if $is_windows; then
  skip_case "record: a path holding a quote and a backslash: Windows file names cannot hold either"
else
  ROOT_Q="$TEST_TMPDIR/root-q"
  mkdir -p "$ROOT_Q"
  QNAME='wt-q"b\s' # portability-ok: a literal directory name, not a regex
  git -C "$REPO_ST" worktree add -q --no-track -b feat/q "$ROOT_Q/$QNAME" origin/main >/dev/null 2>&1
  touch -d "@$OLD_TS" "$ROOT_Q/$QNAME/.git"
  RUN_Q="$(run_reap --root "$ROOT_Q" --dry-run)"
  assert_eq "record: a path holding a quote and a backslash round-trips" "$ROOT_Q/$QNAME" \
    "$(jq -rs '.[] | select(.type == "worktree") | .path' "$RUN_Q" | sed "s|^$(physical_dir "$ROOT_Q")|$ROOT_Q|")"
fi

all_parse=yes
for f in "$RUNS"/*.jsonl; do
  jq -s . "$f" >/dev/null 2>&1 || all_parse="no: $f"
done
assert_eq "record: every run file parses as JSON lines" "yes" "$all_parse"

REVIEWS="$XDG_STATE_HOME/worktree-reap/reviews"
mkdir -p "$REVIEWS"
touch -d '15 days ago' "$RUNS/20200101T000000.000000Z.jsonl" "$REVIEWS/20200101T000000.000000Z.1.jsonl"
touch -d '13 days ago' "$RUNS/20200102T000000.000000Z.jsonl"
run_reap --root "$ROOT_MISS" --dry-run >/dev/null
assert_eq "record: a 15-day-old run file is deleted" "no" "$([[ -e "$RUNS/20200101T000000.000000Z.jsonl" ]] && echo yes || echo no)"
assert_eq "record: a 15-day-old review file is deleted" "no" "$([[ -e "$REVIEWS/20200101T000000.000000Z.1.jsonl" ]] && echo yes || echo no)"
assert_eq "record: a 13-day-old run file is kept" "yes" "$([[ -e "$RUNS/20200102T000000.000000Z.jsonl" ]] && echo yes || echo no)"

BEFORE_NOROOT="$(latest_run)"
bash "$REAP" --no-log --root "$TEST_TMPDIR/no-such-root" >/dev/null 2>&1
assert_eq "record: a run with no resolvable root writes no run file" "$BEFORE_NOROOT" "$(latest_run)"
: >"$RUNS/20990101T000000.000000Z.jsonl"
UNFINISHED_OUT="$(bash "$REAP" --report 2>&1)"
assert_exit "record: --report on a run file with no run line exits 1" 1 "$?"
assert_contains "record: --report names an unfinished run" "$UNFINISHED_OUT" "run did not finish"
rm -f "$RUNS/20990101T000000.000000Z.jsonl"

REPORT_OUT="$(bash "$REAP" --report "$RUN_DRY" 2>&1)"
assert_eq "record: report verdict counts equal the record's" \
  "verdicts: $(jq -rs '[.[] | select(.type == "worktree")] | group_by(.verdict) | map("\(.[0].verdict)=\(length)") | join(" ")' "$RUN_DRY")" \
  "$(printf '%s\n' "$REPORT_OUT" | head -n 1)"
assert_contains "record: report keeps the closing total wording" "$REPORT_OUT" "would remove 4 worktrees"

mkdir -p "$REPO_MISS/.work/old-item" "$REPO_MISS/.work/fresh-item"
printf 'old\n' >"$REPO_MISS/.work/old-item/notes.md"
printf 'new\n' >"$REPO_MISS/.work/fresh-item/notes.md"
touch -d '31 days ago' "$REPO_MISS/.work/old-item/notes.md" "$REPO_MISS/.work/old-item"
RUN_WORK="$(run_reap --root "$ROOT_MISS" --dry-run)"
STALE_WORK="$(tail -n 1 "$RUN_WORK" | jq -r '.stale_work[].path')"
assert_contains "report: a .work item with no file modified in 30 days is listed" "$STALE_WORK" "/.work/old-item"
assert_not_contains "report: a .work item with a fresh file is not listed" "$STALE_WORK" "fresh-item"
assert_eq "report: the run line names every phase" "carried,fetch,held-files,landed-work,remove,stale" \
  "$(tail -n 1 "$RUN_WORK" | jq -r '.phases_ms | keys | join(",")')"
assert_eq "report: phase times are integers" "true" \
  "$(tail -n 1 "$RUN_WORK" | jq '[.phases_ms[] | type == "number" and . == floor] | all')"
LOCALES="$(locale -a 2>/dev/null)"
if grep -qix 'de_DE.utf8' <<<"$LOCALES"; then
  RUN_DE="$(LC_ALL=de_DE.UTF-8 run_reap --root "$ROOT_MISS" --dry-run)"
  assert_eq "report: phase times stay integers under a comma-decimal locale" "true" \
    "$(tail -n 1 "$RUN_DE" | jq '[.phases_ms[] | type == "number" and . == floor] | all')"
fi
REPORT_WORK="$(bash "$REAP" --report "$RUN_WORK" 2>&1)"
assert_contains "report: prints the stale .work items" "$REPORT_WORK" "stale .work: 1 item(s)"
assert_contains "report: prints the phase times" "$REPORT_WORK" "phases: fetch="

landed_root() {
  local root="$TEST_TMPDIR/$1" repo
  IFS=$'\t' read -r repo _ <<<"$(mkrepo_with_origin)"
  mkdir -p "$root"
  git -C "$repo" worktree add -q --no-track -b "feat/$1" "$root/wt" origin/main >/dev/null 2>&1
  touch -d "@$OLD_TS" "$root/wt/.git"
  printf '%s' "$repo"
}
reap_env() {
  CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" WORKTREE_REAP_NOW="$NOW_TS" "$@"
}

ROOT_WIN="$TEST_TMPDIR/root-win"
landed_root root-win >/dev/null
win_shim() {
  local dir="$TEST_TMPDIR/win-shim-$1"
  mkdir -p "$dir"
  printf '#!/usr/bin/env bash\necho %s\n' "$1" >"$dir/uname"
  printf '#!/usr/bin/env bash\nprintf %%s %q\n' "$2" >"$dir/powershell.exe"
  # shellcheck disable=SC2016 # the shim's own expansion
  $is_windows || printf '#!/usr/bin/env bash\nprintf "%%s\\n" "${@: -1}"\n' >"$dir/cygpath"
  chmod +x "$dir"/*
  printf '%s' "$dir"
}
for os in MINGW64_NT-10.0-26100 MSYS_NT-10.0-26100 CYGWIN_NT-10.0-26100; do
  shim="$(win_shim "$os" '')"
  BEFORE_WIN="$(latest_run)"
  WIN_ERR="$(reap_env env PATH="$shim:$PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
    bash "$REAP" --root "$ROOT_WIN" --log "$TEST_TMPDIR/win-$os.log" --no-pr-proof 2>&1 >/dev/null)"
  assert_exit "Windows bash ($os): a reap whose process query reads no process refuses with exit 3" 3 "$?"
  assert_contains "Windows bash ($os): the refusal names why on stderr" "$WIN_ERR" "cannot see native Windows processes"
  assert_eq "Windows bash ($os): the refusal writes no run file" "$BEFORE_WIN" "$(latest_run)"
  assert_file_absent "Windows bash ($os): the refusal opens no log" "$TEST_TMPDIR/win-$os.log"
done
assert_dir_exists "Windows bash: the refused reap leaves the landed worktree" "$ROOT_WIN/wt"
reap_env env PATH="$shim:$PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
  bash "$REAP" --root "$ROOT_WIN" --dry-run --no-log >/dev/null 2>&1
assert_exit "Windows bash: a dry run whose process query reads no process refuses with exit 3" 3 "$?"
WIN_REPORT="$(reap_env env PATH="$shim:$PATH" bash "$REAP" --report "$RUN_DRY" 2>&1)"
assert_contains "Windows bash: --report still prints a run's report" "$WIN_REPORT" "would remove 4 worktrees"

WIN_CAPTURE=$'C:\\WINDOWS\\system32\\sihost.exe\r\nsihost.exe\r\n' # portability-ok: a literal Windows path, not a regex
shim="$(win_shim MINGW64_NT-10.0-26100 "$WIN_CAPTURE")"
RUN_WIN_DRY="$(
  reap_env env PATH="$shim:$PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
    bash "$REAP" --root "$ROOT_WIN" --dry-run --no-log --no-pr-proof >/dev/null 2>&1
  latest_run
)"
assert_eq "Windows bash: with readable processes that name no worktree, a dry run proposes the landed worktree" \
  "remove landed would-remove" "$(row "$RUN_WIN_DRY" /root-win/wt)"
assert_dir_exists "Windows bash: the dry run renames nothing" "$ROOT_WIN/wt"

REPO_WIN_LOCK="$(landed_root root-win-lock)"
WIN_LOCK_REASON="$(make_lock_reason "win-stale")"
git -C "$REPO_WIN_LOCK" worktree lock --reason "$WIN_LOCK_REASON" "$TEST_TMPDIR/root-win-lock/wt"
NO_MOVE_BIN="$TEST_TMPDIR/no-move-bin"
mkdir -p "$NO_MOVE_BIN"
cat >"$NO_MOVE_BIN/git" <<EOF
#!/usr/bin/env bash
case " \$* " in
*" worktree move "*)
  echo "fatal: failed to move: Permission denied" >&2
  exit 128
  ;;
*) exec "$REAL_GIT" "\$@" ;;
esac
EOF
chmod +x "$NO_MOVE_BIN/git"
RUN_WIN_REFUSED="$(
  reap_env env PATH="$NO_MOVE_BIN:$shim:$PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
    bash "$REAP" --root "$TEST_TMPDIR/root-win-lock" --no-log --no-pr-proof >/dev/null 2>&1
  latest_run
)"
assert_eq "Windows bash: a refused rename keeps the worktree" "remove rename-refused kept" \
  "$(row "$RUN_WIN_REFUSED" /root-win-lock/wt)"
assert_dir_exists "Windows bash: the worktree whose rename was refused stays on disk" "$TEST_TMPDIR/root-win-lock/wt"
assert_contains "Windows bash: a refused rename restores the stale lock it lifted" \
  "$(git -C "$REPO_WIN_LOCK" worktree list --porcelain | awk -v RS= '/root-win-lock/')" "$WIN_LOCK_REASON"

REPO_WIN_STUCK="$(landed_root root-win-stuck)"
WIN_STUCK_REASON="$(make_lock_reason "win-stuck-stale")"
git -C "$REPO_WIN_STUCK" worktree lock --reason "$WIN_STUCK_REASON" "$TEST_TMPDIR/root-win-stuck/wt"
STUCK_BIN="$TEST_TMPDIR/stuck-bin"
mkdir -p "$STUCK_BIN"
cat >"$STUCK_BIN/git" <<EOF
#!/usr/bin/env bash
case " \$* " in
*" worktree remove "* | *" worktree move "*.reap-*" "?*)
  echo "fatal: simulated failure" >&2
  exit 128
  ;;
*) exec "$REAL_GIT" "\$@" ;;
esac
EOF
chmod +x "$STUCK_BIN/git"
OUT_WIN_STUCK="$(reap_env env PATH="$STUCK_BIN:$shim:$PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
  bash "$REAP" --root "$TEST_TMPDIR/root-win-stuck" --no-log --no-pr-proof 2>&1)"
STUCK_AT="$(git -C "$REPO_WIN_STUCK" worktree list --porcelain | awk -v RS= '/root-win-stuck/')"
assert_contains "Windows bash: a failed removal whose rename back fails names where the worktree was left" \
  "$OUT_WIN_STUCK" "left at $(physical_dir "$TEST_TMPDIR/root-win-stuck")/wt.reap-"
assert_contains "Windows bash: that renamed worktree gets back the stale lock the reap lifted" "$STUCK_AT" "$WIN_STUCK_REASON"

reap_env env PATH="$shim:$PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
  bash "$REAP" --root "$ROOT_WIN" --no-log --no-pr-proof >/dev/null 2>&1
assert_exit "Windows bash: a reap with readable processes exits 0" 0 "$?"
assert_eq "Windows bash: the reap removes the landed worktree through its rename" "remove landed removed" \
  "$(row "$(latest_run)" /root-win/wt)"
assert_eq "Windows bash: the reap leaves neither the worktree nor its renamed copy" "" \
  "$(find "$ROOT_WIN" -mindepth 1 -maxdepth 1 -print)"

start_holder() {
  local ps="$TEST_TMPDIR/holder-$1.ps1" ready="$TEST_TMPDIR/holder-$1.ready" i
  printf '%s\n' "\$ErrorActionPreference = 'Stop'" "$2" \
    "New-Item -ItemType File -Path '$(cygpath -w "$ready")' | Out-Null" \
    "\$end = (Get-Date).AddSeconds(120)" \
    "while (-not (Test-Path '$(cygpath -w "$TEST_TMPDIR/holder-$1.stop")') -and (Get-Date) -lt \$end) { Start-Sleep -Milliseconds 200 }" \
    >"$ps"
  powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$(cygpath -w "$ps")" "${@:3}" &
  HOLDER_PID=$!
  for ((i = 0; i < 300; i++)); do
    [[ -e "$ready" ]] && return 0
    sleep 0.1
  done
  return 1
}
stop_holder() {
  touch "$TEST_TMPDIR/holder-$1.stop"
  wait "$HOLDER_PID"
}
win_held_case() {
  local name="$1" what="$2" lines="$3" root="$TEST_TMPDIR/root-$1" run
  landed_root "root-$name" >/dev/null
  mkdir -p "$root/wt/sub"
  HOLD_WT="$(cygpath -w -l "$root/wt")" start_holder "$name" "$lines"
  assert_exit "native Windows ($what): the holder process takes its hold" 0 "$?"
  run="$(
    reap_env bash "$REAP" --root "$root" --no-log --no-pr-proof >/dev/null 2>&1
    latest_run
  )"
  assert_eq "native Windows ($what): the reap keeps the worktree" kept \
    "$(jq -rs '[.[] | select(.type == "worktree")] | .[0].outcome' "$run")"
  run="$(
    reap_env env WORKTREE_REAP_PROC_ROOT="$PROC_OK" bash "$REAP" --root "$root" --no-log --no-pr-proof >/dev/null 2>&1
    latest_run
  )"
  stop_holder "$name"
  assert_eq "native Windows ($what): with /proc showing nothing, the reap keeps the worktree because Windows refuses its rename" \
    "remove rename-refused kept" "$(row "$run" "/root-$name/wt")"
  assert_dir_exists "native Windows ($what): the held worktree stays on disk" "$root/wt"
}
if $is_windows; then
  # The holders read the worktree path from the environment, so their command lines do not name it.
  # shellcheck disable=SC2016 # PowerShell variables, not shell expansions
  win_held_case win-cwd "current directory at the worktree root" '[IO.Directory]::SetCurrentDirectory($env:HOLD_WT)'
  # shellcheck disable=SC2016
  win_held_case win-cwd-sub "current directory in a subdirectory" \
    '[IO.Directory]::SetCurrentDirectory((Join-Path $env:HOLD_WT "sub"))'
  # shellcheck disable=SC2016
  win_held_case win-handle "an open file handle" \
    '$held = [IO.File]::Open((Join-Path $env:HOLD_WT "README.md"), "Open", "Read", "ReadWrite")'

  landed_root root-win-cmdline >/dev/null
  ROOT_CMDLINE="$TEST_TMPDIR/root-win-cmdline"
  start_holder win-cmdline '' "$(cygpath -w -l "$ROOT_CMDLINE/wt")"
  assert_exit "native Windows (command line): the holder process starts" 0 "$?"
  RUN_CMDLINE="$(
    reap_env bash "$REAP" --root "$ROOT_CMDLINE" --dry-run --no-log --no-pr-proof >/dev/null 2>&1
    latest_run
  )"
  stop_holder win-cmdline
  assert_eq "native Windows (command line): Win32_Process shows a process naming the worktree, so a dry run keeps it" \
    "keep process-holds kept" "$(row "$RUN_CMDLINE" /root-win-cmdline/wt)"

  landed_root root-win-free >/dev/null
  reap_env bash "$REAP" --root "$TEST_TMPDIR/root-win-free" --no-log --no-pr-proof >/dev/null 2>&1
  assert_eq "native Windows: a landed worktree no process holds is removed" "remove landed removed" \
    "$(row "$(latest_run)" /root-win-free/wt)"
fi
assert_contains "--help keeps 'Windows bash', which the provisioning Windows runner checks before it runs the reap" "$(bash "$REAP" --help 2>&1)" "Windows bash"

mkdir -p "$TEST_TMPDIR/lone-reap"
cp -p "$REAP" "$TEST_TMPDIR/lone-reap/"
LONE_ERR="$(reap_env env WORKTREE_REAP_SCRIPTS="$SCRIPT_DIR" WORKTREE_REAP_PROC_ROOT="$PROC_HELD" \
  bash "$TEST_TMPDIR/lone-reap/worktree-reap.sh" --root "$ROOT_PROC" --no-log --no-pr-proof 2>&1 >/dev/null)"
assert_exit "a reap without lib/worktree-holders.sh beside it refuses with exit 2" 2 "$?"
assert_contains "the refusal names the missing holder library" "$LONE_ERR" "lib/worktree-holders.sh not found"
assert_dir_exists "the refused reap leaves the held worktree" "$ROOT_PROC/wt-held"

path_without() {
  local farm="$1" d f n
  local -a dirs files
  local -A skip=() have=()
  shift
  for n in "$@"; do skip[$n]=1; done
  mkdir -p "$farm"
  IFS=: read -ra dirs <<<"$PATH"
  for d in "${dirs[@]}"; do
    files=()
    for f in "$d"/*; do
      n="${f##*/}"
      n="${n,,}"
      n="${n%.exe}"
      [[ -f "$f" && -x "$f" && -z "${skip[$n]+x}" && -z "${have[$n]+x}" ]] || continue
      have[$n]=1
      files+=("$f")
    done
    ((${#files[@]})) && ln -s "${files[@]}" "$farm/"
  done
}
PS_PATH=""
$is_windows && PS_PATH=":$(dirname "$(command -v powershell.exe)")"
FARM="$TEST_TMPDIR/path-no-gnu"
path_without "$FARM" realpath timeout gtimeout flock powershell
NO_PRINTF="$TEST_TMPDIR/find-no-printf"
mkdir -p "$NO_PRINTF"
cat >"$NO_PRINTF/find" <<EOF
#!/usr/bin/env bash
for a in "\$@"; do [[ "\$a" == -printf ]] && { echo "find: -printf: unknown primary" >&2; exit 1; }; done
exec "$(command -v find)" "\$@"
EOF
chmod +x "$NO_PRINTF/find"
NO_GNU_PATH="$NO_PRINTF:$FARM$PS_PATH"

landed_root root-nognu >/dev/null
ROOT_NOGNU="$TEST_TMPDIR/root-nognu"
NOGNU_LOG="$TEST_TMPDIR/nognu.log"
OUT_NOGNU="$(reap_env env PATH="$NO_GNU_PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
  bash "$REAP" --root "$ROOT_NOGNU" --log "$NOGNU_LOG" --no-pr-proof 2>&1)"
assert_exit "no GNU tools: a reap through every fallback exits 0" 0 "$?"
NOGNU_FALLBACKS="find -printf: readlink,timeout: shell watchdog,flock: perl"
$is_windows || NOGNU_FALLBACKS="realpath -e: cd -P,$NOGNU_FALLBACKS"
assert_contains "no GNU tools: the run names each fallback it took" "$OUT_NOGNU" "tool fallbacks: $NOGNU_FALLBACKS"
assert_contains "no GNU tools: the cd -P fallback resolves the root" "$OUT_NOGNU" "roots $(physical_dir "$ROOT_NOGNU")"
assert_dir_absent "no GNU tools: the readlink scan sees /proc entries, so the landed worktree is removed" "$ROOT_NOGNU/wt"

PROC_NOGNU="$TEST_TMPDIR/proc-nognu"
landed_root root-nognu-held >/dev/null
ROOT_NOGNU_HELD="$TEST_TMPDIR/root-nognu-held"
mkdir -p "$PROC_NOGNU/4343"
ln -s "$(physical_dir "$ROOT_NOGNU_HELD/wt")" "$PROC_NOGNU/4343/cwd"
reap_env env PATH="$NO_GNU_PATH" WORKTREE_REAP_PROC_ROOT="$PROC_NOGNU" \
  bash "$REAP" --root "$ROOT_NOGNU_HELD" --no-log --no-pr-proof >/dev/null 2>&1
assert_eq "no GNU tools: the readlink scan finds a process holding the worktree" "keep process-holds kept" "$(row "$(latest_run)" /root-nognu-held/wt)"
assert_dir_exists "no GNU tools: the held worktree stays on disk" "$ROOT_NOGNU_HELD/wt"

OUT_NOGNU_LOCK="$(
  (
    exec 8>"$NOGNU_LOG.lock"
    lock_fd8
    reap_env env PATH="$NO_GNU_PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
      bash "$REAP" --root "$ROOT_NOGNU_HELD" --log "$NOGNU_LOG" --no-pr-proof 2>&1
  )
)"
assert_exit "no flock: perl's lock sees a held log lock and exits 0" 0 "$?"
assert_contains "no flock: perl's lock reports the other run" "$OUT_NOGNU_LOCK" "another reap run holds"

FARM_NOPERL="$TEST_TMPDIR/path-no-flock-perl"
path_without "$FARM_NOPERL" flock perl powershell
NOPERL_ERR="$(reap_env env PATH="$FARM_NOPERL$PS_PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
  bash "$REAP" --root "$ROOT_NOGNU_HELD" --log "$TEST_TMPDIR/noperl.log" --no-pr-proof 2>&1 >/dev/null)"
assert_exit "no flock or perl: --log refuses with exit 2" 2 "$?"
assert_contains "no flock or perl: the refusal names --no-log" "$NOPERL_ERR" "pass --no-log"
reap_env env PATH="$FARM_NOPERL$PS_PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
  bash "$REAP" --root "$ROOT_NOGNU_HELD" --no-log --dry-run --no-pr-proof >/dev/null 2>&1
assert_exit "no flock or perl: --no-log still runs" 0 "$?"

pid_gone() {
  local i s
  for ((i = 0; i < 20; i++)); do
    s="$(ps -o stat= -p "$1" 2>/dev/null)"
    [[ -z "$s" || "$s" == Z* ]] && return 0
    sleep 0.1
  done
  return 1
}
HANG_BIN="$TEST_TMPDIR/hang-fetch-bin"
HANG_PIDS="$TEST_TMPDIR/hang-fetch.pids"
mkdir -p "$HANG_BIN"
cat >"$HANG_BIN/git" <<EOF
#!/usr/bin/env bash
case " \$* " in
*" fetch "*)
  sleep 30 &
  echo \$! >>"$HANG_PIDS"
  wait
  ;;
*) exec "$REAL_GIT" "\$@" ;;
esac
EOF
chmod +x "$HANG_BIN/git"
landed_root root-hang >/dev/null
ROOT_HANG="$TEST_TMPDIR/root-hang"
for lane in "GNU timeout:$HANG_BIN:$PATH" "shell watchdog:$HANG_BIN:$NO_GNU_PATH"; do
  label="${lane%%:*}"
  BEFORE_HANG="$(latest_run)"
  t_start=$SECONDS
  RUN_HANG="$(
    reap_env env PATH="${lane#*:}" WORKTREE_REAP_PROC_ROOT="$PROC_OK" WORKTREE_REAP_FETCH_TIMEOUT=1 \
      bash "$REAP" --root "$ROOT_HANG" --no-log --no-pr-proof 2>&1 | cat >/dev/null
    latest_run
  )"
  assert_eq "$label: the run wrote its own run file" yes "$([[ "$RUN_HANG" != "$BEFORE_HANG" ]] && echo yes || echo no)"
  assert_eq "$label: a fetch past the timeout is fetch-failed" "keep fetch-failed kept" "$(row "$RUN_HANG" /root-hang/wt)"
  assert_eq "$label: the timeout ends the 30-second fetch within 15 seconds" yes "$( ((SECONDS - t_start < 15)) && echo yes || echo no)"
  assert_eq "$label: the timeout ends the fetch's child process" yes "$(pid_gone "$(tail -n 1 "$HANG_PIDS")" && echo yes || echo no)"
done
assert_dir_exists "a timed-out fetch leaves the worktree" "$ROOT_HANG/wt"

landed_root root-dog-lock >/dev/null
DOG_LOG="$TEST_TMPDIR/dog-lock.log"
for n in 1 2; do
  OUT_DOG="$(reap_env env PATH="$NO_GNU_PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" WORKTREE_REAP_FETCH_TIMEOUT=30 \
    bash "$REAP" --root "$TEST_TMPDIR/root-dog-lock" --log "$DOG_LOG" --no-pr-proof 2>&1)"
done
assert_not_contains "shell watchdog: a fetch that ends in time leaves no timer holding the log lock" "$OUT_DOG" "another reap run holds"
assert_not_contains "shell watchdog: ending the timer prints no job status" "$OUT_DOG" "Terminated"

if command -v timeout >/dev/null 2>&1 && script -qec true /dev/null >/dev/null 2>&1; then
  TTY_BIN="$TEST_TMPDIR/tty-fetch-bin"
  mkdir -p "$TTY_BIN"
  cat >"$TTY_BIN/git" <<EOF
#!/usr/bin/env bash
case " \$* " in
*" fetch "*) stty -F /dev/tty -echo; sleep 30 ;;
*) exec "$REAL_GIT" "\$@" ;;
esac
EOF
  chmod +x "$TTY_BIN/git"
  landed_root root-tty >/dev/null
  TTY_CMD="$(printf '%q ' env CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" WORKTREE_REAP_NOW="$NOW_TS" \
    PATH="$TTY_BIN:$NO_GNU_PATH" WORKTREE_REAP_PROC_ROOT="$PROC_OK" WORKTREE_REAP_FETCH_TIMEOUT=1 \
    bash "$REAP" --root "$TEST_TMPDIR/root-tty" --no-log --no-pr-proof)"
  timeout 20 script -qec "$TTY_CMD" /dev/null >/dev/null 2>&1
  assert_exit "shell watchdog: a fetch the terminal stopped still ends at the deadline" 0 "$?"
  assert_eq "shell watchdog: the stopped fetch is fetch-failed" "keep fetch-failed kept" "$(row "$(latest_run)" /root-tty/wt)"
else
  skip_case "no timeout or util-linux script for the terminal-stop case"
fi

CACHE_SCRIPTS="$TEST_TMPDIR/cache-scripts"
LW_LOG="$TEST_TMPDIR/cache-landed-work.log"
mkdir -p "$CACHE_SCRIPTS/lib"
cp -p "$SCRIPT_DIR/lib/worktree-facts.sh" "$CACHE_SCRIPTS/lib/"
cp -p "$SCRIPT_DIR/worktree-root-resolve.sh" "$SCRIPT_DIR/worktree-root-legacy.sh" "$SCRIPT_DIR/worktree-include.sh" \
  "$SCRIPT_DIR/worktree-claim.sh" "$SCRIPT_DIR/worktree-held-files.sh" "$SCRIPT_DIR/reap-stale-plugin-records.sh" "$CACHE_SCRIPTS/"
cat >"$CACHE_SCRIPTS/landed-work.sh" <<EOF
#!/usr/bin/env bash
for a in "\$@"; do [[ "\$a" == */wt-? ]] && printf '%s\n' "\${a##*/}" >>"$LW_LOG"; done
exec bash "$SCRIPT_DIR/landed-work.sh" "\$@"
EOF
: >"$LW_LOG"
IFS=$'\t' read -r REPO_CACHE _ORIGIN_CACHE <<<"$(mkrepo_with_origin)"
ROOT_CACHE="$TEST_TMPDIR/root-cache"
mkdir -p "$ROOT_CACHE"
for n in a b c; do
  git -C "$REPO_CACHE" worktree add -q --no-track -b "feat/cache-$n" "$ROOT_CACHE/wt-$n" origin/main >/dev/null 2>&1
  [[ "$n" == c ]] || commit_at "$ROOT_CACHE/wt-$n" "$n.txt" "$n" "$n" "$OLD_TS"
  touch -d "@$OLD_TS" "$ROOT_CACHE/wt-$n/.git"
done
printf 'staged\n' >"$ROOT_CACHE/wt-c/new.txt"
git -C "$ROOT_CACHE/wt-c" add new.txt
cache_rows() {
  jq -rs '[.[] | select(.type == "worktree")] | sort_by(.path) | map("\(.path | split("/") | last)=\(.verdict) \(.reason) \(.facts["worktree-reap"].cache // "full")") | join(",")' "$1"
}
lw_seen() { sort "$LW_LOG" | tr '\n' ' '; }

RUN_C1="$(WORKTREE_REAP_SCRIPTS="$CACHE_SCRIPTS" run_reap --root "$ROOT_CACHE" --dry-run)"
assert_eq "cache: the first run checks every worktree in full" \
  "wt-a=review stranded full,wt-b=review stranded full,wt-c=keep dirty full" "$(cache_rows "$RUN_C1")"
: >"$LW_LOG"
RUN_C2="$(WORKTREE_REAP_SCRIPTS="$CACHE_SCRIPTS" run_reap --root "$ROOT_CACHE" --dry-run)"
assert_eq "cache: a second run over unchanged worktrees reuses every verdict" \
  "wt-a=review stranded hit,wt-b=review stranded hit,wt-c=keep dirty hit" "$(cache_rows "$RUN_C2")"
assert_eq "cache: a reused verdict runs no landed-work.sh" "" "$(lw_seen)"
assert_eq "cache: the run line counts the reused verdicts" "3" "$(tail -n 1 "$RUN_C2" | jq -r .cached)"
assert_eq "cache: a reused row names the run file that holds its full facts" "${RUN_C1##*/}" \
  "$(jq -rs '.[] | select(.type == "worktree" and (.path | endswith("/wt-a"))) | .facts["worktree-reap"].cached_from' "$RUN_C2")"
assert_contains "cache: the report names the reused verdicts" "$(bash "$REAP" --report "$RUN_C2" 2>&1)" "cached verdicts: 3 of 3"
RUN_CFULL="$(WORKTREE_REAP_SCRIPTS="$CACHE_SCRIPTS" run_reap --root "$ROOT_CACHE" --dry-run --no-cache)"
assert_eq "cache: --no-cache reaches the verdicts the cache reused" \
  "$(cache_rows "$RUN_C2" | sed 's/ hit/ full/g')" "$(cache_rows "$RUN_CFULL")"

git -C "$ROOT_CACHE/wt-b" reset -q --soft origin/main
git -C "$ROOT_CACHE/wt-c" rm -q --cached new.txt
rm -f "$ROOT_CACHE/wt-c/new.txt"
: >"$LW_LOG"
RUN_C3="$(WORKTREE_REAP_SCRIPTS="$CACHE_SCRIPTS" run_reap --root "$ROOT_CACHE" --dry-run)"
assert_eq "cache: a moved HEAD or a changed index gets a fresh verdict; an unchanged worktree keeps its cached one" \
  "wt-a=review stranded hit,wt-b=keep dirty full,wt-c=remove landed full" "$(cache_rows "$RUN_C3")"
assert_eq "cache: landed-work.sh runs only for the changed worktrees" "wt-b wt-c " "$(lw_seen)"

git -C "$ROOT_CACHE/wt-a" push -q origin HEAD:main >/dev/null 2>&1
: >"$LW_LOG"
RUN_C4="$(WORKTREE_REAP_SCRIPTS="$CACHE_SCRIPTS" run_reap --root "$ROOT_CACHE" --dry-run)"
assert_eq "cache: a stranded verdict is checked in full once the remote refs change" \
  "wt-a=remove landed full,wt-b=keep dirty hit,wt-c=remove landed full" "$(cache_rows "$RUN_C4")"

: >"$LW_LOG"
CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" WORKTREE_REAP_SCRIPTS="$CACHE_SCRIPTS" \
  WORKTREE_REAP_PROC_ROOT="$PROC_OK" WORKTREE_REAP_NOW="$((NOW_TS + 8 * 86400))" \
  bash "$REAP" --root "$ROOT_CACHE" --dry-run --no-log --no-pr-proof >/dev/null 2>&1
assert_eq "cache: a verdict older than 7 days is checked in full" \
  "wt-b=keep dirty full" "$(cache_rows "$(latest_run)" | tr ',' '\n' | grep '^wt-b=')"

IFS=$'\t' read -r REPO_HOLD _ORIGIN_HOLD <<<"$(mkrepo_with_origin)"
printf '.work/\nnode_modules/\n__pycache__/\ndist/\nscratch/\n*.local\n.claude/settings.local.json\n' >"$REPO_HOLD/.gitignore"
mkdir -p "$REPO_HOLD/docs/conventions"
printf 'worktree_regenerable_folders:\n  - scratch\n  - "*"\n' >"$REPO_HOLD/docs/conventions/source-control.yaml"
git -C "$REPO_HOLD" add .gitignore docs/conventions/source-control.yaml
GIT_AUTHOR_DATE="@$OLD_TS +0000" GIT_COMMITTER_DATE="@$OLD_TS +0000" git -C "$REPO_HOLD" commit -qm ignore
git -C "$REPO_HOLD" push -q origin main >/dev/null 2>&1
printf 'same\n' >"$REPO_HOLD/settings.local"
OLD_NOTE="$TEST_TMPDIR/old-note.md"
printf 'old note\n' >"$OLD_NOTE"
touch -d "@$OLD_TS" "$OLD_NOTE"
ROOT_HOLD="$TEST_TMPDIR/root-hold"
mkdir -p "$ROOT_HOLD"
hold_wt() {
  local n="$1" wt="$ROOT_HOLD/wt-$1"
  git -C "$REPO_HOLD" worktree add -q -b "feat/hold-$n" "$wt" origin/main >/dev/null 2>&1
  commit_at "$wt" "$n.txt" "$n" "$n" "$OLD_TS"
  {
    git -C "$wt" push -q -u origin "feat/hold-$n"
    git -C "$wt" push -q origin "HEAD:refs/heads/keep-hold-$n"
    git -C "$REPO_HOLD" push -q origin --delete "feat/hold-$n"
  } >/dev/null 2>&1
  touch -d "@$OLD_TS" "$wt/.git"
}
for n in plan cp regen same unread recheck scratch; do hold_wt "$n"; done
mkdir -p "$ROOT_HOLD/wt-plan/.work" "$ROOT_HOLD/wt-cp/.work" "$ROOT_HOLD/wt-regen/node_modules/x" \
  "$ROOT_HOLD/wt-regen/pkg/__pycache__" "$ROOT_HOLD/wt-regen/dist" "$ROOT_HOLD/wt-regen/.claude" "$ROOT_HOLD/wt-recheck/.work"
printf 'plan\n' >"$ROOT_HOLD/wt-plan/.work/PLAN.md"
cp -p "$OLD_NOTE" "$ROOT_HOLD/wt-cp/.work/note.md"
printf 'dep\n' >"$ROOT_HOLD/wt-regen/node_modules/x/index.js"
printf 'pyc\n' >"$ROOT_HOLD/wt-regen/pkg/__pycache__/m.pyc"
printf 'bundle\n' >"$ROOT_HOLD/wt-regen/dist/app.js"
printf '{"permissions":{"allow":["Bash(ls)"]}}\n' >"$ROOT_HOLD/wt-regen/.claude/settings.local.json"
printf 'same\n' >"$ROOT_HOLD/wt-same/settings.local"
mkdir -p "$ROOT_HOLD/wt-scratch/scratch"
printf 'tmp\n' >"$ROOT_HOLD/wt-scratch/scratch/out.txt"

HELD="$SCRIPT_DIR/worktree-held-files.sh"
assert_eq "held files: a plan written after creation is listed" ".work/PLAN.md" "$(bash "$HELD" "$ROOT_HOLD/wt-plan")"
held_rc=0
bash "$HELD" "$ROOT_HOLD/wt-regen" >/dev/null 2>&1 || held_rc=$?
assert_eq "held files: regenerable folders hold nothing" "0" "$held_rc"
held_rc=0
bash "$HELD" "$REPO_HOLD" >/dev/null 2>&1 || held_rc=$?
assert_eq "held files: a main checkout is a usage error" "2" "$held_rc"
PLAN_CT="$(stat -c %Z "$ROOT_HOLD/wt-plan/.work/PLAN.md")"
assert_eq "held files: --newest-ctime ends the list with the newest held ctime" \
  ".work/PLAN.md|# newest-ctime $PLAN_CT" "$(bash "$HELD" "$ROOT_HOLD/wt-plan" --newest-ctime | paste -sd '|')"
assert_eq "held files: --newest-ctime prints nothing when nothing is held" \
  "" "$(bash "$HELD" "$ROOT_HOLD/wt-regen" --newest-ctime)"
held_rc=0
bash "$HELD" "$ROOT_HOLD/wt-plan" --regenerable '*' >/dev/null 2>&1 || held_rc=$?
assert_eq "held files: a glob as a regenerable name is a usage error" "2" "$held_rc"

HOLD_SCRIPTS="$TEST_TMPDIR/hold-scripts"
HOLD_COUNT="$TEST_TMPDIR/hold-count"
mkdir -p "$HOLD_SCRIPTS/lib"
cp -p "$SCRIPT_DIR/lib/worktree-facts.sh" "$HOLD_SCRIPTS/lib/"
cp -p "$SCRIPT_DIR/worktree-root-resolve.sh" "$SCRIPT_DIR/worktree-root-legacy.sh" "$SCRIPT_DIR/landed-work.sh" \
  "$SCRIPT_DIR/worktree-include.sh" "$SCRIPT_DIR/worktree-claim.sh" "$SCRIPT_DIR/reap-stale-plugin-records.sh" "$HOLD_SCRIPTS/"
cat >"$HOLD_SCRIPTS/worktree-held-files.sh" <<EOF
#!/usr/bin/env bash
case "\$1" in
  */wt-unread) printf 'no birth time\n' >&2; exit 3 ;;
  */wt-recheck)
    printf x >>"$HOLD_COUNT"
    [[ "\$(wc -c <"$HOLD_COUNT")" -le 1 ]] && exit 0
    printf '.work/late.md\n'; exit 1 ;;
esac
exec bash "$SCRIPT_DIR/worktree-held-files.sh" "\$@"
EOF

: >"$HOLD_COUNT"
RUN_HOLD="$(WORKTREE_REAP_SCRIPTS="$HOLD_SCRIPTS" run_reap --root "$ROOT_HOLD" --dry-run --no-cache)"
assert_eq "hold: a plan written after creation sends the worktree to review" \
  "review held-files kept" "$(row "$RUN_HOLD" /wt-plan)"
assert_eq "hold: a file copied in with cp -p (old mtime) still holds the worktree" \
  "review held-files kept" "$(row "$RUN_HOLD" /wt-cp)"
assert_eq "hold: regenerable and build-output folders and settings.local.json do not hold the worktree" \
  "remove landed would-remove" "$(row "$RUN_HOLD" /wt-regen)"
assert_eq "hold: a file identical to the main checkout's does not hold the worktree" \
  "remove landed would-remove" "$(row "$RUN_HOLD" /wt-same)"
assert_eq "hold: an unreadable creation time sends the worktree to review" \
  "review held-files-unreadable kept" "$(row "$RUN_HOLD" /wt-unread)"
assert_eq "hold: a repository's worktree_regenerable_folders entry does not hold the worktree" \
  "remove landed would-remove" "$(row "$RUN_HOLD" /wt-scratch)"
assert_eq "hold: a held row records the newest held file's age in days" "$(((NOW_TS - PLAN_CT) / 86400))" \
  "$(jq -rs '.[] | select(.type == "worktree" and (.path | endswith("/wt-plan"))) | .facts["worktree-held-files"].held_age_days' "$RUN_HOLD")"

: >"$HOLD_COUNT"
RUN_HOLD2="$(WORKTREE_REAP_SCRIPTS="$HOLD_SCRIPTS" run_reap --root "$ROOT_HOLD" --no-cache)"
assert_eq "hold: a file written between the check and the removal keeps the worktree" \
  "review held-files kept" "$(row "$RUN_HOLD2" /wt-recheck)"
assert_dir_exists "hold: the rechecked worktree stays on disk" "$ROOT_HOLD/wt-recheck"
assert_dir_exists "hold: a held worktree stays on disk" "$ROOT_HOLD/wt-plan"

[[ $FAILED -eq 0 ]] || exit 1
