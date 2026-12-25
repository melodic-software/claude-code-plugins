#!/usr/bin/env bash
# test-scope: lib/review-findings-emit.awk lib/suppression_lex.py plugins/testing/skills/audit/scripts/cant-fail-scan.sh plugins/code-metrics/skills/audit-suppressions/scripts/suppression_findings.py
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
LIB_AWK="$SCRIPT_DIR/review-findings-emit.awk"
CFS="$REPO_ROOT/plugins/testing/skills/audit/scripts/cant-fail-scan.sh"
PY_MOD_DIR="$REPO_ROOT/plugins/code-metrics/skills/audit-suppressions/scripts"

PASS=0
FAIL=0

assert_eq() {
  local label="$1" expected="$2" actual="$3"
  if [[ "$actual" == "$expected" ]]; then
    PASS=$((PASS + 1))
    printf 'PASS: %s\n' "$label"
  else
    FAIL=$((FAIL + 1))
    printf 'FAIL: %s\n  expected: [%s]\n  actual:   [%s]\n' "$label" "$expected" "$actual" >&2
  fi
}

awk_eval() {
  local fn="$1" val="$2"
  shift 2
  V="$val" LC_ALL=C awk "$@" -f "$LIB_AWK" -f <(printf 'BEGIN { printf "%%s", %s(ENVIRON["V"]) }\n' "$fn") </dev/null
}

CFS_HELPERS="$(awk '
  /^esc_cell\(\)/ { on=1 }
  on { print }
  on && /^}$/ && seen_yaml { exit }
  /^yaml_scalar\(\)/ { seen_yaml=1 }
' "$CFS")"

cfs_eval() {
  local fn="$1" val="$2"
  FINDINGS_LIB_AWK="$LIB_AWK" bash -c "$CFS_HELPERS"$'\n'"$fn \"\$1\"" _ "$val"
}

py_eval() {
  local fn="$1" val="$2"
  python3 -B -c 'import sys; sys.path[:0] = [sys.argv[1], sys.argv[2]]; import suppression_findings as m; sys.stdout.write(getattr(m, sys.argv[3])(sys.argv[4]))' \
    "$PY_MOD_DIR" "$REPO_ROOT/lib" "$fn" "$val"
}

run_esc_case() {
  local label="$1" input="$2" expected="$3"
  assert_eq "awk esc: $label" "$expected" "$(awk_eval esc "$input")"
  assert_eq "cant-fail-scan esc_cell: $label" "$expected" "$(cfs_eval esc_cell "$input")"
  assert_eq "suppression_findings _cell: $label" "$expected" "$(py_eval _cell "$input")"
}

run_esc_case "plain text" "plain text" "plain text"
run_esc_case "bare pipe" 'a|b' 'a\|b'
run_esc_case "already escaped pipe" 'a\|b' 'a\|b'
run_esc_case "double-escaped pipe (literal backslash before bare pipe)" 'a\\|b' 'a\\\|b'
run_esc_case "triple-escaped pipe" 'a\\\|b' 'a\\\|b'
run_esc_case "mixed bare, escaped, and double-escaped pipes" 'a|b\|c\\|d' 'a\|b\|c\\\|d'
run_esc_case "leading and trailing pipes" '|x|' '\|x\|'
run_esc_case "trailing backslash without pipe" "trail\\" "trail\\"

run_yaml_case() {
  local label="$1" input="$2" expected="$3"
  assert_eq "awk yaml_scalar: $label" "$expected" "$(awk_eval yaml_scalar "$input")"
  assert_eq "cant-fail-scan yaml_scalar: $label" "$expected" "$(cfs_eval yaml_scalar "$input")"
  assert_eq "suppression_findings _yaml_scalar: $label" "$expected" "$(py_eval _yaml_scalar "$input")"
}

run_yaml_case "branch true" "true" '"true"'
run_yaml_case "branch True" "True" '"True"'
run_yaml_case "branch tRuE" "tRuE" '"tRuE"'
run_yaml_case "branch false" "false" '"false"'
run_yaml_case "branch null" "null" '"null"'
run_yaml_case "branch tilde" "~" '"~"'
run_yaml_case "branch yes/no/on/off" "yes" '"yes"'
run_yaml_case "branch no" "no" '"no"'
run_yaml_case "branch integer 123" "123" '"123"'
run_yaml_case "branch signed integer -42" "-42" '"-42"'
run_yaml_case "branch float 3.14" "3.14" '"3.14"'
run_yaml_case "branch ISO date" "2026-04-01" '"2026-04-01"'
run_yaml_case "branch hex 0x1f" "0x1f" '"0x1f"'
run_yaml_case "branch octal 0o755" "0o755" '"0o755"'
run_yaml_case "branch binary 0b1010" "0b1010" '"0b1010"'
run_yaml_case "branch leading hash #x" "#x" '"#x"'
run_yaml_case "branch leading at @foo" "@foo" '"@foo"'
run_yaml_case "branch colon space" "a: b" '"a: b"'
run_yaml_case "branch comment marker" "a #b" '"a #b"'
run_yaml_case "branch trailing space" "feat/x " '"feat/x "'
run_yaml_case "branch empty string" "" '""'
run_yaml_case "branch with quote and backslash" '#a\q"c' '"#a\\q\"c"'
run_yaml_case "normal branch feat/x" "feat/x" "feat/x"
run_yaml_case "normal branch main" "main" "main"

assert_eq "strip_root prefers repo_root_pwd" "src/a.sh" \
  "$(awk_eval strip_root "/pwd/root/src/a.sh" -v repo_root_pwd="/pwd/root" -v repo_root="/real/root" -v repo_root_alt="/alt/root")"
assert_eq "strip_root falls back to repo_root" "src/a.sh" \
  "$(awk_eval strip_root "/real/root/src/a.sh" -v repo_root_pwd="/pwd/root" -v repo_root="/real/root" -v repo_root_alt="/alt/root")"
assert_eq "strip_root falls back to repo_root_alt" "src/a.sh" \
  "$(awk_eval strip_root "/alt/root/src/a.sh" -v repo_root_pwd="/pwd/root" -v repo_root="/real/root" -v repo_root_alt="/alt/root")"
assert_eq "strip_root returns empty for outside path (fail-closed)" "" \
  "$(awk_eval strip_root "/other/src/a.sh" -v repo_root="/real/root")"
assert_eq "strip_root refuses prefix collision" "" \
  "$(awk_eval strip_root "/real/root-extra/a.sh" -v repo_root="/real/root")"
assert_eq "relativize returns input unchanged for outside path (fail-open)" "/other/src/a.sh" \
  "$(awk_eval relativize "/other/src/a.sh" -v repo_root="/real/root")"
assert_eq "relativize strips matching root" "src/a.sh" \
  "$(awk_eval relativize "/real/root/src/a.sh" -v repo_root="/real/root")"
assert_eq "has_dotdot_segment detects slash .." "1" "$(awk_eval has_dotdot_segment "a/../b")"
assert_eq "has_dotdot_segment detects backslash .." "1" "$(awk_eval has_dotdot_segment 'a\..\q')"
assert_eq "has_dotdot_segment ignores normal double-dot in filename" "0" "$(awk_eval has_dotdot_segment "a/foo..bar.md")"
assert_eq "is_absolute unix" "1" "$(awk_eval is_absolute "/tmp/a")"
assert_eq "is_absolute windows drive" "1" "$(awk_eval is_absolute 'C:\tmp\a')"
assert_eq "is_absolute relative" "0" "$(awk_eval is_absolute "src/a.sh")"

printf '%d passed, %d failed\n' "$PASS" "$FAIL"
((FAIL == 0))
