#!/usr/bin/env bash
# test-scope: plugins/review/skills/security-review/SKILL.md
set -uo pipefail

SKILL="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/skills/security-review/SKILL.md"
BODY="$(tr -s ' \n' ' ' <"$SKILL")"

FAILED=0
assert_contains() {
  case "$BODY" in
    *"$2"*) printf 'PASS: %s\n' "$1" ;;
    *)
      FAILED=$((FAILED + 1))
      printf 'FAIL: %s\n  expected to contain: %s\n' "$1" "$2" >&2
      ;;
  esac
}

assert_contains "no declaration means no friction exemption" \
  "With none, no friction exemption applies"
assert_contains "an undeclared hold removal is a finding at its own line" \
  "is a finding of its own at the file and line the hold sat on, with its own \`severity:\` line"
assert_contains "the takeover-set carve-out stays" \
  "or on a file in the declared takeover set, is never a friction hold"

if ((FAILED)); then
  printf '%d assertion(s) failed\n' "$FAILED" >&2
  exit 1
fi
echo "All owner-threat-model assertions passed"
