#!/usr/bin/env bash
# test-scope: plugins/harness-ops/skills/observability/scripts/redact.jq
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/harness-ops/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'FAIL: [%d] %s — expected %q got %q\n' "$CASE_NUM" "$1" "$2" "$3" >&2
  FAILED=$((FAILED + 1))
}

redact() { printf '%s\n' "$1" | bash "$SCRIPT_DIR/redact.sh" | tr -d '\r'; }
same() { assert_eq "$1 stays readable" "$2" "$(redact "$2")"; }

same "a long repository path" "plugins/harness-ops/skills/observability/context/operator-setup-emission-privacy.md"
same "a path holding digits" "docs/upstream/haiku-5-5-launch/observability-notes-2026.md"
same "a short commit SHA" "commit 82051314615"
same "a report table row" "| claude-opus-5-6 | high | 1200 | 400 | \$1.25 |"
same "a long lowercase branch name with a slash" "refactor/shorten-the-setup-text-of-every-skill"
token="$(printf 'a1%.0s' {1..20})"
slashed="$(printf 'Ab3/%.0s' {1..10})"
assert_eq "a 40-character key holding slashes is redacted" "key [redacted-token] end" "$(redact "key $slashed end")"
assert_eq "a key with a short and a long segment is redacted whole" "key [redacted-token] end" "$(redact "key Zq${slashed:0:24}xW/$token end")"
assert_eq "a mixed-case path with a digit reads like a key and is redacted" "bash [redacted-token].sh" "$(redact "bash /Srv/Agent2/Projects/webapp/scripts/lint-hook.sh")"
assert_eq "a full session id is redacted" "[redacted-token]" "$(redact 0a1b2c3d-1111-4222-8333-444455556666)"
assert_eq "a run of 32 characters with a digit is redacted, a branch name included" "[redacted-token]" "$(redact worktree-fix-1234-shorten-the-setup-text)"
assert_eq "a 40-character hex token is redacted" "key [redacted-token] end" "$(redact "key $token end")"
assert_eq "a credential assignment is redacted" "GITHUB_TOKEN=[redacted]" "$(redact "GITHUB_TOKEN=short")"
assert_eq "URL userinfo is redacted" "https://[redacted]@example.test/x" "$(redact "https://user:pw@example.test/x")"
assert_eq "every line is processed" 2 "$(redact "$(printf 'x_KEY=a\ny_KEY=b')" | grep -c redacted)"

if ((FAILED)); then exit 1; fi
echo "All $CASE_NUM checks passed."
