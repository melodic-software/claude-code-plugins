#!/usr/bin/env bash
# test-scope: plugins/source-control/lefthook/lib/automation-conventions-query.jq
# test-scope: plugins/source-control/scripts/worktree-cleanup.sh plugins/source-control/scripts/worktree-reap.sh plugins/source-control/scripts/lib/*
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG CLAUDE_CONFIG_DIR

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"

CLEANUP="$SCRIPT_DIR/worktree-cleanup.sh"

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

age_all_files() {
  local dir="$1" ts="$2"
  find -P "$dir" -exec touch -d "@$ts" {} + 2>/dev/null || true
  touch -d "@$ts" "$dir" 2>/dev/null || true
}

age_wt() {
  age_all_files "$1" "$2"
  set_reflog_ts "$1" "$2"
}

add_wt() { git -C "$1" worktree add -q --no-track -b "$2" "$3" origin/main >/dev/null 2>&1; }

verdict_in() {
  jq -rs --arg t "$1" --arg n "$2" \
    '.[] | select(.type==$t and (.path|endswith("/"+$n))) | "\(.verdict) \(.reason)"' "$3"
}

NOW_BASE=$(date +%s)
AGE_OLD=$((NOW_BASE - 20 * 86400))
AGE_RECENT=$((NOW_BASE - 3 * 86400))

IFS=$'\t' read -r REPO_SCOPE _ORG_SCOPE < <(mkrepo_with_origin) || exit 2
ROOT_SCOPE="$TEST_TMPDIR/root-scope"
OUTSIDE_CODE="$TEST_TMPDIR/outside-code"
mkdir -p "$ROOT_SCOPE" "$OUTSIDE_CODE" "$REPO_SCOPE/.claude/worktrees"
WT_SCOPE_IN="$ROOT_SCOPE/wt-in-root"
WT_SCOPE_OUT="$OUTSIDE_CODE/proj-feature"
WT_SCOPE_INREPO="$REPO_SCOPE/.claude/worktrees/wt-in-repo"
add_wt "$REPO_SCOPE" feat/scope-in "$WT_SCOPE_IN"
add_wt "$REPO_SCOPE" feat/scope-out "$WT_SCOPE_OUT"
add_wt "$REPO_SCOPE" feat/scope-inrepo "$WT_SCOPE_INREPO"
printf 'dirty outside\n' >"$WT_SCOPE_OUT/wip.txt"
printf 'dirty in-repo\n' >"$WT_SCOPE_INREPO/wip.txt"
for wt in "$WT_SCOPE_IN" "$WT_SCOPE_OUT" "$WT_SCOPE_INREPO"; do
  age_wt "$wt" "$AGE_OLD"
done
reap_env "$NOW_BASE" --root "$ROOT_SCOPE" --dry-run >/dev/null 2>&1
REAP_SCOPE_RUN="$(latest_run)"
MAN_SCOPE="$TEST_TMPDIR/man-scope.jsonl"
clean_env "$NOW_BASE" --root "$ROOT_SCOPE" --dry-run --no-log --no-pr-proof --manifest "$MAN_SCOPE" >/dev/null 2>&1
assert_eq "scope parity (in root): reap lists the worktree" "remove landed" "$(verdict_in worktree wt-in-root "$REAP_SCOPE_RUN")"
assert_eq "scope parity (in root): cleanup lists the worktree" "remove landed" "$(verdict_in manifest wt-in-root "$MAN_SCOPE")"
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

