#!/usr/bin/env bash
# test-scope: .claude/hooks/cap-node-test-concurrency.sh .claude/settings.json
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
hook="$here/cap-node-test-concurrency.sh"
failed=0

check() {
  local want="$1" cmd="$2" rc
  jq -n --arg c "$cmd" '{tool_name: "Bash", tool_input: {command: $c}}' | bash "$hook" >/dev/null 2>&1
  rc=$?
  if [[ "$rc" == "$want" ]]; then
    printf 'PASS: exit %s: %s\n' "$rc" "$cmd"
  else
    printf 'FAIL: expected exit %s, got %s: %s\n' "$want" "$rc" "$cmd"
    failed=1
  fi
}

check 2 'node --test-coverage-functions=0 --test-concurrency=0 --test-isolation=process .github/scripts'
check 2 'node --test --test-concurrency 0 lib/'
check 2 'node --test --test-concurrency=12 .github/scripts/pr-verify/'
check 2 'node --test .github/scripts/pr-verify/'
check 2 'npm ci && node --test'
check 0 'node --test --test-concurrency=4 .github/scripts/pr-verify/'
check 0 'node --test --test-concurrency=1'
check 0 'node --test .github/scripts/pr-verify/workflow.test.mjs'
check 0 'node --test -- lib/write-snapshot.test.mjs'
check 0 'node scripts/check.mjs --tests'
check 0 'git -C /tmp/x log --oneline -3'
check 2 'node --test --test-concurrency=4 one.test.mjs && node --test .github/scripts/'
check 2 'node scripts/check.mjs && node --test .github/scripts/'
check 2 '(cd lib && node --test)'
check 0 "printf '%s\n' '--test-concurrency=0'"
check 0 'grep -rn -- --test-concurrency=12 .claude/hooks'
check 0 'npm test --prefix .github/scripts/pr-verify'
check 0 'node scripts/node-test.mjs .github/scripts/pr-verify/'
check 0 'node ../../../scripts/node-test.mjs --test-concurrency=4'
check 0 'node --test --test-concurrency=3 .github/scripts/pr-verify/'

if jq -e '[.hooks.PreToolUse[]? | select(.matcher == "Bash") | .hooks[].command] | any(test("cap-node-test-concurrency.sh"))' \
  "$here/../settings.json" >/dev/null; then
  echo "PASS: settings.json runs the hook on Bash"
else
  echo "FAIL: settings.json does not run the hook on Bash"
  failed=1
fi

exit "$failed"
