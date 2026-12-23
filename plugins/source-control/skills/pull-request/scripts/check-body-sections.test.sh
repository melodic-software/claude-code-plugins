#!/usr/bin/env bash
set -uo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
CREATE_MD="$SKILL_DIR/reference/create-body-and-gate.md"

PASS=0
FAIL=0

GATE=$(awk '
  /^#### 2\.4\.2\.2 / { in_sec = 1; next }
  in_sec && /^```bash$/ { in_block = 1; next }
  in_block && /^```$/ { exit }
  in_block { print }
' "$CREATE_MD")
GATE="${GATE//<skill-dir>/$SKILL_DIR}"
if [[ -z "$GATE" ]]; then
  echo "FAIL: no bash block found under §2.4.2.2 in $CREATE_MD" >&2
  exit 1
fi

body_file=$(mktemp)
trap 'rm -f "$body_file"' EXIT

skill_verdict() {
  printf '%s' "$1" >"$body_file"
  shift
  # shellcheck disable=SC2034  # read by the evaluated create.md block
  (
    BODY_FILE="$body_file"
    REQUIRED_SECTIONS=("$@")
    REQUIRED_SECTIONS_SOURCE="test fixture"
    eval "$GATE"
  ) >/dev/null 2>&1 && echo PASS || echo FAIL
}

tail_ok=$'## Fix\nfix\n\n## Verification\nran it\n\n## Related\nN/A'
mk() { printf 'Closes #1\n\n## Summary\n%s\n\n%s' "$1" "$tail_ok"; }
head_ok=$'Closes #1\n\n## Summary\nx\n\n## Fix\nx\n\n## Verification\nx\n\n'

check() {
  local name="$1" want="$2" body="$3" skill
  skill=$(skill_verdict "$body" Summary Fix Verification Related)
  if [[ "$skill" == "$want" ]]; then
    echo "PASS: $name ($want)"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $name: want $want, create.md gate $skill"
    FAIL=$((FAIL + 1))
  fi
}

check "Summary is only a backtick fence" FAIL "$(mk $'```\nonly code\n```')"
check "Summary is only a tilde fence" FAIL "$(mk $'~~~\nonly code\n~~~')"
check "Summary is only indented code" FAIL "$(mk '    only indented code')"
# shellcheck disable=SC2016  # a literal backtick span is the case under test
check "Summary is only an inline code span" FAIL "$(mk '`only inline`')"
check "Summary holds an h1 and nothing else" FAIL "$(mk '# Not prose, an h1')"
check "Summary holds prose" PASS "$(mk 'Real prose.')"
check "lowercase ## summary heading" PASS "$(printf 'Closes #1\n\n## summary\nReal prose.\n\n%s' "$tail_ok")"
check "heading with a trailing space" PASS "$(printf 'Closes #1\n\n## Summary \nReal prose.\n\n%s' "$tail_ok")"
check "Fix is only tab-indented code" FAIL "$(printf 'Closes #1\n\n## Summary\nx\n\n## Fix\n\tcode\n\n## Verification\nx\n\n## Related\nx')"
check "a deeper subsection is Related's content" PASS "${head_ok}"$'## Related\n\n### Prior art\n\n- x\n\n## Test plan\n\n- ran it'
check "a same-level heading terminates Related, leaving it empty" FAIL "${head_ok}"$'## Related\n## Extra\n\n- x'
check "Related is matched case-insensitively" PASS "${head_ok}"$'##   RELATED\n\n- x'
check "a Related heading with trailing text is not the section" FAIL "${head_ok}"$'## Related work\n\n- x'

check_configured() {
  local name="$1" want="$2" body="$3" got
  shift 3
  got=$(skill_verdict "$body" "$@")
  if [[ "$got" == "$want" ]]; then
    echo "PASS: $name ($want)"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $name: want $want, create.md gate $got"
    FAIL=$((FAIL + 1))
  fi
}
check_configured "configured heading present" PASS $'Closes #1\n\n## Notes\nwritten' Notes
check_configured "configured heading only in a fence" FAIL $'Closes #1\n\n```\n## Notes\nwritten\n```' Notes
check_configured "resolved none checks no section" PASS $'Closes #1\n'
check_configured "resolved none still needs a linkage line" FAIL ""
check_configured "a bare Refs without a colon is not linkage" FAIL $'Refs #1\n'
check_configured "a Refs: line is linkage" PASS $'Refs: #1\n'
check_configured "a No related issue line is linkage" PASS $'No related issue: cleanup\n'
check_configured "a closing keyword inside a fence is not linkage" FAIL $'```\nCloses #1\n```\n'
check_configured "a negated closing keyword fails" FAIL $'Refs: #1\n\nDoes not fix #2\n'
# shellcheck disable=SC2034  # read by the evaluated create.md block
CLOSES_LINE="Closes ENG-123"
check_configured "a tracker's own link line is linkage" PASS $'Closes ENG-123\n'
check_configured "a tracker's link line must stand alone" FAIL $'See Closes ENG-123 there\n'
# shellcheck disable=SC2034  # read by the evaluated create.md block
CLOSES_LINE=""
check_configured "configured heading with ? present" PASS $'Closes #1\n\n## What changed?\nwritten' 'What changed?'
check_configured "configured heading with ( ) present" PASS $'Closes #1\n\n## Fix (details)\nwritten' 'Fix (details)'
check_configured "? does not make a letter optional" FAIL $'Closes #1\n\n## What change\nwritten' 'What changed?'

check_contract() {
  local name="$1" want="$2" body="$3" got
  if printf '%s' "$body" | bash "$SCRIPT_DIR/check-body-sections.sh" --contract >/dev/null 2>&1; then
    got=PASS
  else
    got=FAIL
  fi
  if [[ "$got" == "$want" ]]; then
    echo "PASS: --contract $name ($want)"
    PASS=$((PASS + 1))
  else
    echo "FAIL: --contract $name: want $want, got $got"
    FAIL=$((FAIL + 1))
  fi
}

check_contract "valid body with Closes #1" PASS "$(mk 'Real prose.')"
check_contract "valid body with No related issue" PASS $'No related issue: maintenance.\n\n## Summary\nx\n\n## Fix\nx\n\n## Verification\nx\n\n## Related\nN/A'
check_contract "missing ## Fix fails" FAIL $'Closes #1\n\n## Summary\nx\n\n## Verification\nx\n\n## Related\nN/A'
check_contract "missing issue linkage fails" FAIL $'## Summary\nx\n\n## Fix\nx\n\n## Verification\nx\n\n## Related\nN/A'
check_contract "negated closing keyword fails" FAIL $'Does not fix #1\n\n## Summary\nx\n\n## Fix\nx\n\n## Verification\nx\n\n## Related\nN/A'

echo "check-body-sections: $PASS passed, $FAIL failed"
((FAIL == 0))
