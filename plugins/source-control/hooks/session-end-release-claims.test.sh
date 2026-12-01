#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$SCRIPT_DIR/session-end-release-claims.sh"

FAILED=0
CASE_NUM=0
# shellcheck source=../scripts/test-helpers.sh
source "$SCRIPT_DIR/../scripts/test-helpers.sh"

command -v git >/dev/null 2>&1 || skip_suite "git not available"
command -v jq >/dev/null 2>&1 || skip_suite "jq not available (the hook itself fails open without it)"

TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT
FAKE_HOME="$TEST_TMPDIR/home"
ROOT="$TEST_TMPDIR/root"
mkdir -p "$FAKE_HOME" "$ROOT"
GLOBAL_CFG="$FAKE_HOME/.gitconfig"
git config --file "$GLOBAL_CFG" worktreeroot.path "$ROOT"

reason() {
  printf 'worktree-claim.sh: lane active on testhost session %s since 2026-11-01T00:00:00Z; unlock when the owning lane is done' "$1"
}
stanza() {
  git -C "$1" worktree list --porcelain | awk -v RS= -v p="$2" 'index($0, p)'
}
run() {
  local cwd="$1" sid="$2" payload
  shift 2
  payload=$(jq -n --arg cwd "$cwd" --arg sid "$sid" \
    '{session_id:$sid,cwd:$cwd,hook_event_name:"SessionEnd",reason:"other"}')
  OUT=$(cd "$TEST_TMPDIR" && env -u CLAUDE_PLUGIN_OPTION_SESSION_END_RELEASE_CLAIMS_ENABLED \
    -u CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT -u CLAUDE_PLUGIN_DATA HOME="$FAKE_HOME" GIT_CONFIG_GLOBAL="$GLOBAL_CFG" "$@" bash "$HOOK" <<<"$payload" 2>&1)
  RC=$?
}

CWD_REPO="$(mkrepo)"
OTHER_REPO="$(mkrepo)"
OUTSIDE="$TEST_TMPDIR/outside"
mkdir -p "$OUTSIDE"

git -C "$CWD_REPO" worktree add -q "$OUTSIDE/mine-cwd" -b feat/mine-cwd
git -C "$CWD_REPO" worktree lock --reason "$(reason sess-end)" "$OUTSIDE/mine-cwd"
git -C "$OTHER_REPO" worktree add -q "$ROOT/mine-root" -b feat/mine-root
git -C "$OTHER_REPO" worktree lock --reason "$(reason sess-end)" "$ROOT/mine-root"
git -C "$OTHER_REPO" worktree add -q "$ROOT/mine-gone" -b feat/mine-gone
git -C "$OTHER_REPO" worktree lock --reason "$(reason sess-end)" "$ROOT/mine-gone"
rm -rf "${ROOT:?}/mine-gone"
git -C "$OTHER_REPO" worktree add -q "$ROOT/foreign" -b feat/foreign
git -C "$OTHER_REPO" worktree lock --reason "$(reason sess-other)" "$ROOT/foreign"
git -C "$OTHER_REPO" worktree add -q "$ROOT/prefix" -b feat/prefix
git -C "$OTHER_REPO" worktree lock --reason "$(reason sess-end-2)" "$ROOT/prefix"
git -C "$OTHER_REPO" worktree add -q "$ROOT/manual" -b feat/manual
git -C "$OTHER_REPO" worktree lock "$ROOT/manual"

run "$CWD_REPO" sess-end
assert_exit "the hook exits 0" 0 "$RC"
assert_silent "a clean release prints nothing" "$OUT"
assert_not_contains "the session's claim in the cwd repository is released" "$(stanza "$CWD_REPO" mine-cwd)" "locked"
assert_not_contains "the session's claim under a configured root is released" "$(stanza "$OTHER_REPO" mine-root)" "locked"
assert_not_contains "the session's claim on a worktree whose directory is gone is released" "$(stanza "$OTHER_REPO" mine-gone)" "locked"
assert_contains "another session's claim stays" "$(stanza "$OTHER_REPO" foreign)" "session sess-other since"
assert_contains "a session id sharing the prefix keeps its claim" "$(stanza "$OTHER_REPO" prefix)" "session sess-end-2 since"
assert_contains "a manual reasonless lock stays" "$(stanza "$OTHER_REPO" manual)" "locked"

git -C "$OTHER_REPO" worktree lock --reason "$(reason sess-end)" "$ROOT/mine-root"
run "$CWD_REPO" 'bad id;rm'
assert_exit "an invalid session id is a no-op" 0 "$RC"
assert_contains "an invalid session id releases nothing" "$(stanza "$OTHER_REPO" mine-root)" "session sess-end since"

OPTION_ROOT="$TEST_TMPDIR/option-root"
DATA_DIR="$TEST_TMPDIR/plugin-data"
mkdir -p "$OPTION_ROOT" "$DATA_DIR/worktrees"
OPT_REPO="$(mkrepo)"
git -C "$OPT_REPO" worktree add -q "$OPTION_ROOT/mine-option" -b feat/mine-option
git -C "$OPT_REPO" worktree lock --reason "$(reason sess-roots)" "$OPTION_ROOT/mine-option"
DATA_REPO="$(mkrepo)"
git -C "$DATA_REPO" worktree add -q "$DATA_DIR/worktrees/mine-data" -b feat/mine-data
git -C "$DATA_REPO" worktree lock --reason "$(reason sess-roots)" "$DATA_DIR/worktrees/mine-data"

run "$CWD_REPO" sess-roots
assert_contains "without the plugin root sources the option-root claim is out of reach" "$(stanza "$OPT_REPO" mine-option)" "session sess-roots since"
run "$CWD_REPO" sess-roots CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT="$OPTION_ROOT" CLAUDE_PLUGIN_DATA="$DATA_DIR"
assert_exit "the hook exits 0 with plugin root sources" 0 "$RC"
assert_not_contains "the claim under the worktree_root plugin option is released" "$(stanza "$OPT_REPO" mine-option)" "locked"
assert_not_contains "the claim under the plugin-data default root is released" "$(stanza "$DATA_REPO" mine-data)" "locked"

git -C "$OPT_REPO" worktree lock --reason "$(reason sess-roots)" "$OPTION_ROOT/mine-option"
# shellcheck disable=SC2016  # the unexpanded placeholder is the input under test
run "$CWD_REPO" sess-roots CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT='${user_config.worktree_root}'
assert_contains "an unexpanded worktree_root placeholder scans nothing" "$(stanza "$OPT_REPO" mine-option)" "session sess-roots since"

run "$CWD_REPO" sess-end CLAUDE_PLUGIN_OPTION_SESSION_END_RELEASE_CLAIMS_ENABLED=false
assert_exit "the disabled hook exits 0" 0 "$RC"
assert_contains "the disabled hook releases nothing" "$(stanza "$OTHER_REPO" mine-root)" "session sess-end since"

[[ $FAILED -eq 0 ]] || exit 1
