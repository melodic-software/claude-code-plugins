#!/usr/bin/env bash
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2

SCRIPT="$SELF_DIR/check-skill-prose-rules.sh"
TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

assert_eq() {
  local name="$1" got="$2" want="$3"
  if [[ "$got" == "$want" ]]; then ok "$name"; else bad "$name" "want '$want', got '$got'"; fi
}

assert_contains() {
  local name="$1" hay="$2" needle="$3"
  if [[ "$hay" == *"$needle"* ]]; then ok "$name"; else bad "$name" "missing '$needle' in '$hay'"; fi
}

make_tree() {
  local dir="$1"
  mkdir -p "$dir/plugins/alpha/.claude-plugin" "$dir/plugins/alpha/skills/demo"
  mkdir -p "$dir/plugins/beta/.claude-plugin" "$dir/plugins/beta/skills/other"
  mkdir -p "$dir/scripts"
  printf '{"name":"alpha"}\n' >"$dir/plugins/alpha/.claude-plugin/plugin.json"
  printf '{"name":"beta"}\n' >"$dir/plugins/beta/.claude-plugin/plugin.json"
  printf '# Other\n' >"$dir/plugins/beta/skills/other/SKILL.md"
  : >"$dir/scripts/skill-prose-rules-baseline.txt"
}

run_check() {
  local dir="$1"
  OUT=""
  ERR=""
  RC=0
  local outf="$TMP/out" errf="$TMP/err"
  CHECK_DATA_ROOT="$dir" bash "$SCRIPT" --check >"$outf" 2>"$errf" || RC=$?
  OUT="$(cat "$outf")"
  ERR="$(cat "$errf")"
}

t="$TMP/clean"
make_tree "$t"
cat >"$t/plugins/alpha/skills/demo/SKILL.md" <<'MD'
---
description: "Demo skill"
---

# Demo

Use `/beta:other` (if enabled) when needed.

## Next

- Next step: /beta:other.
MD
run_check "$t"
assert_eq "clean tree exits 0" "$RC" "0"
assert_contains "clean tree prints summary on stdout" "$OUT" "0 new findings"
assert_eq "clean tree prints nothing on stderr" "$ERR" ""

t="$TMP/banned-h2"
make_tree "$t"
cat >"$t/plugins/alpha/skills/demo/SKILL.md" <<'MD'
# Demo

## Routing

Route elsewhere.
MD
run_check "$t"
assert_eq "retired routing heading exits 1" "$RC" "1"
assert_contains "retired routing heading names heading on stderr" "$ERR" 'retired routing heading "## Routing"'

t="$TMP/cross-path"
make_tree "$t"
cat >"$t/plugins/alpha/skills/demo/SKILL.md" <<'MD'
# Demo

See plugins/beta/skills/other/SKILL.md for details.
MD
run_check "$t"
assert_eq "cross-plugin SKILL.md path exits 1" "$RC" "1"
assert_contains "cross-plugin path suggests /plugin:skill" "$ERR" "cite /beta:other instead"

t="$TMP/unguarded"
make_tree "$t"
cat >"$t/plugins/alpha/skills/demo/SKILL.md" <<'MD'
# Demo

Run `/beta:other` directly.
MD
run_check "$t"
assert_eq "unguarded optional-plugin mention exits 1" "$RC" "1"
assert_contains "unguarded mention names missing guard" "$ERR" 'lacks "(if enabled)"'

t="$TMP/ratchet"
make_tree "$t"
printf '# Demo\n' >"$t/plugins/alpha/skills/demo/SKILL.md"
printf 'plugins/alpha/skills/demo/SKILL.md 1\n' >"$t/scripts/skill-prose-rules-baseline.txt"
run_check "$t"
assert_eq "stale baseline entry exits 1" "$RC" "1"
assert_contains "stale baseline tells author to remove entry" "$ERR" "remove stale entry"

OUT=""
ERR=""
RC=0
bash "$SCRIPT" --bogus >"$TMP/out" 2>"$TMP/err" || RC=$?
ERR="$(cat "$TMP/err")"
assert_eq "unknown flag exits 2" "$RC" "2"
assert_contains "unknown flag prints usage on stderr" "$ERR" "usage:"

RC=0
bash "$SCRIPT" --check --extra >"$TMP/out" 2>"$TMP/err" || RC=$?
assert_eq "extra trailing argument exits 2" "$RC" "2"

RC=0
bash "$SCRIPT" "" >"$TMP/out" 2>"$TMP/err" || RC=$?
assert_eq "explicit empty argument exits 2" "$RC" "2"

test_harness::report
