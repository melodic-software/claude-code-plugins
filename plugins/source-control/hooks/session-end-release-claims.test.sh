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
    HOME="$FAKE_HOME" GIT_CONFIG_GLOBAL="$GLOBAL_CFG" "$@" bash "$HOOK" <<<"$payload" 2>&1)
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

run "$CWD_REPO" sess-end CLAUDE_PLUGIN_OPTION_SESSION_END_RELEASE_CLAIMS_ENABLED=false
assert_exit "the disabled hook exits 0" 0 "$RC"
assert_contains "the disabled hook releases nothing" "$(stanza "$OTHER_REPO" mine-root)" "session sess-end since"

[[ $FAILED -eq 0 ]] || exit 1
