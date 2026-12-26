#!/usr/bin/env bash
set -uo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
CREATE_MD="$SKILL_DIR/reference/create-body-and-gate.md"
CHECK_SCRIPT="$SCRIPT_DIR/check-body-sections.sh"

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
LINK_GATE="${LINK_GATE//<skill-dir>/$SKILL_DIR}"
if [[ -z "$GATE" || -z "$LINK_GATE" ]]; then
  echo "FAIL: no bash block found under §2.4.2.1 or §2.4.2.2 in $CREATE_MD" >&2
  exit 1
fi

TEST_TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMP"' EXIT
body_file="$TEST_TMP/body.md"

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

SECTIONS=$'\n\n## Summary\n\nx\n\n## Fix\n\nx\n\n## Verification\n\nx\n\n## Related\n\n- x\n'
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

ok() {
  echo "PASS: $1"
  PASS=$((PASS + 1))
}

fail() {
  echo "FAIL: $1"
  FAIL=$((FAIL + 1))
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
check_linkage "valid closer plus negated closer fails §2.4.2.1" FAIL $'Closes #1\n\nThis does not close #2.'
check_linkage "valid closer plus masked negated closer passes §2.4.2.1" PASS $'Closes #1\n\n`does not close #2`'

check_contract() {
  local name="$1" want="$2" body="$3" got
  if printf '%s' "$body" | bash "$CHECK_SCRIPT" --contract >/dev/null 2>&1; then
    got=PASS
  else
    got=FAIL
  fi
  report "--contract $name" "$want" "$got" got
}

check_negated() {
  local name="$1" want="$2" body="$3" got
  if printf '%s' "$body" | bash "$CHECK_SCRIPT" --negated-only >/dev/null 2>&1; then
    got=PASS
  else
    got=FAIL
  fi
  report "--negated-only $name" "$want" "$got" got
}

check_contract "valid body with Closes #1" PASS "$(mk 'Real prose.')"
check_contract "valid body with No related issue" PASS $'No related issue: maintenance.\n\n## Summary\nx\n\n## Fix\nx\n\n## Verification\nx\n\n## Related\nN/A'
check_contract "valid body with No linked issue" PASS "No linked issue${SECTIONS}"
check_contract "missing ## Fix fails" FAIL $'Closes #1\n\n## Summary\nx\n\n## Verification\nx\n\n## Related\nN/A'
check_contract "missing issue linkage fails" FAIL $'## Summary\nx\n\n## Fix\nx\n\n## Verification\nx\n\n## Related\nN/A'
check_contract "negated closing keyword fails" FAIL $'Does not fix #1\n\n## Summary\nx\n\n## Fix\nx\n\n## Verification\nx\n\n## Related\nN/A'

for kw in Closes closes Closed Fixes fix fixed Resolves resolve resolved; do
  check_contract "keyword '$kw' accepted" PASS "$kw #5${SECTIONS}"
done
check_contract "colon form accepted" PASS "Closes: #5${SECTIONS}"
check_contract "owner/repo#N form accepted" PASS "Closes melodic-software/standards#5${SECTIONS}"
check_contract "Refs: #N on its own line accepted" PASS "Refs: #1234${SECTIONS}"
check_contract "Relates to: #N on its own line accepted" PASS "Relates to: #1234${SECTIONS}"
check_contract "Refs: owner/repo#N accepted" PASS "Refs: melodic-software/standards#5${SECTIONS}"
check_contract "Refs: marker indented three spaces accepted" PASS "   REFS:  #5  ${SECTIONS}"

for bullet_ref in '- Refs: #1234' '* Relates to: #1234' '+ Refs: melodic-software/standards#5' '  - Refs: #1234'; do
  check_contract "bulleted marker '${bullet_ref}' accepted" PASS "${bullet_ref}${SECTIONS}"
done
for bad_bullet_ref in '- Refs: #1234 extra prose' '* Relates to: #1234 trailing prose' '-Refs: #1234'; do
  check_contract "invalid bulleted marker '${bad_bullet_ref}' rejected" FAIL "${bad_bullet_ref}${SECTIONS}"
done

check_contract "Linear closing link line accepted" PASS "Closes ENG-123${SECTIONS}"
check_contract "Linear non-closing link line (no colon) accepted" PASS "Refs ENG-123${SECTIONS}"
check_contract "Jira non-closing link line accepted" PASS "Refs: SW2-12345${SECTIONS}"
check_contract "Relates to: with tracker key accepted" PASS "Relates to: ENG-123${SECTIONS}"
check_contract "scoped tracker key accepted" PASS "Closes local-markdown:tasks#42${SECTIONS}"

check_contract "not only exception allowed" PASS "This not only closes #5 but more.${SECTIONS}"
check_contract "negation before comma does not reach closer" PASS "Not a draft, closes #5${SECTIONS}"
check_contract "negation before period does not reach closer" PASS "No. Fixes #5${SECTIONS}"
check_contract "negation more than five words back does not reach closer" PASS "Not one two three four five closes #5${SECTIONS}"
check_contract "negation within five words blocks" FAIL "Not one two three four closes #5${SECTIONS}"
check_contract "ASCII contraction doesn't blocks" FAIL "This doesn't close #5${SECTIONS}"
check_contract "curly apostrophe contraction doesn’t blocks" FAIL $'This doesn\xe2\x80\x99t close #5'"${SECTIONS}"
check_contract "without trigger blocks" FAIL "Ship without fixing #5${SECTIONS}"
check_contract "deliberately trigger blocks" FAIL "Deliberately avoids; deliberately closes #5${SECTIONS}"
check_contract "intentionally trigger blocks" FAIL "Intentionally skips and resolves #5${SECTIONS}"
check_contract "trailing word char after #N is not a match" PASS $'Refs: #5\n\nThis does not close #12abc.'"${SECTIONS}"
check_contract "keyword glued to preceding word is not a match" PASS $'Refs: #5\n\nThis does not unclose #5.'"${SECTIONS}"

neg_err=$(printf '%s' $'This does not close #5. We never fix #6.\nIt does not close #5 either.'"${SECTIONS}" |
  bash "$CHECK_SCRIPT" --contract 2>&1 >/dev/null)
if [[ "$neg_err" == *'Negated closing reference ("close #5" (trigger "not"), "fix #6" (trigger "never")): GitHub still auto-closes'* &&
  "$neg_err" == *'No closing line'* ]]; then
  ok "--contract lists each distinct negated closer once with trigger"
else
  fail "--contract negated closer message mismatch: $neg_err"
fi

neg_only_err=$(printf '%s' $'Closes #1\n\nThis does not close #5.' | bash "$CHECK_SCRIPT" --negated-only 2>&1 >/dev/null)
if [[ "$neg_only_err" == *'Negated closing reference ("close #5" (trigger "not"))'* && "$neg_only_err" != *'Missing a "## Summary"'* ]]; then
  ok "--negated-only reports negated closer without requiring default sections"
else
  fail "--negated-only output unexpected: $neg_only_err"
fi
check_negated "body with no sections and no negated closer passes --negated-only" PASS "Just prose with no sections."
check_negated "body with valid closer and negated closer fails --negated-only" FAIL $'Closes #1\n\nDoes not resolve #2.'

check_contract "negated closer in fenced code is masked" PASS $'Refs: #5\n\n```\nThis does not close #5.\n```'"${SECTIONS}"
check_contract "negated closer in indented code is masked" PASS $'Refs: #5\n\n    This does not close #5.'"${SECTIONS}"
check_contract "negated closer in tab-indented code is masked" PASS $'Refs: #5\n\n\tThis does not close #5.'"${SECTIONS}"
check_contract "negated closer in inline code is masked" PASS $'Closes #4\n\nThe template example `does not close #5` is shown.'"${SECTIONS}"
check_contract "negated closer in nested backticks is masked" PASS $'Refs: #5\n\nSee: `` does not close #5 `x` `` for reference.'"${SECTIONS}"
check_contract "real negated closer beside nested backtick decoy fails" FAIL $'This does not close #5.\n\nSee: `` closes #9 `x` `` for reference.'"${SECTIONS}"
check_contract "negated closer after escaped-backtick idiom is masked" PASS $'Refs: #5\n\nUse `` ` `` because `does not close #5` is shown.'"${SECTIONS}"
check_contract "negated closer inside terminated HTML comment is stripped" PASS $'Refs: #5\n\n<!-- This does not close #5. -->'"${SECTIONS}"
check_contract "unterminated HTML comment swallows later negated closer" PASS $'Refs: #5'"${SECTIONS}"$'\n<!-- oops\nThis does not close #5.'
check_negated "unterminated HTML comment swallows later negated closer" PASS $'Refs: #5\n<!-- oops\nThis does not close #5.'
check_contract "negated closer beside HTML comment still fails" FAIL $'This does not close #5 <!-- issue -->'"${SECTIONS}"

check_contract "CRLF compliant body passes" PASS $'Closes #5\r\n\r\n## Summary\r\n\r\nx\r\n\r\n## Fix\r\n\r\nx\r\n\r\n## Verification\r\n\r\nx\r\n\r\n## Related\r\n\r\n- x\r\n'
check_contract "CRLF negated closer fails" FAIL $'Refs: #5\r\n\r\nThis does not close #5.\r\n'"${SECTIONS}"

for ucase in $'NBSP|\xc2\xa0' $'em space|\xe2\x80\x83'; do
  ulabel="${ucase%%|*}"
  usp="${ucase#*|}"
  ubody="This does not close:${usp}#5.${SECTIONS}"
  rc_utf=0
  rc_c=0
  printf '%s' "$ubody" | LC_ALL=en_US.UTF-8 bash "$CHECK_SCRIPT" --contract >/dev/null 2>&1 || rc_utf=$?
  printf '%s' "$ubody" | LC_ALL=C bash "$CHECK_SCRIPT" --contract >/dev/null 2>&1 || rc_c=$?
  if ((rc_utf == 1 && rc_c == 1)); then
    ok "Unicode ${ulabel} negated closer detected under UTF-8 and C locales"
  else
    fail "Unicode ${ulabel}: utf8 rc=${rc_utf}, C rc=${rc_c}"
  fi
done

timed_contract() {
  local label="$1" file="$2" want="$3" t0 t1 ms rc=0 tmp_dir tmp_left
  tmp_dir="$(mktemp -d "$TEST_TMP/tmp.XXXXXX")" || exit 2
  t0=${EPOCHREALTIME:-}
  TMPDIR="$tmp_dir" bash "$CHECK_SCRIPT" --contract <"$file" >/dev/null 2>&1 || rc=$?
  t1=${EPOCHREALTIME:-}
  tmp_left="$(ls -A "$tmp_dir")"
  if ((rc != want)); then
    fail "$label: expected rc=$want, got rc=$rc"
  elif [[ -n "$tmp_left" ]]; then
    fail "$label left files in TMPDIR: $tmp_left"
  elif [[ -n "$t0" && -n "$t1" ]]; then
    ms=$(awk -v s="${t0/,/.}" -v e="${t1/,/.}" 'BEGIN{printf "%d", (e-s)*1000}')
    if ((ms < 8000)); then
      ok "$label judged in ${ms}ms with empty TMPDIR"
    else
      fail "$label took ${ms}ms (exceeds 8s bound)"
    fi
  else
    ok "$label (rc=$rc, empty TMPDIR)"
  fi
}

{
  printf 'Refs: #5\n\ncrafted '
  t=1
  while ((t <= 80)); do
    printf '%*s' "$t" '' | tr ' ' '`'
    printf x
    t=$((t + 1))
  done
  printf '\n\nThis does not close #5.%s\n' "$SECTIONS"
} >"$TEST_TMP/unmatched-ticks.md"
timed_contract "crafted unmatched-tick line" "$TEST_TMP/unmatched-ticks.md" 1

{
  printf 'Closes #5\n\n'
  printf 'x%.0s' {1..16500}
  printf '\n%s' "$SECTIONS"
} >"$TEST_TMP/over-16k-good.md"
timed_contract "16500-byte line (split_lines >16k path) passes" "$TEST_TMP/over-16k-good.md" 0

{
  printf 'Closes #5\n\n'
  printf 'x%.0s' {1..16500}
  printf '\nThis does not close #6.\n%s' "$SECTIONS"
} >"$TEST_TMP/over-16k-bad.md"
timed_contract "16500-byte line followed by negated closer fails" "$TEST_TMP/over-16k-bad.md" 1

{
  printf 'Closes #5\n\n'
  dense_i=0
  while ((dense_i < 16000)); do
    printf 'aa\n'
    dense_i=$((dense_i + 1))
  done
  printf '\nThis does not close #6.\n%s' "$SECTIONS"
} >"$TEST_TMP/dense.md"
timed_contract "16000 two-char-line body" "$TEST_TMP/dense.md" 1

{
  yes w | head -n 30000 | tr '\n' ' '
  printf 'closes #1%s' "$SECTIONS"
} >"$TEST_TMP/long-words.md"
timed_contract "30000-word line ending in closes #1" "$TEST_TMP/long-words.md" 0

{
  yes '`w`' | head -n 15000 | tr '\n' ' '
  printf 'closes #1%s' "$SECTIONS"
} >"$TEST_TMP/long-spans.md"
timed_contract "15000 inline spans on a line ending in closes #1" "$TEST_TMP/long-spans.md" 0

{
  printf 'This does not close #5.\n<!--\n'
  printf '\n%.0s' {1..65400}
  printf 'x'
} >"$TEST_TMP/long-newlines.md"
timed_contract "negated closer, unterminated comment, 65400 newlines" "$TEST_TMP/long-newlines.md" 1

{
  printf 'This does not close #5.\n```\n'
  printf '\n%.0s' {1..65400}
  printf 'x'
} >"$TEST_TMP/long-fence.md"
timed_contract "negated closer, unclosed fence, 65400 newlines" "$TEST_TMP/long-fence.md" 1

echo "check-body-sections: $PASS passed, $FAIL failed"
((FAIL == 0))
