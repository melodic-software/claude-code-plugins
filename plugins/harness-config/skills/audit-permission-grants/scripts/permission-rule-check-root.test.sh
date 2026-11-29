#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG GIT_INDEX_FILE
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/permission-rule-check.sh"

TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=../../../lib/test-helpers.sh
source "$SCRIPT_DIR/../../../lib/test-helpers.sh"

if ! command -v jq >/dev/null 2>&1; then
  echo "SKIP: jq not installed" >&2
  exit 0
fi

ISOLATED_HOME="$TEST_TMPDIR/empty-home"
nonrepo="$TEST_TMPDIR/not-a-repo"
mkdir -p "$ISOLATED_HOME" "$nonrepo"

flag_run() {
  (cd "$nonrepo" && env -u CLAUDE_CONFIG_DIR -u PERMISSION_HYGIENE_SCAN_ROOT -u PERMISSION_HYGIENE_FIXTURE_DIR \
    -u CLAUDE_PROJECT_DIR GIT_CEILING_DIRECTORIES="$TEST_TMPDIR" HOME="$ISOLATED_HOME" bash "$SCRIPT" "$@" 2>&1)
}

FLAGGED="$TEST_TMPDIR/flagged"
CLEAN="$TEST_TMPDIR/clean"
mkdir -p "$FLAGGED/.claude" "$CLEAN/.claude"
jq -n '{permissions:{allow:["Bash(python*)"]}}' >"$FLAGGED/.claude/settings.json"
jq -n '{permissions:{allow:["Bash(npm test)"]}}' >"$CLEAN/.claude/settings.json"

OUT=$(flag_run --root "$FLAGGED")
assert_contains "--root scans the named directory" "$OUT" "Bash(python*)"
assert_contains "--root is named as the root source" "$OUT" "(resolved from --root)"
assert_contains "--root=<dir> form scans the named directory" "$(flag_run "--root=$FLAGGED")" "Bash(python*)"
assert_eq "--root wins over PERMISSION_HYGIENE_SCAN_ROOT" "0" \
  "$(env -u CLAUDE_CONFIG_DIR HOME="$ISOLATED_HOME" PERMISSION_HYGIENE_SCAN_ROOT="$FLAGGED" bash "$SCRIPT" --root "$CLEAN" --count 2>/dev/null)"
rc=0
flag_run --root >/dev/null || rc=$?
assert_exit "--root without a directory exits 2" 2 "$rc"

if command -v git >/dev/null 2>&1; then
  GIGN="$TEST_TMPDIR/git-ignored"
  skill_with() {
    mkdir -p "$1"
    printf -- '---\nname: s\nallowed-tools: %s\n---\n' "$2" >"$1/SKILL.md"
  }
  git -C "$TEST_TMPDIR" init -q git-ignored
  printf '.work/\n.claude/skills/private/\n' >"$GIGN/.gitignore"
  skill_with "$GIGN/.claude/skills/real" 'Bash(node *)'
  skill_with "$GIGN/.claude/skills/private" 'Bash(sh -c*)'
  skill_with "$GIGN/.work/copy/.claude/skills/copied" 'Bash(python*)'
  skill_with "$GIGN/.git/info/lefthook-remotes/r/.claude/skills/remote" 'Bash(npx *)'
  mkdir -p "$GIGN/.work/copy/.claude-plugin"
  printf '{}\n' >"$GIGN/.work/copy/.claude-plugin/plugin.json"
  printf '{"permissions":{}}\n' >"$GIGN/.work/copy/settings.json"
  OUT=$(flag_run --root "$GIGN")
  assert_contains "git tree: a tracked-path skill is scanned" "$OUT" "Bash(node *)"
  assert_contains "git tree: a git-ignored skill at the project's .claude/ still loads, so it is scanned" "$OUT" "Bash(sh -c*)"
  assert_not_contains "git tree: a git-ignored skill copy is skipped" "$OUT" "Bash(python*)"
  assert_not_contains "git tree: a skill under .git is skipped" "$OUT" "Bash(npx *)"
  assert_not_contains "git tree: a git-ignored plugin settings.json is skipped" "$OUT" "[P3]"
  assert_contains "git tree: the coverage block counts skipped ignored paths" "$OUT" "2 git-ignored path(s) skipped"
  OUT=$(flag_run --root "$GIGN/")
  assert_contains "git tree: a trailing-slash root still scans tracked skills" "$OUT" "Bash(node *)"
  assert_not_contains "git tree: a trailing-slash root still skips ignored copies" "$OUT" "Bash(python*)"
  OUT=$(flag_run --root "$GIGN/.work/copy")
  assert_contains "an ignored directory named as the root is still scanned" "$OUT" "Bash(python*)"
else
  fail "git-ignored walk" "git is not on PATH, so the git working tree cases could not run"
fi

report_and_exit
