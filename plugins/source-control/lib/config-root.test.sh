#!/usr/bin/env bash
# test-scope: lib/automation-conventions.sh lib/automation-conventions-query.jq lib/automation-conventions-query.mjs lib/standards-checkout.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="$SCRIPT_DIR/config-root.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
TEST_TMPDIR="$(cd "$TEST_TMPDIR" && pwd -P)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=../scripts/test-helpers.sh
source "$SCRIPT_DIR/../scripts/test-helpers.sh"
# shellcheck source=config-root.sh
source "$LIB"

export GIT_CEILING_DIRECTORIES="$TEST_TMPDIR"
unset CLAUDE_PROJECT_DIR

HOME_DIR="$TEST_TMPDIR/users/alice"
ANCESTOR="$TEST_TMPDIR/users"
REPO="$TEST_TMPDIR/work/repo"
PLAIN="$TEST_TMPDIR/work/plain"
mkdir -p "$HOME_DIR/.claude" "$TEST_TMPDIR/users/ali" "$REPO/sub/dir" "$PLAIN" \
  "$TEST_TMPDIR/dotfiles-home" "$TEST_TMPDIR/team-repo" "$TEST_TMPDIR/own-repo/.claude"
printf '# Source control\n' >"$HOME_DIR/.claude/source-control.md"
printf '# Source control\n' >"$TEST_TMPDIR/own-repo/.claude/source-control.md"
for d in "$REPO" "$HOME_DIR/proj" "$TEST_TMPDIR/dotfiles-home" "$TEST_TMPDIR/team-repo" "$TEST_TMPDIR/own-repo"; do
  mkdir -p "$d"
  git init -q "$d"
done

mklink() {
  MSYS=winsymlinks:nativestrict ln -s "$1" "$2" 2>/dev/null && [[ -L "$2" ]]
}

classify_as() { (HOME="$1" config_root_classify "$2"); }
same() {
  config_root_paths_same "$2" "$3"
  assert_exit "$1" 0 "$?"
}
differ() {
  config_root_paths_same "$2" "$3"
  assert_exit "$1" 1 "$?"
}

assert_eq "repo root is a repo" repo "$(classify_as "$HOME_DIR" "$REPO")"
assert_eq "a nested directory of a repo is a repo" repo "$(classify_as "$HOME_DIR" "$REPO/sub/dir")"
assert_eq "a repo under HOME is a repo, not home" repo "$(classify_as "$HOME_DIR" "$HOME_DIR/proj")"
assert_eq "a directory outside any repo is non-repo" non-repo "$(classify_as "$HOME_DIR" "$PLAIN")"
assert_eq "a missing directory is non-repo" non-repo "$(classify_as "$HOME_DIR" "$TEST_TMPDIR/missing")"
assert_eq "HOME itself is home" home "$(classify_as "$HOME_DIR" "$HOME_DIR")"
assert_eq "HOME with a trailing slash is home" home "$(classify_as "$HOME_DIR" "$HOME_DIR/")"
assert_eq "HOME that is a repository is still home" home \
  "$(classify_as "$TEST_TMPDIR/dotfiles-home" "$TEST_TMPDIR/dotfiles-home")"
assert_eq "an ancestor of HOME is home" home "$(classify_as "$HOME_DIR" "$ANCESTOR")"
assert_eq "a string prefix of HOME that is not an ancestor is not home" non-repo \
  "$(classify_as "$HOME_DIR" "$TEST_TMPDIR/users/ali")"
assert_eq "an empty HOME makes nothing home" repo "$(classify_as "" "$REPO")"

resolved="$(cd "$REPO/sub/dir" && config_root_resolve)"
same "with CLAUDE_PROJECT_DIR unset the root is the git toplevel of a nested cwd" "$resolved" "$REPO"
assert_eq "a nested cwd resolves to a repo root" repo \
  "$(cd "$REPO/sub/dir" && HOME="$HOME_DIR" config_root_classify)"
resolved="$(cd "$PLAIN" && CLAUDE_PROJECT_DIR="$REPO" config_root_resolve)"
same "CLAUDE_PROJECT_DIR wins over the cwd's own repository" "$resolved" "$REPO"
resolved="$(cd "$PLAIN" && CLAUDE_PROJECT_DIR="$REPO/sub/dir" config_root_resolve)"
same "a CLAUDE_PROJECT_DIR inside a repo resolves to its git toplevel" "$resolved" "$REPO"
resolved="$(cd "$PLAIN" && config_root_resolve)"
same "no CLAUDE_PROJECT_DIR and no repository resolves to the start directory" "$resolved" "$PLAIN"
resolved="$(cd "$REPO" && CLAUDE_PROJECT_DIR="$PLAIN" config_root_resolve)"
same "a CLAUDE_PROJECT_DIR outside any repo resolves to itself" "$resolved" "$PLAIN"
assert_eq "no root at all is non-repo" non-repo \
  "$(cd "$PLAIN" && HOME="$HOME_DIR" config_root_classify)"
