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
