#!/usr/bin/env bash
# test-scope: plugins/source-control/hooks/hooks.json
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$SCRIPT_DIR/worktree-create-gate.sh"

FAILED=0
CASE_NUM=0
# shellcheck source=../scripts/test-helpers.sh
source "$SCRIPT_DIR/../scripts/test-helpers.sh"

command -v git >/dev/null 2>&1 || skip_suite "git not available"

TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

native_path() {
  if command -v cygpath >/dev/null 2>&1; then
    cygpath -m "$1"
  else
    printf '%s' "$1"
  fi
}

TEST_TMPDIR_NATIVE="$(native_path "$TEST_TMPDIR")"

mkrepo() {
  local repo
  repo="$(mktemp -d "$TEST_TMPDIR/repoXXXXXX")" || exit 2
  {
    git -C "$repo" init -q -b main
    set_fixture_identity "$repo"
    printf 'seed\n' >"$repo/README.md"
    git -C "$repo" add README.md
    git -C "$repo" commit -qm init
  } >/dev/null 2>&1
  printf '%s' "$repo"
}

payload() {
  printf '{"session_id":"s1","transcript_path":"t","cwd":"%s","hook_event_name":"WorktreeCreate","name":"%s"}' \
    "$2" "$1"
}

REPO="$(mkrepo)" || exit 2
ROOT="$TEST_TMPDIR_NATIVE/external-root"

OUT="$(payload "feat/gate-basic" "$REPO" |
  CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT="$ROOT" bash "$HOOK" 2>/dev/null)"
STATUS=$?
assert_exit "a configured root creates the worktree" 0 "$STATUS"
assert_contains "the path is under the configured root" "$OUT" "external-root"
assert_eq "stdout is the path and nothing else" "1" "$(printf '%s\n' "$OUT" | grep -c .)"

assert_contains "git registered the worktree at the printed path" \
  "$(git -C "$REPO" worktree list)" "external-root"
assert_not_contains "nothing landed in the in-repo default" \
  "$(git -C "$REPO" worktree list)" ".claude/worktrees"
assert_contains "the gate stamps the payload session id on the lock" \
  "$(git -C "$REPO" worktree list --porcelain)" "session s1 since"

REPO_BADSID="$(mkrepo)" || exit 2
OUT="$(printf '{"session_id":"bad id","transcript_path":"t","cwd":"%s","hook_event_name":"WorktreeCreate","name":"feat/bad-sid"}' "$REPO_BADSID" |
  CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT="$ROOT" bash "$HOOK" 2>"$TEST_TMPDIR/badsid.err")"
STATUS=$?
assert_exit "a session id outside the helper grammar refuses" 1 "$STATUS"
assert_silent "a bad session id prints no path" "$OUT"
assert_contains "the refusal names the session id" "$(cat "$TEST_TMPDIR/badsid.err")" "session_id"
assert_eq "a bad session id creates nothing" "1" \
  "$(git -C "$REPO_BADSID" worktree list | grep -c .)"

REPO2="$(mkrepo)" || exit 2
DATA_DIR="$(mktemp -d "$TEST_TMPDIR/dataXXXXXX")" || exit 2
DATA_DIR_NATIVE="$(native_path "$DATA_DIR")"

OUT="$(payload "feat/gate-fallback" "$REPO2" |
  CLAUDE_PLUGIN_DATA="$DATA_DIR_NATIVE" bash "$HOOK" 2>/dev/null)"
assert_contains "an unconfigured root falls back to the plugin data dir" "$OUT" "worktrees"
assert_not_contains "the fallback is not inside the repository" "$OUT" "$(basename "$REPO2")/"

REPO3="$(mkrepo)" || exit 2
OUT="$(payload "feat/gate-token" "$REPO3" |
  CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT='${user_config.worktree_root}' \
    CLAUDE_PLUGIN_DATA="$DATA_DIR_NATIVE" bash "$HOOK" 2>/dev/null)"
assert_not_contains "an unexpanded placeholder is not used as a directory" "$OUT" 'user_config'
assert_contains "an unexpanded placeholder falls through to the data dir" "$OUT" "worktrees"

REPO_KEYED="$(mkrepo)" || exit 2
KEY_ROOT="$TEST_TMPDIR_NATIVE/gate-key-root"
git -C "$REPO_KEYED" config worktreeroot.path "$KEY_ROOT"
OUT="$(payload "feat/gate-keyed" "$REPO_KEYED" |
  CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT="$ROOT" bash "$HOOK" 2>/dev/null)"
