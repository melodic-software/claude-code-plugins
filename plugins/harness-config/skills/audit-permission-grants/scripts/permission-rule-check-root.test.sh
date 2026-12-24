#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG GIT_INDEX_FILE
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/permission-rule-check.sh"

TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=plugins/harness-config/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"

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

UNLISTED="$TEST_TMPDIR/allow-not-a-list"
mkdir -p "$UNLISTED/.claude"
while read -r want settings; do
  printf '%s\n' "$settings" >"$UNLISTED/.claude/settings.json"
  rc=0
  OUT=$(flag_run --root "$UNLISTED" --check) || rc=$?
  assert_exit "--check on settings $settings" "$want" "$rc"
  [[ "$want" == 0 ]] || assert_contains "the coverage block names $settings" "$OUT" "project: permissions.allow IS NOT A LIST"
done <<'EOF'
2 {"permissions":{"allow":"Bash(python*)"}}
2 {"permissions":{"allow":{"a":"Bash(ls)"}}}
2 {"permissions":{"allow":false}}
2 {"permissions":["Bash(ls)"]}
0 {}
0 {"permissions":{"deny":["Bash(rm *)"]}}
0 {"permissions":{"allow":null}}
0 {"permissions":{"allow":[]}}
EOF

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

  GNEST="$TEST_TMPDIR/git-nested"
  git -C "$TEST_TMPDIR" init -q git-nested
  printf 'vendored-clone/\n' >"$GNEST/.gitignore"
  skill_with "$GNEST/.claude/skills/real" 'Bash(node *)'
  git -C "$GNEST" init -q vendored-clone
  skill_with "$GNEST/vendored-clone/plugins/p/skills/cloned" 'Bash(python*)'
  skill_with "$GNEST/vendored-clone/.claude/skills/cloned" 'Bash(npx *)'
  mkdir -p "$GNEST/vendored-clone/plugins/p/.claude-plugin"
  printf '{}\n' >"$GNEST/vendored-clone/plugins/p/.claude-plugin/plugin.json"
  printf '{"permissions":{}}\n' >"$GNEST/vendored-clone/plugins/p/settings.json"
  git -C "$GNEST/vendored-clone" add -A
  git -C "$GNEST/vendored-clone" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m init
  OUT=$(flag_run --root "$GNEST")
  assert_contains "nested clone: the outer project's skill is scanned" "$OUT" "Bash(node *)"
  assert_not_contains "nested clone: a gitignored clone's plugin skill is skipped" "$OUT" "Bash(python*)"
  assert_not_contains "nested clone: a gitignored clone's .claude skill is skipped" "$OUT" "Bash(npx *)"
  assert_not_contains "nested clone: a gitignored clone's plugin settings.json is skipped" "$OUT" "[P3]"
  assert_contains "nested clone: the coverage block counts the ignored clone once" "$OUT" "1 git-ignored path(s) skipped"
  assert_contains "nested clone: only the outer skill is a candidate" "$OUT" "from 1 candidate file(s)"

  git -C "$GNEST" init -q embedded
  skill_with "$GNEST/embedded/skills/emb" 'Bash(sh -c*)'
  mkdir -p "$GNEST/embedded/.claude-plugin"
  printf '{}\n' >"$GNEST/embedded/.claude-plugin/plugin.json"
  git -C "$GNEST/embedded" add -A
  git -C "$GNEST/embedded" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m init
  git -C "$GNEST" add embedded 2>/dev/null
  OUT=$(flag_run --root "$GNEST")
  assert_not_contains "embedded repo: its files are not walked" "$OUT" "Bash(sh -c*)"
  assert_not_contains "embedded repo: the gitignored clone is still skipped" "$OUT" "Bash(python*)"
  assert_contains "embedded repo: the outer project's skill is scanned" "$OUT" "Bash(node *)"
  assert_contains "embedded repo: the coverage block counts the gitlink as a nested repo not walked" "$OUT" "nested repositories: 1 not walked"

  git -C "$GNEST" init -q untracked-clone
  skill_with "$GNEST/untracked-clone/.claude/skills/u" 'Bash(bash -c*)'
  OUT=$(flag_run --root "$GNEST")
  assert_not_contains "untracked nested repo: its files are not walked" "$OUT" "Bash(bash -c*)"
  assert_contains "untracked nested repo: the coverage block counts it with the gitlink" "$OUT" "nested repositories: 2 not walked"

  git -C "$GNEST/.claude/skills" init -q cloned-skill
  skill_with "$GNEST/.claude/skills/cloned-skill" 'Bash(perl *)'
  git -C "$GNEST/.claude/skills/cloned-skill" add -A
  git -C "$GNEST/.claude/skills/cloned-skill" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m init
  OUT=$(flag_run --root "$GNEST")
  assert_contains "nested repo under .claude/skills: an untracked clone's skill is scanned" "$OUT" "Bash(perl *)"
  git -C "$GNEST" add .claude/skills/cloned-skill 2>/dev/null
  OUT=$(flag_run --root "$GNEST")
  assert_contains "nested repo under .claude/skills: a gitlinked clone's skill is scanned" "$OUT" "Bash(perl *)"
  assert_contains "nested repo under .claude/skills: it is not counted as skipped" "$OUT" "nested repositories: 2 not walked"

  NOGIT="$TEST_TMPDIR/no-git"
  skill_with "$NOGIT/.claude/skills/real" 'Bash(node *)'
  skill_with "$NOGIT/.git/info/r/.claude/skills/remote" 'Bash(npx *)'
  OUT=$(flag_run --root "$NOGIT")
  assert_contains "outside git: the walk scans the tree" "$OUT" "Bash(node *)"
  assert_not_contains "outside git: the walk prunes .git" "$OUT" "Bash(npx *)"
  assert_not_contains "outside git: no git working tree line" "$OUT" "git working tree:"
else
  fail "git-ignored walk" "git is not on PATH, so the git working tree cases could not run"
fi

report_and_exit
