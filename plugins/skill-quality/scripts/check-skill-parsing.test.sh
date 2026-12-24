#!/usr/bin/env bash
# test-scope: plugins/skill-quality/scripts/check-skill.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT="$SCRIPT_DIR/check-skill.sh"

fails=0
pass() { printf 'ok   - %s\n' "$1"; }
fail() {
  printf 'FAIL - %s\n' "$1" >&2
  fails=$((fails + 1))
}

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CEILING_DIRECTORIES="$TMP"
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR

check() {
  local name="$1" desc="$2" metadata="$3" body="$4"
  mkdir -p "$TMP/skills/$name"
  printf '%s\n' "---
description: \"$desc\"
disable-model-invocation: false
$metadata---

## Purpose

$body

## Gotchas

None known." >"$TMP/skills/$name/SKILL.md"
  out="$(cd "$TMP" && CHECK_SKILL_SKILLS_ROOT="$TMP/skills" CHECK_SKILL_SKIP_MARKDOWNLINT=1 bash "$SUT" "$name" 2>&1)"
}

printf -v accents '%900s' ''
export LC_ALL=C
check locale "${accents// /é}. Use when: 'a thing' is needed." "" "Do it."
unset LC_ALL
if grep -q 'INFO: description length 932/1536 chars' <<<"$out" && ! grep -q 'overflow truncates' <<<"$out"; then
  pass "the listing cap counts code points under LC_ALL=C"
else
  fail "900 accented letters should count as 900 chars under LC_ALL=C: $out"
fi

check category "Do a thing. Use when: 'a thing' is needed." "metadata:
  k1: a
  k2: a
  k3: a
  k4: a
  k5: a
  k6: a
  k7: a
  k8: a
  category: quality
" "Do it."
if grep -q 'CHECK-SKILL\|INFO:' <<<"$out" && ! grep -q 'no metadata.category' <<<"$out"; then
  pass "metadata.category is found after eight other keys"
else
  fail "a ninth-key metadata.category should be found: $out"
fi

check fence "Do a thing. Use when: 'a thing' is needed." "" '```text
~~~
See PR #1234.
~~~
```'
if grep -q 'INFO: no history references in the SKILL.md body' <<<"$out"; then
  pass "a ~~~ line inside a backtick fence does not end the fence"
else
  fail "#N inside a backtick fence should stay unread: $out"
fi

check fence-length "Do a thing. Use when: 'a thing' is needed." "" '````text
```text
inside, issue #12
```
````'
if grep -q 'INFO: no history references in the SKILL.md body' <<<"$out"; then
  pass "a shorter fence line does not end a longer fence"
else
  fail "#N inside a four-backtick fence should stay unread: $out"
fi

check fence-info "Do a thing. Use when: 'a thing' is needed." "" '```text
```bash
```

Prose cites #14.'
if grep -q "cites this repository's history (#N) on line(s) 12:" <<<"$out"; then
  pass "a fence line with an info string does not end the fence"
else
  fail "#N in prose after the fence should be reported: $out"
fi

ticks='```'
check fence-span "Do a thing. Use when: 'a thing' is needed." "" "${ticks}npm test$ticks

${ticks}npm run x$ticks

Prose cites #14."
if grep -q "cites this repository's history (#N) on line(s) 12:" <<<"$out"; then
  pass "a one-line code span in three backticks does not open a fence"
else
  fail "#N in prose after one-line code spans should be reported: $out"
fi

check fence-long-opener "Do a thing. Use when: 'a thing' is needed." "" '````text
inside, issue #12
````'
if grep -q 'INFO: no history references in the SKILL.md body' <<<"$out"; then
  pass "a four-backtick line opens a fence"
else
  fail "#N inside a four-backtick fence should stay unread: $out"
fi

mkdir -p "$TMP/partial"
cp -R "$SCRIPT_DIR/check-skill.sh" "$SCRIPT_DIR/skill-frontmatter.sh" "$SCRIPT_DIR/awk" "$TMP/partial/"
for program in "$SCRIPT_DIR"/awk/*.awk; do
  mv "$TMP/partial/awk/${program##*/}" "$TMP/held.awk"
  out="$(bash "$TMP/partial/check-skill.sh" --help 2>&1)"
  rc=$?
  mv "$TMP/held.awk" "$TMP/partial/awk/${program##*/}"
  if ((rc == 2)) && [[ "$out" == *"cannot read"*"${program##*/}"* ]]; then
    pass "a copy without ${program##*/} refuses to run"
  else
    fail "a copy without ${program##*/} should exit 2 and name it, got $rc: $out"
  fi
done

if intervals="$(grep -nE '[{][0-9]+(,[0-9]*)?[}]' "$SCRIPT_DIR"/awk/*.awk)"; then
  fail "some mawk versions stop or match nothing on {n,m}, so the skill passes unread. Fix: repeat the element (x?x?x? for x{0,3}): $intervals"
else
  pass "no awk program uses a {n,m} interval"
fi

((fails == 0)) || exit 1