assert_eq "CLAUDE_PROJECT_DIR at HOME classifies as home" home \
  "$(cd "$REPO" && CLAUDE_PROJECT_DIR="$HOME_DIR" HOME="$HOME_DIR" config_root_classify)"

same "a directory equals itself with a trailing slash" "$REPO" "$REPO/"
differ "two different directories differ" "$REPO" "$PLAIN"
differ "empty equals nothing" "" ""
differ "an empty side equals nothing" "$REPO" ""
differ "same leaf name in different directories differ" \
  "$HOME_DIR/.claude/source-control.md" "$TEST_TMPDIR/own-repo/.claude/source-control.md"
differ "a file never equals its directory" "$HOME_DIR/.claude/source-control.md" "$HOME_DIR/.claude"
err="$(config_root_paths_same "$HOME_DIR/.claude/source-control.md" "$HOME_DIR/.claude" 2>&1)"
assert_silent "comparing a file with a directory prints nothing on stderr" "$err"
same "missing paths compare after slash, case, and trailing-slash folding" "D:\\Media\\Alice\\" "d:/media/alice"

if mklink "$HOME_DIR" "$TEST_TMPDIR/alias-home"; then
  same "a symlink alias of a directory equals the directory" "$TEST_TMPDIR/alias-home" "$HOME_DIR"
  assert_eq "a symlink alias of HOME is home" home "$(classify_as "$HOME_DIR" "$TEST_TMPDIR/alias-home")"
  assert_eq "HOME spelled as a symlink alias still matches the real HOME" home \
    "$(classify_as "$TEST_TMPDIR/alias-home" "$HOME_DIR")"
else
  skip_case "symlink alias cases need a host that can create symlinks (uname: $(uname -s))"
fi

if mklink "$HOME_DIR/.claude" "$TEST_TMPDIR/team-repo/.claude"; then
  same "a team path reached through a symlinked .claude equals the user-global file" \
    "$TEST_TMPDIR/team-repo/.claude/source-control.md" "$HOME_DIR/.claude/source-control.md"
  assert_eq "that repo is still a repo, so only path equality can drop its team layer" repo \
    "$(classify_as "$HOME_DIR" "$TEST_TMPDIR/team-repo")"
else
  skip_case "team-equals-user-global symlink case needs a host that can create symlinks (uname: $(uname -s))"
fi

if mklink "$HOME_DIR/.claude/source-control.md" "$TEST_TMPDIR/own-repo/.claude/linked.md"; then
  same "a team file that is itself a symlink to the user-global file equals it" \
    "$TEST_TMPDIR/own-repo/.claude/linked.md" "$HOME_DIR/.claude/source-control.md"
else
  skip_case "file-symlink case needs a host that can create symlinks (uname: $(uname -s))"
fi
differ "a repo's own team file differs from the user-global file" \
  "$TEST_TMPDIR/own-repo/.claude/source-control.md" "$HOME_DIR/.claude/source-control.md"

case "$(uname -s)" in
  MINGW* | MSYS*) windows_shell=1 ;;
  *) windows_shell=0 ;;
esac
if [[ "$windows_shell" -eq 1 ]] && command -v cygpath >/dev/null 2>&1; then
  native="$(cygpath -m "$HOME_DIR")"
  msys="$(cygpath -u "$HOME_DIR")"
  same "a native and an MSYS spelling of one home are the same directory" "$native" "$msys"
  assert_eq "native root against an MSYS HOME is home" home "$(classify_as "$msys" "$native")"
  assert_eq "MSYS root against a native HOME is home" home "$(classify_as "$native" "$msys")"
  assert_eq "a native spelling of an ancestor of an MSYS HOME is home" home \
    "$(classify_as "$msys" "$(cygpath -m "$ANCESTOR")")"
else
  skip_case "Windows native vs MSYS spelling needs MINGW/MSYS with cygpath (uname: $(uname -s))"
fi

cli() { (HOME="$HOME_DIR" bash "$LIB" "$@" 2>&1); }
assert_eq "CLI classify ROOT: repo" repo "$(cli classify "$REPO")"
assert_eq "CLI classify ROOT: non-repo" non-repo "$(cli classify "$PLAIN")"
assert_eq "CLI classify ROOT: home" home "$(cli classify "$HOME_DIR")"
assert_eq "CLI classify with CLAUDE_PROJECT_DIR at HOME: home" home \
  "$(CLAUDE_PROJECT_DIR="$HOME_DIR" cli classify)"
