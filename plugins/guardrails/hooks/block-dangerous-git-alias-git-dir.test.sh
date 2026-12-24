#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/block-dangerous-git.sh
set -uo pipefail
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf -- "${TEST_TMPDIR:?}"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free

GUARD_UNDER_TEST="$HOOK_DIR/block-dangerous-git.sh"
SHA1_OID=0123456789abcdef0123456789abcdef01234567
REPO_SHA1="$TEST_TMPDIR/repo-sha1"
REPO_SHA256="$TEST_TMPDIR/repo-sha256"
git init -q --object-format=sha1 "$REPO_SHA1" || bad "fixture: could not create the SHA-1 repository"
git init -q --object-format=sha256 "$REPO_SHA256" || bad "fixture: could not create the SHA-256 repository"

run() {
  expect "$1" "$3" --command "$2" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1"
}

run "an alias nested in an alias keeps the outer --git-dir (40-hex is a name in that SHA-256 repo, blocked)" "git --git-dir=$REPO_SHA256/.git -c alias.a='!git -c alias.b=\"!git push --force-with-lease=main:$SHA1_OID origin main\" b' a" 2
run "the same nested alias on a SHA-1 --git-dir (object id there, allowed)" "git --git-dir=$REPO_SHA1/.git -c alias.a='!git -c alias.b=\"!git push --force-with-lease=main:$SHA1_OID origin main\" b' a" 0
run "the innermost --git-dir of nested aliases wins (SHA-1 inside SHA-256, allowed)" "git --git-dir=$REPO_SHA256/.git -c alias.a='!git -c alias.b=\"!git --git-dir=$REPO_SHA1/.git push --force-with-lease=main:$SHA1_OID origin main\" b' a" 0
run "the innermost --git-dir of nested aliases wins (SHA-256 inside SHA-1, blocked)" "git --git-dir=$REPO_SHA1/.git -c alias.a='!git -c alias.b=\"!git --git-dir=$REPO_SHA256/.git push --force-with-lease=main:$SHA1_OID origin main\" b' a" 2
run "a one-level alias with its own --git-dir (SHA-1 inside SHA-256, allowed)" "git --git-dir=$REPO_SHA256/.git -c alias.y='!git --git-dir=$REPO_SHA1/.git push --force-with-lease=main:$SHA1_OID origin main' y" 0
run "a one-level alias with its own --git-dir (SHA-256 inside SHA-1, blocked)" "git --git-dir=$REPO_SHA1/.git -c alias.y='!git --git-dir=$REPO_SHA256/.git push --force-with-lease=main:$SHA1_OID origin main' y" 2

report
