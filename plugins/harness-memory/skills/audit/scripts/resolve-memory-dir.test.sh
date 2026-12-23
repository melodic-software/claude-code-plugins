#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/resolve-memory-dir.sh"

# shellcheck source=plugins/harness-memory/scripts/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/scripts/test-helpers.sh"

REPO="$TEST_TMPDIR/repo"
make_repo "$REPO"
NOREPO="$TEST_TMPDIR/plain"
mkdir -p "$NOREPO"
HOME_DIR="$TEST_TMPDIR/home"
CFG="$TEST_TMPDIR/tenant-a"
mkdir -p "$HOME_DIR" "$CFG"

resolve() {
  local args=(-u CLAUDE_CONFIG_DIR -u CLAUDE_CODE_PROJECT_DIR_NAME -u GIT_DIR "HOME=$HOME_DIR")
  [[ -n "$2" ]] && args+=("CLAUDE_CONFIG_DIR=$2")
  [[ -n "$3" ]] && args+=("CLAUDE_CODE_PROJECT_DIR_NAME=$3")
  (cd "$1" && env "${args[@]}" bash "$SCRIPT")
}

DERIVED_CFG="$(resolve "$REPO" "$CFG" "")"
DERIVED_HOME="$(resolve "$REPO" "" "")"
assert_contains "the unpinned store sits under the config dir" "$DERIVED_CFG" "$CFG/projects/"
assert_contains "the unpinned store with no config dir sits under HOME" "$DERIVED_HOME" "$HOME_DIR/.claude/projects/"

assert_eq "a pinned name in a repository" "$CFG/projects/work/memory" "$(resolve "$REPO" "$CFG" work)"
assert_eq "a pinned name outside a repository" "$CFG/projects/work/memory" "$(resolve "$NOREPO" "$CFG" work)"

mkdir -p "$DERIVED_CFG"
printf '# old\n' >"$DERIVED_CFG/MEMORY.md"
assert_eq "the pin beats a derived store with an index" "$CFG/projects/work/memory" "$(resolve "$REPO" "$CFG" work)"
rm -f "$DERIVED_CFG/MEMORY.md"

NAME64="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
assert_eq "one character is accepted" "$CFG/projects/a/memory" "$(resolve "$REPO" "$CFG" a)"
assert_eq "64 characters are accepted" "$CFG/projects/$NAME64/memory" "$(resolve "$REPO" "$CFG" "$NAME64")"
assert_eq "65 characters are ignored" "$DERIVED_CFG" "$(resolve "$REPO" "$CFG" "${NAME64}a")"

assert_eq "hyphen and underscore are accepted" "$CFG/projects/a-b_c/memory" "$(resolve "$REPO" "$CFG" a-b_c)"
assert_eq "a space is ignored" "$DERIVED_CFG" "$(resolve "$REPO" "$CFG" "a b")"
assert_eq "a path separator is ignored" "$DERIVED_CFG" "$(resolve "$REPO" "$CFG" "../escape")"
assert_eq "a dot is ignored" "$DERIVED_CFG" "$(resolve "$REPO" "$CFG" "a.b")"
assert_eq "a Windows device name is ignored" "$DERIVED_CFG" "$(resolve "$REPO" "$CFG" con)"
assert_eq "a Windows device name in capitals is ignored" "$DERIVED_CFG" "$(resolve "$REPO" "$CFG" CON)"

assert_eq "a name with no config dir is ignored" "$DERIVED_HOME" "$(resolve "$REPO" "" work)"

REAL_TMPDIR="$(cd "$TEST_TMPDIR" && pwd -P)"
slug_of() { (cygpath -w "$1" 2>/dev/null || printf "%s" "$1") | sed 's/[^a-zA-Z0-9]/-/g'; }
if ! command -v cygpath >/dev/null 2>&1; then
  assert_eq "a repository store is named after its root, from a subdirectory too" \
    "$CFG/projects/$(slug_of "$REAL_TMPDIR/repo")/memory" "$(mkdir -p "$REPO/sub" && resolve "$REPO/sub" "$CFG" "")"
  assert_eq "every non-alphanumeric character in the path becomes a dash" \
    "$CFG/projects/$(slug_of "$REAL_TMPDIR")-my-app--v2--x/memory" \
    "$(mkdir -p "$REAL_TMPDIR/my app_(v2)_x" && GIT_CEILING_DIRECTORIES="$TEST_TMPDIR" resolve "$REAL_TMPDIR/my app_(v2)_x" "$CFG" "")"
  assert_eq "outside a repository the store is named after the cwd" \
    "$CFG/projects/$(slug_of "$REAL_TMPDIR/plain")/memory" "$(GIT_CEILING_DIRECTORIES="$TEST_TMPDIR" resolve "$REAL_TMPDIR/plain" "$CFG" "")"
fi

HUB="$REAL_TMPDIR/hub.git"
git clone -q --bare "$REPO" "$HUB" 2>/dev/null
WT="$REAL_TMPDIR/wt"
git -C "$HUB" worktree add -q -b wt "$WT" 2>/dev/null
HUB_STORE="$CFG/projects/$(slug_of "$HUB")/memory"
assert_eq "a bare hub is keyed by its own directory" "$HUB_STORE" "$(resolve "$HUB" "$CFG" "")"
WT_STORE="$(resolve "$WT" "$CFG" "")"
mkdir -p "$HUB_STORE"
printf '# hub\n' >"$HUB_STORE/MEMORY.md"
assert_eq "a worktree with no index of its own falls to the hub's" "$HUB_STORE" "$(resolve "$WT" "$CFG" "")"
mkdir -p "$WT_STORE"
printf '# wt\n' >"$WT_STORE/MEMORY.md"
assert_eq "a worktree's own index beats the hub's" "$WT_STORE" "$(resolve "$WT" "$CFG" "")"

report_and_exit