ROOT_UNREG_EMPTY_SUB="$TEST_TMPDIR/root-unreg-empty-sub"
STATE_EMPTY_SUB="$TEST_TMPDIR/state-empty-sub"
mkdir -p "$ROOT_UNREG_EMPTY_SUB/scratch/empty-state" "$STATE_EMPTY_SUB"
chmod 700 "$ROOT_UNREG_EMPTY_SUB/scratch/empty-state"
age_all_files "$ROOT_UNREG_EMPTY_SUB" "$AGE_OLD"
XDG_STATE_HOME="$STATE_EMPTY_SUB" clean_env "$NOW_BASE" --root "$ROOT_UNREG_EMPTY_SUB" --no-log --no-pr-proof >/dev/null 2>&1
assert_dir_absent "aged unregistered folder with empty subdir is removed after archival" "$ROOT_UNREG_EMPTY_SUB/scratch"
EMPTY_SUB_ARCHIVES=("$STATE_EMPTY_SUB"/worktree-reap/reaped/unregistered/*.tar.gz)
assert_eq "aged unregistered folder with empty subdir produces one recovery archive" "1" "${#EMPTY_SUB_ARCHIVES[@]}"
assert_eq "aged unregistered recovery archive preserves empty-state/ directory entry" \
  $'MANIFEST.txt\nempty-state/' \
  "$(tar -tzf "${EMPTY_SUB_ARCHIVES[0]}" 2>/dev/null)"

IFS=$'\t' read -r REPO_HTTP _ORG_HTTP < <(mkrepo_with_origin) || exit 2
ROOT_HTTP="$TEST_TMPDIR/root-http-remote"
mkdir -p "$ROOT_HTTP"
WT_HTTP="$ROOT_HTTP/wt-http"
add_wt "$REPO_HTTP" feat/http-remote "$WT_HTTP"
age_wt "$WT_HTTP" "$AGE_OLD"
git -C "$REPO_HTTP" remote set-url origin "http://127.0.0.1:1/repo.git"
HTTP_REAP_OUT="$(reap_env "$NOW_BASE" --root "$ROOT_HTTP" --dry-run 2>&1)"
HTTP_REAP_RUN="$(latest_run)"
MAN_HTTP="$TEST_TMPDIR/man-http.jsonl"
HTTP_CLEAN_OUT="$(clean_env "$NOW_BASE" --root "$ROOT_HTTP" --dry-run --no-log --no-pr-proof --manifest "$MAN_HTTP" 2>&1)"
assert_contains "http remote: worktree-reap logs disallowed remote transport" "$HTTP_REAP_OUT" "http://"
assert_contains "http remote: worktree-cleanup logs disallowed remote transport" "$HTTP_CLEAN_OUT" "http://"
assert_eq "http remote parity: reap and cleanup both emit keep fetch-failed" \
  "$(verdict_in worktree wt-http "$HTTP_REAP_RUN")" \
  "$(verdict_in manifest wt-http "$MAN_HTTP")"
assert_contains "worktree-reap --help documents http:// and git:// refusal" "$(bash "$REAP" --help 2>&1)" "http://"
assert_contains "worktree-cleanup --help documents http:// and git:// refusal" "$(bash "$CLEANUP" --help 2>&1)" "http://"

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

IFS=$'\t' read -r REPO_MAT _ORG_MAT < <(mkrepo_with_origin) || exit 2
printf '*.env\n.work/\ndrafts/\n' >"$REPO_MAT/.gitignore"
printf '*.env\n' >"$REPO_MAT/.worktreeinclude"
git -C "$REPO_MAT" add .gitignore .worktreeinclude
GIT_AUTHOR_DATE="@$AGE_OLD +0000" GIT_COMMITTER_DATE="@$AGE_OLD +0000" git -C "$REPO_MAT" commit -qm "matrix include"
git -C "$REPO_MAT" push -q origin main >/dev/null 2>&1
printf 'main-val\n' >"$REPO_MAT/app.env"

ROOT_MAT="$TEST_TMPDIR/root-matrix"
mkdir -p "$ROOT_MAT"
MAT_LOCK_STALE="$(make_lock_reason mat-stale-sess)"

WT_M_LANDED="$ROOT_MAT/m-landed-stale-lock"
add_wt "$REPO_MAT" feat/m-landed "$WT_M_LANDED"
age_wt "$WT_M_LANDED" "$AGE_OLD"
git -C "$REPO_MAT" worktree lock --reason "$MAT_LOCK_STALE" "$WT_M_LANDED"

WT_M_LIVELOCK="$ROOT_MAT/m-live-lock"
add_wt "$REPO_MAT" feat/m-livelock "$WT_M_LIVELOCK"
age_wt "$WT_M_LIVELOCK" "$AGE_OLD"
git -C "$REPO_MAT" worktree lock "$WT_M_LIVELOCK"

WT_M_UNDERAGE="$ROOT_MAT/m-under-age"
add_wt "$REPO_MAT" feat/m-underage "$WT_M_UNDERAGE"
age_wt "$WT_M_UNDERAGE" "$((NOW_BASE - 3600))"

WT_M_DET_REC="$ROOT_MAT/m-det-recent"
git -C "$REPO_MAT" worktree add -q --detach "$WT_M_DET_REC" origin/main >/dev/null 2>&1
age_wt "$WT_M_DET_REC" "$AGE_RECENT"

WT_M_AGED_CLEAN="$ROOT_MAT/m-aged-clean"
git -C "$REPO_MAT" worktree add -q --detach "$WT_M_AGED_CLEAN" origin/main >/dev/null 2>&1
age_wt "$WT_M_AGED_CLEAN" "$AGE_OLD"

WT_M_AGED_FORCE="$ROOT_MAT/m-aged-force"
add_wt "$REPO_MAT" feat/m-aged-force "$WT_M_AGED_FORCE"
commit_at "$WT_M_AGED_FORCE" af.txt af af "$AGE_OLD"
printf 'dirty\n' >"$WT_M_AGED_FORCE/dirty.txt"
age_wt "$WT_M_AGED_FORCE" "$AGE_OLD"

WT_M_DIRTY="$ROOT_MAT/m-dirty"
add_wt "$REPO_MAT" feat/m-dirty "$WT_M_DIRTY"
printf 'wip\n' >"$WT_M_DIRTY/wip.txt"
age_wt "$WT_M_DIRTY" "$AGE_RECENT"

WT_M_STRANDED="$ROOT_MAT/m-stranded"
add_wt "$REPO_MAT" feat/m-stranded "$WT_M_STRANDED"
commit_at "$WT_M_STRANDED" st.txt st st "$AGE_RECENT"
age_wt "$WT_M_STRANDED" "$AGE_RECENT"

WT_M_INPROG="$ROOT_MAT/m-in-progress"
add_wt "$REPO_MAT" feat/m-inprog "$WT_M_INPROG"
age_wt "$WT_M_INPROG" "$AGE_OLD"
mkdir -p "$(git -C "$WT_M_INPROG" rev-parse --absolute-git-dir)/rebase-merge"

WT_M_CARRIED="$ROOT_MAT/m-carried-edited"
add_wt "$REPO_MAT" feat/m-carried "$WT_M_CARRIED"
bash "$SCRIPT_DIR/worktree-include.sh" copy --from "$REPO_MAT" --to "$WT_M_CARRIED" >/dev/null 2>&1
printf 'edited-wt\n' >"$WT_M_CARRIED/app.env"
age_wt "$WT_M_CARRIED" "$AGE_RECENT"

WT_M_NOMAN="$ROOT_MAT/m-no-manifest"
add_wt "$REPO_MAT" feat/m-noman "$WT_M_NOMAN"
printf 'diff-no-manifest\n' >"$WT_M_NOMAN/app.env"
age_wt "$WT_M_NOMAN" "$AGE_RECENT"

WT_M_HELD="$ROOT_MAT/m-held-files"
add_wt "$REPO_MAT" feat/m-held "$WT_M_HELD"
touch -d "@$AGE_RECENT" "$WT_M_HELD/.git"
mkdir -p "$WT_M_HELD/drafts"
printf 'notes\n' >"$WT_M_HELD/drafts/notes.md"

WT_M_DOTWORK="$ROOT_MAT/m-landed-dotwork"
add_wt "$REPO_MAT" feat/m-dotwork "$WT_M_DOTWORK"
touch -d "@$AGE_OLD" "$WT_M_DOTWORK/.git"
mkdir -p "$WT_M_DOTWORK/.work"
printf 'notes\n' >"$WT_M_DOTWORK/.work/notes.md"

WT_M_MISSING="$ROOT_MAT/m-missing"
add_wt "$REPO_MAT" feat/m-missing "$WT_M_MISSING"
rm -rf -- "$WT_M_MISSING"

WT_M_PROC="$ROOT_MAT/m-proc-holds"
add_wt "$REPO_MAT" feat/m-proc "$WT_M_PROC"
age_wt "$WT_M_PROC" "$AGE_OLD"

WT_M_INUSE="$ROOT_MAT/m-in-use"
add_wt "$REPO_MAT" feat/m-inuse "$WT_M_INUSE"
age_wt "$WT_M_INUSE" "$AGE_OLD"

WT_M_LOCALPLG="$ROOT_MAT/m-local-plugin"
add_wt "$REPO_MAT" feat/m-localplg "$WT_M_LOCALPLG"
age_wt "$WT_M_LOCALPLG" "$AGE_OLD"

WT_M_PRUNK="$ROOT_MAT/m-open-pr-unknown"
git -C "$REPO_MAT" worktree add -q -b feat/m-prunk "$WT_M_PRUNK" origin/main >/dev/null 2>&1
commit_at "$WT_M_PRUNK" pru.txt pru pru "$AGE_RECENT"
git -C "$WT_M_PRUNK" push -q -u origin feat/m-prunk >/dev/null 2>&1
age_wt "$WT_M_PRUNK" "$AGE_RECENT"

WT_M_OPENPR="$ROOT_MAT/m-open-pr"
git -C "$REPO_MAT" worktree add -q -b feat/m-openpr "$WT_M_OPENPR" origin/main >/dev/null 2>&1
commit_at "$WT_M_OPENPR" opr.txt opr opr "$AGE_RECENT"
git -C "$WT_M_OPENPR" push -q -u origin feat/m-openpr >/dev/null 2>&1
age_wt "$WT_M_OPENPR" "$AGE_RECENT"

IFS=$'\t' read -r REPO_M_DOWN _ORG_M_DOWN < <(mkrepo_with_origin) || exit 2
mkdir -p "$REPO_M_DOWN/docs/conventions"
printf '## Workspace environment\n- down: echo bye\n' >"$REPO_M_DOWN/docs/conventions/workspace-environment.md"
git -C "$REPO_M_DOWN" add docs/conventions/workspace-environment.md
GIT_AUTHOR_DATE="@$AGE_OLD +0000" GIT_COMMITTER_DATE="@$AGE_OLD +0000" git -C "$REPO_M_DOWN" commit -qm "down"
git -C "$REPO_M_DOWN" push -q origin main >/dev/null 2>&1
WT_M_DOWN="$ROOT_MAT/m-workspace-down"
add_wt "$REPO_M_DOWN" feat/m-down "$WT_M_DOWN"
age_wt "$WT_M_DOWN" "$AGE_OLD"

IFS=$'\t' read -r REPO_M_UNREAD _ORG_M_UNREAD < <(mkrepo_with_origin) || exit 2
mkdir -p "$REPO_M_UNREAD/.worktreeinclude"
WT_M_UNREAD="$ROOT_MAT/m-carried-unreadable"
add_wt "$REPO_M_UNREAD" feat/m-unread "$WT_M_UNREAD"
age_wt "$WT_M_UNREAD" "$AGE_OLD"

PROC_MAT="$TEST_TMPDIR/proc-matrix"
mkdir -p "$PROC_MAT/6666/fd"
ln -s "$(physical_dir "$WT_M_PROC")" "$PROC_MAT/6666/cwd"

CFG_MAT="$TEST_TMPDIR/cfg-matrix"
mkdir -p "$CFG_MAT/projects/-m" "$CFG_MAT/sessions" "$CFG_MAT/plugins"
printf '{"cwd":"%s"}\n' "$(physical_dir "$WT_M_INUSE")" >"$CFG_MAT/projects/-m/live.jsonl"
cat >"$CFG_MAT/plugins/installed_plugins.json" <<EOF
{"plugins":{"local-only@m":[{"scope":"local","projectPath":"$(physical_dir "$WT_M_LOCALPLG")","installPath":"/tmp/p"}]}}
EOF

mat_env() {
  CLAUDE_CONFIG_DIR="$CFG_MAT" WORKTREE_IN_USE_CLAUDE_DIR="$CFG_MAT" WORKTREE_IN_USE_CODEX_DIR="$EMPTY_CODEX" \
    WORKTREE_IN_USE_ANTIGRAVITY_DIR="$EMPTY_AGY" HOSTNAME="$HOST_NAME" WORKTREE_REAP_PROC_ROOT="$PROC_MAT" \
    WORKTREE_REAP_NOW="$NOW_BASE" bash "$@"
}
assert_parity() {
  local label="$1" name="$2" want="$3" r_v c_v
  r_v="$(verdict_in worktree "$name" "$4")"
  c_v="$(verdict_in manifest "$name" "$5")"
  assert_eq "$label: reap and cleanup agree" "$r_v" "$c_v"
  assert_eq "$label: matches expected verdict" "$want" "$c_v"
}

mat_env "$REAP" --no-log --no-pr-proof --no-cache --root "$ROOT_MAT" --dry-run >/dev/null 2>&1
REAP_MAT_RUN="$(latest_run)"
MAN_MAT="$TEST_TMPDIR/man-matrix.jsonl"
OUT_MAT="$(mat_env "$CLEANUP" --no-log --no-pr-proof --root "$ROOT_MAT" --dry-run --manifest "$MAN_MAT" 2>&1)"
assert_contains "cleanup says why it keeps every worktree of a repository" "$OUT_MAT" "skip repo: declares a Workspace environment down command"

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
  ["m-landed-dotwork"]="remove landed"
  ["m-missing"]="keep missing"
  ["m-proc-holds"]="keep process-holds"
  ["m-in-use"]="keep in-use"
  ["m-local-plugin"]="keep local-plugin-records"
  ["m-open-pr-unknown"]="keep open-pr-unknown"
  ["m-workspace-down"]="keep workspace-down"
  ["m-carried-unreadable"]="keep carried-unreadable"
)
for name in "${!MAT_EXPECT[@]}"; do
  assert_parity "rubric matrix ($name)" "$name" "${MAT_EXPECT[$name]}" "$REAP_MAT_RUN" "$MAN_MAT"
done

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
PATH="$GH_MAT_STUB:$PATH" mat_env "$REAP" --no-log --no-cache --root "$ROOT_MAT" --dry-run >/dev/null 2>&1
REAP_MAT_GH="$(latest_run)"
MAN_MAT_GH="$TEST_TMPDIR/man-matrix-gh.jsonl"
PATH="$GH_MAT_STUB:$PATH" mat_env "$CLEANUP" --no-log --root "$ROOT_MAT" --dry-run --manifest "$MAN_MAT_GH" >/dev/null 2>&1
for pair in "m-open-pr:keep open-pr" "m-open-pr-unknown:keep pushed-unlanded"; do
  name="${pair%%:*}"
  assert_parity "rubric matrix GH ($name)" "$name" "${pair#*:}" "$REAP_MAT_GH" "$MAN_MAT_GH"
done

FAIL_LW_SCRIPTS="$TEST_TMPDIR/fail-lw-scripts"
mkdir -p "$FAIL_LW_SCRIPTS"
cp -pR "$SCRIPT_DIR/lib" "$SCRIPT_DIR/worktree-claim.sh" "$SCRIPT_DIR/worktree-root-resolve.sh" "$SCRIPT_DIR/worktree-root-legacy.sh" \
  "$SCRIPT_DIR/worktree-include.sh" "$SCRIPT_DIR/worktree-held-files.sh" "$SCRIPT_DIR/reap-stale-plugin-records.sh" "$FAIL_LW_SCRIPTS/"
printf '#!/usr/bin/env bash\nexit 1\n' >"$FAIL_LW_SCRIPTS/landed-work.sh"
chmod +x "$FAIL_LW_SCRIPTS/landed-work.sh"
WORKTREE_REAP_SCRIPTS="$FAIL_LW_SCRIPTS" mat_env "$REAP" --no-log --no-pr-proof --no-cache --root "$ROOT_MAT" --dry-run >/dev/null 2>&1
REAP_MAT_LWF="$(latest_run)"
MAN_MAT_LWF="$TEST_TMPDIR/man-matrix-lwf.jsonl"
WORKTREE_REAP_SCRIPTS="$FAIL_LW_SCRIPTS" mat_env "$CLEANUP" --no-log --no-pr-proof --root "$ROOT_MAT" --dry-run --manifest "$MAN_MAT_LWF" >/dev/null 2>&1
c_lwf="$(verdict_in manifest m-landed-stale-lock "$MAN_MAT_LWF")"
assert_eq "rubric matrix (landed-work-failed): reap and cleanup agree" "$(verdict_in worktree m-landed-stale-lock "$REAP_MAT_LWF")" "$c_lwf"
assert_eq "rubric matrix (landed-work-failed): verdict is keep landed-work-failed" "keep landed-work-failed" "$c_lwf"

IFS=$'\t' read -r REPO_GONE _ORG_GONE < <(mkrepo_with_origin) || exit 2
ROOT_GONE="$TEST_TMPDIR/root-gone"
CFG_GONE="$TEST_TMPDIR/cfg-gone"
GONE_LANDED_AT=$((NOW_BASE - 5 * 3600))
WT_GONE="$ROOT_GONE/wt-gone"
mkdir -p "$ROOT_GONE" "$CFG_GONE"
add_wt "$REPO_GONE" feat/gone "$WT_GONE"
commit_at "$WT_GONE" g.txt g g "$GONE_LANDED_AT"
git -C "$WT_GONE" push -q -u origin feat/gone feat/gone:main >/dev/null 2>&1
git -C "$WT_GONE" push -q origin --delete feat/gone >/dev/null 2>&1
age_wt "$WT_GONE" "$GONE_LANDED_AT"
printf '{"pluginConfigs":{"source-control@melodic-software":{"options":{"worktree_gone_after_hours":2}}}}\n' >"$CFG_GONE/settings.json"

gone_verdict() {
  local man="$TEST_TMPDIR/man-gone.jsonl"
  clean_env "$NOW_BASE" --root "$ROOT_GONE" --dry-run --no-log --no-pr-proof --manifest "$man" "$@" >/dev/null 2>&1
  verdict_in manifest wt-gone "$man"
}
assert_eq "gone upstream: the fixture's upstream reads as gone" "[gone]" \
  "$(git -C "$REPO_GONE" for-each-ref --format='%(upstream:track)' refs/heads/feat/gone)"
assert_eq "gone upstream, option unset: a 5 h old commit is kept" "keep under-age" "$(gone_verdict)"
assert_eq "gone upstream, option unset: --reap-after-hours sets the age" "remove landed" "$(gone_verdict --reap-after-hours 4)"
assert_eq "gone upstream, WORKTREE_GONE_AFTER_HOURS below the commit age: removed" "remove landed" \
  "$(WORKTREE_GONE_AFTER_HOURS=2 gone_verdict)"
assert_eq "gone upstream, WORKTREE_GONE_AFTER_HOURS above the commit age: kept" "keep under-age" \
  "$(WORKTREE_GONE_AFTER_HOURS=6 gone_verdict --reap-after-hours 4)"
assert_eq "gone upstream, worktree_gone_after_hours in settings.json: removed" "remove landed" \
  "$(CLAUDE_CONFIG_DIR="$CFG_GONE" gone_verdict)"

assert_eq "shared removal SSOT: cleanup defines no relock_candidate or cleanup_recheck_before_remove" "" \
  "$(grep -nE '^[[:space:]]*(relock_candidate|cleanup_recheck_before_remove)[[:space:]]*\(\)' "$CLEANUP" "$SCRIPT_DIR/lib/worktree-cleanup-ops.sh" || true)"
assert_contains "shared removal SSOT: cleanup delegates guarded removal to worktree_remove_guarded" \
  "$(cat "$CLEANUP")" "worktree_remove_guarded"

latest_cleanup_run() {
  find "$XDG_STATE_HOME/worktree-reap/cleanup" -maxdepth 1 -type f -name 'cleanup-[0-9]*.jsonl' 2>/dev/null | sort | tail -n 1
}
outcome_in() {
  jq -rs --arg n "$1" '.[] | select(.type=="worktree" and (.path | endswith("/" + $n))) | "\(.verdict) \(.reason) \(.outcome)"' "$2"
}

LIVE_GIT_BIN="$TEST_TMPDIR/live-parity-git"
mkdir -p "$LIVE_GIT_BIN"
cat >"$LIVE_GIT_BIN/git" <<'EOF'
#!/usr/bin/env bash
if [[ "$3" == worktree && "$4" == remove && "$*" == *"/live-remove-failed"* ]]; then
  exit 1
fi
if [[ " $* " == *' update-ref '* && " $* " == *' refs/reaped/'* ]]; then
  "$REAL_GIT" "$@" || exit 1
  for arg in "$@"; do
    [[ "$arg" == refs/reaped/*/feat/live-* ]] || continue
    case_name="${arg##*/feat/}"
    wt="$LIVE_PARITY_ROOT/$case_name"
    case "$case_name" in
      live-lock-went-live)
        mkdir -p "$LIVE_PARITY_CFG/projects/-live"
        touch "$LIVE_PARITY_CFG/projects/-live/live-awake.jsonl"
        ;;
      live-head-moved)
        printf 'late-commit\n' >"$wt/late.txt"
        "$REAL_GIT" -C "$wt" add late.txt >/dev/null 2>&1
        "$REAL_GIT" -C "$wt" -c user.email=t@t.t -c user.name=t -c commit.gpgsign=false commit -qm late >/dev/null 2>&1
        ;;
      live-tree-changed)
        printf 'late-edit\n' >>"$wt/README.md"
        touch -d "@$LIVE_PARITY_OLD" "$wt/README.md"
        ;;
      *) ;;
    esac
  done
  exit 0