STATUS=$?
assert_exit "a keyed repository creates the worktree" 0 "$STATUS"
assert_contains "worktreeroot.path wins over the plugin option" "$OUT" "gate-key-root"
assert_not_contains "the plugin option's root is not used when the key is set" \
  "$OUT" "external-root"

REPO_NAMED="$(mkrepo)" || exit 2
mkdir -p "$REPO_NAMED/docs/conventions"
printf 'worktree_branch_naming: conventional-commits\n' >"$REPO_NAMED/docs/conventions/source-control.yaml"
git -C "$REPO_NAMED" add docs/conventions/source-control.yaml >/dev/null 2>&1
git -C "$REPO_NAMED" commit -qm "add the source-control convention" >/dev/null 2>&1
OUT="$(payload "agent-a1b2c3" "$REPO_NAMED" |
  CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT="$ROOT" bash "$HOOK" 2>/dev/null)"
assert_exit "a repository with a branch-naming rule creates the worktree" 0 "$?"
assert_eq "stdout is still the path alone" "1" "$(printf '%s\n' "$OUT" | grep -c .)"
assert_eq "the agent name takes the repository's default type" "chore/agent-a1b2c3" \
  "$(git -C "$OUT" rev-parse --abbrev-ref HEAD 2>/dev/null)"

REPO_AGAIN="$(mkrepo)" || exit 2
GATE_CFG="$TEST_TMPDIR/gate-config"
mkdir -p "$GATE_CFG/projects/p"
FIRST="$(payload "feat/gate-again" "$REPO_AGAIN" |
  CLAUDE_CONFIG_DIR="$GATE_CFG" CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT="$ROOT" bash "$HOOK" 2>/dev/null)"
SECOND="$(payload "feat/gate-again" "$REPO_AGAIN" |
  CLAUDE_CONFIG_DIR="$GATE_CFG" CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT="$ROOT" bash "$HOOK" 2>/dev/null)"
assert_exit "the same payload twice succeeds" 0 "$?"
assert_eq "the second run prints the first run's path" "$FIRST" "$SECOND"
assert_eq "the second run registers no second worktree" "2" \
  "$(git -C "$REPO_AGAIN" worktree list | grep -c .)"

: >"$GATE_CFG/projects/p/s1.jsonl"
ERR="$(printf '{"session_id":"s2","transcript_path":"t","cwd":"%s","hook_event_name":"WorktreeCreate","name":"feat/gate-again"}' "$REPO_AGAIN" |
  CLAUDE_CONFIG_DIR="$GATE_CFG" CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT="$ROOT" bash "$HOOK" 2>&1 >/dev/null)"
assert_contains "another live session's worktree is named in the refusal" "$ERR" "session s1 since"
assert_contains "the exit-4 text covers a held target" "$ERR" "held by another worktree or session"

REPO4="$(mkrepo)" || exit 2
OUT="$(payload "feat/gate-noroot" "$REPO4" | env -u CLAUDE_PLUGIN_DATA bash "$HOOK" 2>/dev/null)"
STATUS=$?
assert_exit "no root and no data dir refuses" 1 "$STATUS"
assert_silent "a refusal prints no path" "$OUT"

OUT="$(printf '{"session_id":"s1","cwd":"%s","hook_event_name":"WorktreeCreate"}' "$REPO4" |
  CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT="$ROOT" bash "$HOOK" 2>/dev/null)"
STATUS=$?
assert_exit "a payload with no .name refuses rather than guessing" 1 "$STATUS"
assert_silent "a nameless payload prints no path" "$OUT"

REPO5="$(mkrepo)" || exit 2
OUT="$(payload "feat/bad..name" "$REPO5" |
  CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT="$ROOT" bash "$HOOK" 2>/dev/null)"
STATUS=$?
assert_exit "an illegal branch name fails the creation" 1 "$STATUS"
assert_silent "an illegal name prints no path" "$OUT"

NOTREPO="$(mktemp -d "$TEST_TMPDIR/notrepoXXXXXX")" || exit 2
ERR="$(payload "feat/gate-nonrepo" "$NOTREPO" |
  CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT="$ROOT" bash "$HOOK" 2>&1 >/dev/null)"
assert_contains "a non-repository is named as such, not as an opaque exit code" \
  "$ERR" "not a git repository"
assert_contains "a non-repository names the harness-side stand-down as the remedy" \
  "$ERR" 'worktree.bgIsolation'
assert_not_contains "the constant-zero exit status is gone" "$ERR" "exited 0"

