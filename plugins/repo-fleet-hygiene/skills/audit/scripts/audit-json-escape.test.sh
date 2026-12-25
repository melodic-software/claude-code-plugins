#!/usr/bin/env bash
# test-scope: plugins/repo-fleet-hygiene/skills/audit/scripts/audit-fleet.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/repo-fleet-hygiene/skills/audit/scripts/audit-fleet.sh
source "$SCRIPT_DIR/audit-fleet.sh"

fails=0
check() {
  local name="$1" want="$2" got
  got="$(json_escape "$3")"
  if [[ "$got" == "$want" ]]; then
    printf 'PASS: json_escape %s\n' "$name"
  else
    printf 'FAIL: json_escape %s (want %s, got %s)\n' "$name" "$want" "$got" >&2
    fails=1
  fi
}

check "leaves an empty string alone" '' ''
check "leaves plain text alone" 'plain /tmp/x (feature/y); 100%' 'plain /tmp/x (feature/y); 100%'
check "leaves UTF-8 alone" 'répô' 'répô'
check "escapes a quote" 'a\"b' 'a"b'
check "escapes a backslash" 'D:\\worktrees\\b' 'D:\worktrees\b' # portability-ok: a literal Windows path, not a pattern
check "escapes tab, newline and carriage return" 'a\tb\nc\rd' $'a\tb\nc\rd'
check "escapes other control bytes" 'a\u0001b' $'a\001b'
check "keeps DEL" $'a\177b' $'a\177b'

exit "$fails"
