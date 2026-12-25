#!/usr/bin/env bash
set -uo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
CREATE_MD="$SKILL_DIR/reference/create-body-and-gate.md"

PASS=0
FAIL=0

gate_block() {
  awk -v head="#### $1 " '
    index($0, head) == 1 { in_sec = 1; next }
    in_sec && /^```bash$/ { in_block = 1; next }
    in_block && /^```$/ { exit }
    in_block { print }
  ' "$CREATE_MD"
}
GATE=$(gate_block 2.4.2.2)
GATE="${GATE//<skill-dir>/$SKILL_DIR}"
LINK_GATE=$(gate_block 2.4.2.1)
if [[ -z "$GATE" || -z "$LINK_GATE" ]]; then
  echo "FAIL: no bash block found under §2.4.2.1 or §2.4.2.2 in $CREATE_MD" >&2
  exit 1
fi

body_file=$(mktemp)
trap 'rm -f "$body_file"' EXIT

skill_verdict() {
  printf '%s' "$1" >"$body_file"
  shift
  # shellcheck disable=SC2034  # false-positive: the evaluated create.md block reads them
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

report() {
  local name="$1" want="$2" got="$3" said="$4"
  if [[ "$got" == "$want" ]]; then
    echo "PASS: $name ($want)"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $name: want $want, $said $got"
    FAIL=$((FAIL + 1))
  fi
}

check_configured() {
  local name="$1" want="$2" body="$3"
  shift 3
  report "$name" "$want" "$(skill_verdict "$body" "$@")" "create.md gate"
}

check() {
  check_configured "$1" "$2" "$3" Summary Fix Verification Related
}

check "Summary is only a backtick fence" FAIL "$(mk $'```\nonly code\n```')"
check "Summary is only a tilde fence" FAIL "$(mk $'~~~\nonly code\n~~~')"
check "Summary is only indented code" FAIL "$(mk '    only indented code')"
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

check_configured "configured heading present" PASS $'## Notes\nwritten' Notes
check_configured "configured heading only in a fence" FAIL $'```\n## Notes\nwritten\n```' Notes
check_configured "resolved none checks nothing" PASS ""
check_configured "configured heading with ? present" PASS $'## What changed?\nwritten' 'What changed?'
check_configured "configured heading with ( ) present" PASS $'## Fix (details)\nwritten' 'Fix (details)'
check_configured "? does not make a letter optional" FAIL $'## What change\nwritten' 'What changed?'

check_linkage() {
  local name="$1" want="$2" got
  printf '%s\n' "$3" >"$body_file"
  # shellcheck disable=SC2034  # false-positive: the evaluated create.md block reads them
  got=$(
    BODY_FILE="$body_file"
    CLOSES_LINE=""
    (eval "$LINK_GATE") >/dev/null 2>&1 && echo PASS || echo FAIL
  )
  report "linkage $name" "$want" "$got" "create.md gate"
}

check_linkage "bulleted Refs: marker" PASS '- Refs: #12'
check_linkage "bulleted Refs: marker with trailing prose" FAIL '- Refs: #12 more'

check_contract() {
  local name="$1" want="$2" body="$3" got
  if printf '%s' "$body" | bash "$SCRIPT_DIR/check-body-sections.sh" --contract >/dev/null 2>&1; then
    got=PASS
  else
    got=FAIL
  fi
  report "--contract $name" "$want" "$got" got
}

check_contract "valid body with Closes #1" PASS "$(mk 'Real prose.')"
check_contract "valid body with No related issue" PASS $'No related issue: maintenance.\n\n## Summary\nx\n\n## Fix\nx\n\n## Verification\nx\n\n## Related\nN/A'
check_contract "missing ## Fix fails" FAIL $'Closes #1\n\n## Summary\nx\n\n## Verification\nx\n\n## Related\nN/A'
check_contract "missing issue linkage fails" FAIL $'## Summary\nx\n\n## Fix\nx\n\n## Verification\nx\n\n## Related\nN/A'
check_contract "negated closing keyword fails" FAIL $'Does not fix #1\n\n## Summary\nx\n\n## Fix\nx\n\n## Verification\nx\n\n## Related\nN/A'

echo "check-body-sections: $PASS passed, $FAIL failed"
((FAIL == 0))
