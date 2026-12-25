#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/*.sh plugins/guardrails/.claude-plugin/plugin.json plugins/guardrails/hooks/hooks.json plugins/guardrails/prerequisites.json
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf -- "${TEST_TMPDIR:?}"' EXIT
# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free

mkdir -p "$TEST_TMPDIR/tree/build/x"
git init -q "$TEST_TMPDIR/tree"
both_guards() {
  guard_invoke --via dispatched --cwd "$TEST_TMPDIR/tree" --command "$3" \
    --hook block-dangerous-git.sh --also block-root-delete-target.sh
  assert_exit "both guards: $1" "$2" "$GUARD_RC"
}
both_guards "an in-tree delete after a program into jq passes" 0 "python3 x.py | jq .; rm -rf build/x"
both_guards "an in-tree delete a program prints into sh passes" 0 "python3 -c 'print(\"rm -rf build/x\")' | sh"
both_guards "a root delete a program prints into sh is refused" 2 "python3 -c 'print(\"rm -rf /\")' | sh"

report