assert_eq "CLI classify with CLAUDE_PROJECT_DIR at a repo: repo" repo \
  "$(CLAUDE_PROJECT_DIR="$REPO" cli classify)"
same "CLI resolve prints the git toplevel of CLAUDE_PROJECT_DIR" "$(CLAUDE_PROJECT_DIR="$REPO/sub/dir" cli resolve)" "$REPO"
same "CLI resolve outside a repo prints the start directory" "$(cd "$PLAIN" && cli resolve)" "$PLAIN"
assert_eq "CLI classify outside a repo with no root: non-repo" non-repo \
  "$(cd "$PLAIN" && cli classify)"
cli same "$REPO" "$REPO/" >/dev/null
assert_exit "CLI same: equal paths exit 0" 0 "$?"
bash "$LIB" same "$REPO" "$PLAIN"
assert_exit "CLI same: different paths exit 1" 1 "$?"
out="$(bash "$LIB" bogus 2>&1)"
assert_exit "CLI: an unknown subcommand exits 2" 2 "$?"
assert_contains "CLI: an unknown subcommand prints usage" "$out" "usage: bash config-root.sh"
assert_silent "sourcing the library prints nothing and runs no subcommand" \
  "$(bash -c 'source "$1"' _ "$LIB" 2>&1)"

KEYLIB="$SCRIPT_DIR/convention-key.sh"
# shellcheck source=convention-key.sh
source "$KEYLIB"
KROOT="$TEST_TMPDIR/key-repo"
mkdir -p "$KROOT/docs/conventions" "$KROOT/.claude"
git init -q "$KROOT"
YAML_FILE="$KROOT/docs/conventions/source-control.yaml"
MD_FILE="$KROOT/.claude/source-control.md"
printf '%s\n' 'pr_open_state: ready' 'pr_body_required_sections:' '  - Summary' '  - Fix' \
  'branch_issue_pattern: "^[^/]+/([0-9]+)-#x"' >"$YAML_FILE"
printf '# Source control\n\n## pr_body_required_sections\n\n- Why\n\n## subject_pattern\n\nConventional Commits\n' >"$MD_FILE"

assert_eq "the YAML carries the key: layer is yaml" yaml \
  "$(convention_key_layer "$KROOT" pr_body_required_sections)"
assert_eq "the YAML list is the one the YAML holds, not the retired file's list" $'Summary\nFix' \
  "$(convention_key_yaml_list "$KROOT" pr_body_required_sections)"
assert_eq "a quoted YAML scalar keeps a # inside the value" '^[^/]+/([0-9]+)-#x' \
  "$(convention_key_yaml_value "$KROOT" branch_issue_pattern)"
SLASH_ROOT="$TEST_TMPDIR/slash-repo"
mkdir -p "$SLASH_ROOT/docs/conventions"
printf '%s\n' "branch_issue_pattern: '^[a-z]+/([0-9]+)/'" >"$SLASH_ROOT/docs/conventions/source-control.yaml"
assert_eq "a trailing slash in a YAML regex is kept, not normalized away" '^[a-z]+/([0-9]+)/' \
  "$(convention_key_yaml_value "$SLASH_ROOT" branch_issue_pattern)"
assert_eq "the retired .claude/source-control.md is not read for a key the YAML lacks" none \
  "$(convention_key_layer "$KROOT" subject_pattern)"
assert_eq "a key the YAML lacks yields no YAML value" "" "$(convention_key_yaml_value "$KROOT" subject_pattern)"

printf '%s\n' 'pr_open_state: ready' >"$YAML_FILE"
assert_eq "a YAML that lacks the key resolves to none beside a retired file that has it" none \
  "$(convention_key_layer "$KROOT" pr_body_required_sections)"
rm -f "$YAML_FILE"
assert_eq "no YAML file resolves to none, the retired file notwithstanding" none \
  "$(convention_key_layer "$KROOT" subject_pattern)"
rm -f "$MD_FILE"

printf '%s\n' 'subject_pattern: a' 'subject_pattern: b' >"$YAML_FILE"
convention_key_layer "$KROOT" subject_pattern >/dev/null
assert_exit "a YAML the shared reader rejects stops the layer lookup with exit 3" 3 "$?"

printf '%s\n' 'trailer_policy: none' >"$YAML_FILE"
assert_eq "CLI layer names the YAML" yaml "$(bash "$KEYLIB" layer "$KROOT" trailer_policy)"
assert_eq "CLI value prints the YAML scalar" none "$(bash "$KEYLIB" value "$KROOT" trailer_policy)"
out="$(bash "$KEYLIB" bogus 2>&1)"
assert_exit "CLI: an unknown subcommand exits 2" 2 "$?"
assert_contains "CLI: an unknown subcommand prints usage" "$out" "usage: bash convention-key.sh"