fi
exec "$REAL_GIT" "$@"
EOF
chmod +x "$LIVE_GIT_BIN/git"

setup_live_parity_root() {
  local tag="$1" repo _org
  local root="$TEST_TMPDIR/root-live-$tag" cfg="$TEST_TMPDIR/cfg-live-$tag"
  IFS=$'\t' read -r repo _org < <(mkrepo_with_origin) || exit 2
  mkdir -p "$root" "$cfg/projects/-live" "$cfg/sessions" "$cfg/plugins"
  printf '{"plugins":{}}\n' >"$cfg/plugins/installed_plugins.json"
  for c in live-lock-went-live live-head-moved live-tree-changed live-remove-failed; do
    add_wt "$repo" "feat/$c" "$root/$c"
    age_wt "$root/$c" "$AGE_OLD"
  done
  git -C "$repo" worktree lock --reason "$(make_lock_reason live-awake)" "$root/live-lock-went-live"
  git -C "$repo" worktree lock --reason "$(make_lock_reason live-fail-lock)" "$root/live-remove-failed"
  printf '%s\t%s\n' "$root" "$cfg"
}

IFS=$'\t' read -r ROOT_LIVE_REAP CFG_LIVE_REAP < <(setup_live_parity_root reap)
PATH="$LIVE_GIT_BIN:$PATH" REAL_GIT="$REAL_GIT" LIVE_PARITY_ROOT="$ROOT_LIVE_REAP" LIVE_PARITY_CFG="$CFG_LIVE_REAP" LIVE_PARITY_OLD="$AGE_OLD" \
  CLAUDE_CONFIG_DIR="$CFG_LIVE_REAP" WORKTREE_IN_USE_CLAUDE_DIR="$CFG_LIVE_REAP" WORKTREE_IN_USE_CODEX_DIR="$EMPTY_CODEX" \
  WORKTREE_IN_USE_ANTIGRAVITY_DIR="$EMPTY_AGY" HOSTNAME="$HOST_NAME" WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
  WORKTREE_REAP_NOW="$NOW_BASE" bash "$REAP" --no-log --no-pr-proof --no-cache --root "$ROOT_LIVE_REAP" >/dev/null 2>&1 || true
