# shellcheck shell=bash
# Shared setup for the worktree-reap test suites; sourced, never run.
# shellcheck disable=SC2034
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

mkdir -p "$TEST_TMPDIR/lib"
cp -p "$SCRIPT_DIR/../lib/gh.sh" "$TEST_TMPDIR/lib/"

PROC_OK="$TEST_TMPDIR/proc-ok"
mkdir -p "$PROC_OK/9999/fd"
ln -s /tmp "$PROC_OK/9999/cwd"

CFG="$TEST_TMPDIR/claude-cfg"
mkdir -p "$CFG/projects/-proj" "$CFG/sessions" "$CFG/plugins"
HOST_NAME="reaphost"

run_reap() {
  CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" \
    WORKTREE_REAP_PROC_ROOT="$PROC_OK" WORKTREE_REAP_NOW="$NOW_TS" \
    bash "$REAP" --no-log --no-pr-proof "$@" >/dev/null 2>&1
  latest_run
}

path_without() {
  local farm="$1" d f n real_py="" real_jq=""
  local -a dirs files
  local -A req_skip=() skip=() have=()
  shift
  for n in "$@"; do
    req_skip[$n]=1
    skip[$n]=1
  done
  skip[python3]=1
  skip[python]=1
  skip[jq]=1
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
  if [[ -z "${req_skip[python3]+x}" ]] && real_py="$(command -v python3 2>/dev/null)" && [[ -n "$real_py" ]]; then
    printf '#!/usr/bin/env bash\nexec %q "$@"\n' "$real_py" >"$farm/python3"
    chmod +x "$farm/python3"
  fi
  if [[ -z "${req_skip[jq]+x}" ]] && real_jq="$(command -v jq 2>/dev/null)" && [[ -n "$real_jq" ]]; then
    printf '#!/usr/bin/env bash\nexec %q "$@"\n' "$real_jq" >"$farm/jq"
    chmod +x "$farm/jq"
  fi
}

REAL_GIT="$(command -v git)"

wrap_reap_scripts() {
  WRAP_SCRIPTS="$TEST_TMPDIR/wrap-scripts"
  STALE_LOG="$TEST_TMPDIR/stale-calls.log"
  mkdir -p "$WRAP_SCRIPTS/lib"
  cp -p "$SCRIPT_DIR/lib/worktree-facts.sh" "$SCRIPT_DIR/lib/landed-work-parallel.sh" "$WRAP_SCRIPTS/lib/"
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
printf '%s %s %s\n' "$helper" "\$*" "\$([[ -e "\${@: -1}" ]] && echo present || echo absent)" >>"$REAP_LOG"
EOF
    chmod +x "$WRAP_SCRIPTS/$helper"
  done
}

make_no_gnu_path() {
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
}

make_lock_reason() {
  HOSTNAME="$HOST_NAME" bash -c 'source "$1"; worktree_lock_reason worktree-create.sh "$2"' \
    _ "$SCRIPT_DIR/lib/worktree-facts.sh" "$1" | sed 's/since [^;]*/since 2020-01-01T00:00:00Z/'
}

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

win_shim() {
  local dir="$TEST_TMPDIR/win-shim-$1"
  mkdir -p "$dir"
  printf '#!/usr/bin/env bash\necho %s\n' "$1" >"$dir/uname"
  # shellcheck disable=SC2016 # Only mock the Windows process listing.
  printf '%s\n' '#!/usr/bin/env bash' '[[ "$*" == *Win32_Process* ]] || exit 0' >"$dir/powershell.exe"
  printf 'printf %%s %q\n' "$2" >>"$dir/powershell.exe"
  # shellcheck disable=SC2016 # the shim's own expansion
  $is_windows || printf '#!/usr/bin/env bash\nprintf "%%s\\n" "${@: -1}"\n' >"$dir/cygpath"
  chmod +x "$dir"/*
  printf '%s' "$dir"
}

make_hold_repo() {
  IFS=$'\t' read -r REPO_HOLD _ORIGIN_HOLD <<<"$(mkrepo_with_origin)"
  printf '.work/\ndrafts/\nnode_modules/\n__pycache__/\ndist/\nscratch/\n*.local\n.claude/settings.local.json\n' >"$REPO_HOLD/.gitignore"
  mkdir -p "$REPO_HOLD/docs/conventions"
  printf 'worktree_regenerable_folders:\n  - scratch\n  - "*"\n' >"$REPO_HOLD/docs/conventions/source-control.yaml"
  git -C "$REPO_HOLD" add .gitignore docs/conventions/source-control.yaml
  GIT_AUTHOR_DATE="@$OLD_TS +0000" GIT_COMMITTER_DATE="@$OLD_TS +0000" git -C "$REPO_HOLD" commit -qm ignore
  git -C "$REPO_HOLD" push -q origin main >/dev/null 2>&1
}

make_hold_scripts() {
  HOLD_SCRIPTS="$TEST_TMPDIR/hold-scripts"
  HOLD_COUNT="$TEST_TMPDIR/hold-count"
  mkdir -p "$HOLD_SCRIPTS/lib"
  cp -p "$SCRIPT_DIR/lib/worktree-facts.sh" "$SCRIPT_DIR/lib/worktree-claim-stale.sh" "$SCRIPT_DIR/lib/landed-work-parallel.sh" "$HOLD_SCRIPTS/lib/"
  cp -p "$SCRIPT_DIR/worktree-root-resolve.sh" "$SCRIPT_DIR/worktree-root-legacy.sh" "$SCRIPT_DIR/landed-work.sh" \
    "$SCRIPT_DIR/worktree-include.sh" "$SCRIPT_DIR/worktree-claim.sh" "$SCRIPT_DIR/reap-stale-plugin-records.sh" "$HOLD_SCRIPTS/"
  cat >"$HOLD_SCRIPTS/worktree-held-files.sh" <<EOF
#!/usr/bin/env bash
case "\$1" in
  */wt-unread) printf 'no birth time\n' >&2; exit 3 ;;
  */wt-recheck)
    printf x >>"$HOLD_COUNT"
    [[ "\$(wc -c <"$HOLD_COUNT")" -le 1 ]] && exit 0
    printf 'drafts/late.md\n'; exit 1 ;;
esac
exec bash "$SCRIPT_DIR/worktree-held-files.sh" "\$@"
EOF
}

make_release_judge() {
  JUDGE_REL="$TEST_TMPDIR/judge-release"
  cat >"$JUDGE_REL" <<EOF2
#!/usr/bin/env bash
cat >/dev/null
jq -c . "$SCRIPT_DIR/fixtures/worktree-review-lane/judge-result-release.json"
EOF2
  chmod +x "$JUDGE_REL"
}
lane_judge() {
  CLAUDE_CONFIG_DIR="$CFG" WORKTREE_REVIEW_JUDGE="$JUDGE_REL" WORKTREE_REAP_NOW="$NOW_TS" \
    bash "$SCRIPT_DIR/worktree-review-lane.sh" --cap 5 >/dev/null 2>&1
}
