#!/usr/bin/env bash
# test-scope: lib/json-escape.sh
set -uo pipefail

LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

PASSED=0
FAILED=0
pass() {
  PASSED=$((PASSED + 1))
  printf 'PASS: %s\n' "$1"
}
fail() {
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  expected: %s\n  actual:   %s\n' "$1" "$2" "$3" >&2
}
assert_eq() {
  if [[ "$2" == "$3" ]]; then
    pass "$1"
  else
    fail "$1" "$2" "$3"
  fi
}

bash "$LIB/json-escape.sh" >/dev/null 2>&1
assert_eq "direct execution refuses with exit 2" "2" "$?"

# shellcheck source=lib/json-escape.sh
source "$LIB/json-escape.sh"

assert_eq "plain string: json_escaped byte-identical" "hello world 123 /path/to/file.sh" \
  "$(json_escaped "hello world 123 /path/to/file.sh")"
assert_eq "plain string: json_str quotes unchanged" '"hello world 123 /path/to/file.sh"' \
  "$(json_str "hello world 123 /path/to/file.sh")"
assert_eq "empty string: json_escaped" "" "$(json_escaped "")"
assert_eq "empty string: json_str" '""' "$(json_str "")"
assert_eq "quote and backslash: json_escaped" 'a\"b\\c' "$(json_escaped 'a"b\c')"
assert_eq "tab/cr/lf: json_escaped" 'a\tb\rc\nd' "$(json_escaped $'a\tb\rc\nd')"

command -v python3 >/dev/null 2>&1 || {
  printf 'FAIL: python3 is required to verify parsed JSON bytes\n' >&2
  exit 1
}

for code in $(seq 1 31) 34 92; do
  printf -v oct '%03o' "$code"
  printf -v ch '%b' "\\0$oct"
  sample="pre${ch}post"
  json_escape "$sample"
  esc_var="$JSON_ESC"
  esc_out="$(json_escaped "$sample")"
  quoted="$(json_str "$sample")"
  assert_eq "byte $code: JSON_ESC matches json_escaped" "$esc_var" "$esc_out"
  assert_eq "byte $code: json_str wraps json_escaped" "\"$esc_out\"" "$quoted"
  parsed_code="$(python3 -I -c '
import json, sys
val = json.loads(sys.argv[1])
assert val.startswith("pre") and val.endswith("post"), repr(val)
mid = val[3:-4]
assert len(mid) == 1, repr(mid)
print(ord(mid))
' "$quoted" 2>&1)"
  assert_eq "byte $code: JSON parses back to exact byte" "$code" "$parsed_code"
done

printf '\n%d passed, %d failed\n' "$PASSED" "$FAILED"
((FAILED == 0))
