#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/block-dangerous-git.sh plugins/guardrails/hooks/dangerous-git-local-source.sh plugins/guardrails/hooks/discard-loss.sh plugins/guardrails/hooks/pinned-lease.sh plugins/guardrails/hooks/refuse.sh plugins/guardrails/hooks/abort-boundary.sh

set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
GUARD_UNDER_TEST="$HOOK_DIR/block-dangerous-git.sh"

run_case() {
  local label="$1" cmd="$2" want="$3"
  guard_invoke --command "$cmd"
  assert_exit "$label" "$want" "$GUARD_RC"
}

run_case "git push origin :feature (delete refspec, allowed)" "git push origin :feature" 0
run_case "git push origin --delete feature (delete flag, allowed)" "git push origin --delete feature" 0
run_case "git push -d origin feature (short delete flag, allowed)" "git push -d origin feature" 0
run_case "git push origin :a :b (multiple delete refspecs, allowed)" "git push origin :a :b" 0
run_case "git push origin --delete a b (multiple delete flags, allowed)" "git push origin --delete a b" 0
run_case "git push origin main :old (delete refspec after another, allowed)" "git push origin main :old" 0
run_case "git push origin -- :feature (delete refspec after --, allowed)" "git push origin -- :feature" 0
run_case "git push -u origin :feature (delete refspec after option, allowed)" "git push -u origin :feature" 0
run_case "git push --force origin :feature (force alongside delete refspec, blocked)" "git push --force origin :feature" 2
run_case "git push origin +main :old (force refspec alongside delete refspec, blocked)" "git push origin +main :old" 2
run_case "git push --force --delete origin feature (force alongside --delete, blocked)" "git push --force --delete origin feature" 2
run_case "git push -fd origin feature (bundled short force with delete, blocked)" "git push -fd origin feature" 2

report
