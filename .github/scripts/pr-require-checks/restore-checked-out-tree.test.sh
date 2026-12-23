#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/restore-checked-out-tree.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/restore-checked-out-tree.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

mkdir -p "$TMP/repo"
(
  cd "$TMP/repo" || exit 1
  git init -q -b main
  git config user.name test
  git config user.email test@example.com
  printf 'tracked\n' >file.txt
  git add file.txt
  git commit -q -m init
  git rev-parse HEAD >"$TMP/sha"
  mkdir -p .managed-files-guard-standards
  printf 'x\n' >.managed-files-guard-standards/tmp
  printf 'modified\n' >file.txt
)
sha="$(cat "$TMP/sha")"

(
  cd "$TMP/repo" || exit 1
  GITHUB_SHA="$sha" bash "$SCRIPT"
)
rc=$?
if [[ "$rc" -eq 0 && ! -e "$TMP/repo/.managed-files-guard-standards" && "$(cat "$TMP/repo/file.txt")" == "tracked" ]]; then
  ok "removes guard temp dir and restores clean detached commit"
else
  bad "removes guard temp dir and restores clean detached commit" "rc=$rc"
fi

printf 'stray\n' >"$TMP/repo/stray.txt"
out="$(
  cd "$TMP/repo" || exit 1
  GITHUB_SHA="$sha" bash "$SCRIPT" 2>&1
)"
rc=$?
if [[ "$rc" -eq 1 && "$out" == *"::error::the managed-files guard left changes in the tree:"*"stray.txt"* ]]; then
  ok "fails closed when untracked stray files remain"
else
  bad "fails closed when untracked stray files remain" "rc=$rc out=$out"
fi

test_harness::report