ORG_REPO="$TEST_TMPDIR/org-key-repo"
mkdir -p "$ORG_REPO/docs/conventions"
git init -q "$ORG_REPO"
STD_REMOTE="$ORG_REPO/.git/info/lefthook-remotes/standards-main"
mkdir -p "$STD_REMOTE/docs/conventions"
git -C "$STD_REMOTE" init -q
git -C "$STD_REMOTE" remote add origin https://github.com/acme/standards.git
printf '%s\n' \
  'babysit_loop_stop_mode: standing' \
  'babysit_loop_tier: worker' \
  'babysit_loop_merge: c3-autonomous' \
  'babysit_loop_trusted_internal_bot_logins:' \
  '  - bot[bot]' \
  'pr_body_required_sections:' \
  '  - Summary' \
  '  - Fix' >"$STD_REMOTE/docs/conventions/source-control.org.yaml"
git -C "$STD_REMOTE" add docs/conventions/source-control.org.yaml
git -C "$STD_REMOTE" -c user.name=t -c user.email=t@t commit -q -m init

printf '{"schemaVersion":1,"conventions":{"standardsRepository":"acme/standards"}}\n' >"$ORG_REPO/automation.json"
assert_eq "org layer supplies key when no local source-control.yaml exists" org \
  "$(convention_key_layer "$ORG_REPO" babysit_loop_tier)"
assert_eq "org layer scalar value is inherited via automation.json" worker \
  "$(convention_key_yaml_value "$ORG_REPO" babysit_loop_tier)"
assert_eq "org layer list value is inherited via automation.json" $'Summary\nFix' \
  "$(convention_key_yaml_list "$ORG_REPO" pr_body_required_sections)"
assert_eq "org-value CLI reads org baseline scalar directly" worker \
  "$(bash "$KEYLIB" org-value "$ORG_REPO" babysit_loop_tier)"
assert_eq "org-list CLI reads org baseline list directly" $'Summary\nFix' \
  "$(bash "$KEYLIB" org-list "$ORG_REPO" pr_body_required_sections)"
assert_eq "babysit_loop_merge is never inherited from org layer" none \
  "$(convention_key_layer "$ORG_REPO" babysit_loop_merge)"
assert_eq "babysit_loop_merge yields empty value when only org file sets it" "" \
  "$(convention_key_yaml_value "$ORG_REPO" babysit_loop_merge)"
assert_eq "babysit_loop_trusted_internal_bot_logins is never inherited from org layer" none \
  "$(convention_key_layer "$ORG_REPO" babysit_loop_trusted_internal_bot_logins)"
assert_eq "babysit_loop_trusted_internal_bot_logins yields empty list when only org file sets it" "" \
  "$(convention_key_yaml_list "$ORG_REPO" babysit_loop_trusted_internal_bot_logins)"

printf '%s\n' 'babysit_loop_merge: c2-mechanical' 'pr_body_required_sections: none' >"$ORG_REPO/docs/conventions/source-control.yaml"
assert_eq "local yaml wins over org layer for overridden scalar" yaml \
  "$(convention_key_layer "$ORG_REPO" babysit_loop_merge)"
assert_eq "local scalar overrides org scalar selectively" c2-mechanical \
  "$(convention_key_yaml_value "$ORG_REPO" babysit_loop_merge)"
assert_eq "unset local key still inherits from org layer" worker \
  "$(convention_key_yaml_value "$ORG_REPO" babysit_loop_tier)"
assert_eq "local scalar none suppresses org list inheritance" "" \
  "$(convention_key_yaml_list "$ORG_REPO" pr_body_required_sections)"

printf '{"schemaVersion":1,"conventions":{"standardsRepository":"none"}}\n' >"$ORG_REPO/automation.json"
assert_eq "automation.json standardsRepository: none suppresses org inheritance" none \
  "$(convention_key_layer "$ORG_REPO" babysit_loop_tier)"

MISSING_STD_REPO="$TEST_TMPDIR/missing-std-repo"
mkdir -p "$MISSING_STD_REPO"
git init -q "$MISSING_STD_REPO"
printf '{"schemaVersion":1,"conventions":{"standardsRepository":"acme/standards"}}\n' >"$MISSING_STD_REPO/automation.json"
missing_err="$(convention_key_layer "$MISSING_STD_REPO" babysit_loop_tier 2>&1 >/dev/null)"
assert_contains "missing standards checkout surfaces STANDARDS_PROBLEM on stderr" "$missing_err" "no checkout of acme/standards"

printf '\nResults: %d passed, %d failed, %d skipped\n' "$((CASE_NUM - FAILED))" "$FAILED" "$SKIP_CASES"
[[ $FAILED -eq 0 ]] || exit 1
exit 0