RUN_LIVE_REAP="$(latest_run)"

IFS=$'\t' read -r ROOT_LIVE_CLEAN CFG_LIVE_CLEAN < <(setup_live_parity_root cleanup)
PATH="$LIVE_GIT_BIN:$PATH" REAL_GIT="$REAL_GIT" LIVE_PARITY_ROOT="$ROOT_LIVE_CLEAN" LIVE_PARITY_CFG="$CFG_LIVE_CLEAN" LIVE_PARITY_OLD="$AGE_OLD" \
  CLAUDE_CONFIG_DIR="$CFG_LIVE_CLEAN" WORKTREE_IN_USE_CLAUDE_DIR="$CFG_LIVE_CLEAN" WORKTREE_IN_USE_CODEX_DIR="$EMPTY_CODEX" \
  WORKTREE_IN_USE_ANTIGRAVITY_DIR="$EMPTY_AGY" HOSTNAME="$HOST_NAME" WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
  WORKTREE_REAP_NOW="$NOW_BASE" bash "$CLEANUP" --no-log --no-lock --no-pr-proof --jobs 1 --root "$ROOT_LIVE_CLEAN" >/dev/null 2>&1 || true
RUN_LIVE_CLEAN="$(latest_cleanup_run)"

for spec in \
  "live-lock-went-live:keep lock-went-live kept" \
  "live-head-moved:keep head-moved kept" \
  "live-tree-changed:keep tree-changed-after-archive kept" \
  "live-remove-failed:remove landed remove-failed"; do
  cname="${spec%%:*}"
  want="${spec#*:}"
  got_r="$(outcome_in "$cname" "$RUN_LIVE_REAP")"
  got_c="$(outcome_in "$cname" "$RUN_LIVE_CLEAN")"
  assert_eq "live parity ($cname): reap and cleanup agree on verdict/reason/outcome" "$got_r" "$got_c"
  assert_eq "live parity ($cname): matches expected '$want'" "$want" "$got_c"
  assert_dir_exists "live parity ($cname): reap preserves worktree" "$ROOT_LIVE_REAP/$cname"
  assert_dir_exists "live parity ($cname): cleanup preserves worktree" "$ROOT_LIVE_CLEAN/$cname"
done
assert_file_exists "live parity (remove-failed): reap relocks worktree" \
  "$(git -C "$ROOT_LIVE_REAP/live-remove-failed" rev-parse --absolute-git-dir)/locked"
assert_file_exists "live parity (remove-failed): cleanup relocks worktree" \
  "$(git -C "$ROOT_LIVE_CLEAN/live-remove-failed" rev-parse --absolute-git-dir)/locked"

[[ $FAILED -eq 0 ]] || exit 1
