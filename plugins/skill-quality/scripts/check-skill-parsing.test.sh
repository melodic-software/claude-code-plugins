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

TMP="$(mktemp -d)"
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

((fails == 0)) || exit 1
