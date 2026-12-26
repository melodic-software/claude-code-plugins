#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/block-dangerous-git.sh plugins/guardrails/core/dangerous-git-rules.mjs
set -uo pipefail
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf -- "${TEST_TMPDIR:?}"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free

GUARD_UNDER_TEST="$HOOK_DIR/block-dangerous-git.sh"
REPO="$TEST_TMPDIR/repo"
mkdir -p "$TEST_TMPDIR/home"
git init -q "$REPO" || bad "fixture: could not create repo"

run_case() {
  local want="$1" cmd="$2" tool
  for tool in Bash PowerShell; do
    expect_both "$tool: $cmd" "$want" --tool "$tool" --command "$cmd" --cwd "$REPO" --chdir "$REPO" -- HOME="$TEST_TMPDIR/home"
  done
}

for refs in ":feature" "--delete feature" "-d feature" ":feature :old" "--delete feature old" "main :old" "-- :feature"; do
  run_case 0 "git push origin $refs"
done
run_case 0 "git push -u origin :feature"

for refs in ":feature" "--delete feature" ":feature :old" "--delete feature old"; do
  run_case 2 "git push --force origin $refs"
  run_case 2 "git push origin $refs -f"
  run_case 2 "git push origin $refs +main"
  run_case 2 "git push origin $refs; git push --force origin main"
  run_case 2 "git push origin $refs --force-with-lease"
done
run_case 2 "git push origin +:feature"
run_case 2 "git push origin -- :feature +main"

report