REPO8="$(mkrepo)" || exit 2
ERR="$(payload "feat/gate-noroot2" "$REPO8" | env -u CLAUDE_PLUGIN_DATA bash "$HOOK" 2>&1 >/dev/null)"
assert_contains "a missing root names worktree_root as the remedy" "$ERR" "worktree_root"
assert_not_contains "a missing root is not reported as a non-repository" \
  "$ERR" "not a git repository"

REPO9="$(mkrepo)" || exit 2
ERR="$(payload "feat/bad..name" "$REPO9" |
  CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT="$ROOT" bash "$HOOK" 2>&1 >/dev/null)"
assert_contains "an illegal branch name is reported as a name problem" "$ERR" "worktree name git accepts"
assert_not_contains "an illegal name is not reported as a missing root" \
  "$ERR" "refused with exit 3"

ERR="$(printf '' | CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT="$ROOT" bash "$HOOK" 2>&1 >/dev/null)"
STATUS=$?
assert_exit "an empty payload refuses" 1 "$STATUS"
assert_contains "an empty payload is reported as an empty payload" \
  "$ERR" "empty or could not be buffered"
assert_not_contains "an empty payload is NOT misreported as a missing .name field" \
  "$ERR" "parsed but carried no .name"

ERR="$(printf '{"session_id":"s1","cwd":"%s","hook_event_name":"WorktreeCreate"}' "$REPO9" |
  CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT="$ROOT" bash "$HOOK" 2>&1 >/dev/null)"
assert_contains "a nameless payload is reported as a nameless payload" \
  "$ERR" "parsed but carried no .name"

REPO7="$(mkrepo)" || exit 2
OUT="$(printf '{"name":"feat/gate-order","hook_event_name":"WorktreeCreate","cwd":"%s","transcript_path":"x-name-cwd-y"}' "$REPO7" |
  CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT="$ROOT" bash "$HOOK" 2>/dev/null)"
assert_contains "field order does not matter" "$OUT" "gate-order"

REPO_CAP="$(mkrepo)" || exit 2
ERR="$(payload "feat/gate-deps-cap" "$REPO_CAP" |
  WORKTREE_CREATE_DEPS_CAP_SECONDS=900 CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT="$ROOT" bash "$HOOK" 2>&1 >/dev/null)"
assert_exit "a deps cap above the ceiling still creates the worktree" 0 "$?"
assert_contains "a deps cap above the ceiling is clamped" "$ERR" "above the 240s ceiling"

REPO_CAP_OK="$(mkrepo)" || exit 2
ERR="$(payload "feat/gate-deps-cap-ok" "$REPO_CAP_OK" |
  WORKTREE_CREATE_DEPS_CAP_SECONDS=60 CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT="$ROOT" bash "$HOOK" 2>&1 >/dev/null)"
assert_not_contains "a deps cap under the ceiling is left alone" "$ERR" "ceiling"

HOOKS_JSON="$SCRIPT_DIR/hooks.json"
HELPER_SCRIPT="$SCRIPT_DIR/../scripts/worktree-create.sh"
fetch_cap="$(sed -n 's/^FETCH_CAP_SECONDS=\([0-9][0-9]*\)$/\1/p' "$HELPER_SCRIPT")"
deps_max="$(sed -n 's/^DEPS_CAP_MAX_SECONDS=\([0-9][0-9]*\)$/\1/p' "$HOOK")"
create_timeout=""
if command -v jq >/dev/null 2>&1; then
  create_timeout="$(jq -r '.hooks.WorktreeCreate[0].hooks[0].timeout' "$HOOKS_JSON" | tr -d '\r')"
fi
if [[ -z "$create_timeout" ]]; then
  skip_case "the WorktreeCreate timeout check needs jq"
elif [[ "$fetch_cap" =~ ^[0-9]+$ && "$deps_max" =~ ^[0-9]+$ && "$create_timeout" =~ ^[0-9]+$ ]]; then
  margin=30
  if ((create_timeout >= fetch_cap + deps_max + margin)); then
    pass "the WorktreeCreate timeout ($create_timeout s) covers the fetch cap, the deps-cap ceiling and a ${margin}s margin"
  else
    fail "the WorktreeCreate timeout covers the fetch cap, the deps-cap ceiling and a ${margin}s margin" \
      ">= $((fetch_cap + deps_max + margin))" "$create_timeout"
  fi
else
  fail "the timeout check reads FETCH_CAP_SECONDS, DEPS_CAP_MAX_SECONDS and the WorktreeCreate timeout" \
    "three integers" "fetch=$fetch_cap deps_max=$deps_max timeout=$create_timeout"
fi

assert_real_worktree_root_clean "$TEST_TMPDIR"

[[ $FAILED -eq 0 ]] || exit 1
