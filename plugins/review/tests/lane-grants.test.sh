#!/usr/bin/env bash
# test-scope: plugins/review/skills/code-review/SKILL.md
# test-scope: plugins/review/skills/security-review/SKILL.md
set -uo pipefail

SKILLS="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/skills"
FORBIDDEN=('gh pr review' 'gh pr comment')

FAILED=0
pass() { printf 'PASS: %s\n' "$1"; }
fail() {
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  detail: %s\n' "$1" "$2" >&2
}

allowed_tools() {
  awk '
    NR == 1 && /^---[[:space:]]*$/ { fm = 1; next }
    fm && /^---[[:space:]]*$/ { exit }
    fm && /^allowed-tools:/ { print; exit }
  ' "$1"
}

for skill in code-review security-review; do
  line="$(allowed_tools "$SKILLS/$skill/SKILL.md")"
  if [[ -z "$line" ]]; then
    fail "$skill declares allowed-tools" "no allowed-tools line in frontmatter"
    continue
  fi
  for cmd in "${FORBIDDEN[@]}"; do
    case "$line" in
      *"$cmd"*) fail "$skill does not grant $cmd" "$line" ;;
      *) pass "$skill does not grant $cmd" ;;
    esac
  done
done

if ((FAILED)); then
  printf '%d assertion(s) failed\n' "$FAILED" >&2
  exit 1
fi
echo "All lane-grants assertions passed"
