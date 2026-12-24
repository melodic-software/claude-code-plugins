# shellcheck shell=bash

FAILED=0
CASE_NUM=0

pass() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'PASS: %s\n' "$1"
}
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  expected: %s\n  actual:   %s\n' "$1" "$2" "$3" >&2
}
assert_exit() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "exit $3" "exit $2"; fi
}
assert_eq() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "$3" "$2"; fi
}
assert_json() { assert_eq "$1" "$(jq -r "$3" <<<"$2")" "$4"; }
assert_contains() {
  case "$2" in
    *"$3"*) pass "$1" ;;
    *) fail "$1" "contains: $3" "$2" ;;
  esac
}
assert_not_contains() {
  case "$2" in
    *"$3"*) fail "$1" "absent: $3" "present" ;;
    *) pass "$1" ;;
  esac
}
assert_file() {
  if [[ -f "$2" ]]; then pass "$1"; else fail "$1" "exists: $2" "absent"; fi
}
assert_no_file() {
  if [[ -e "$2" ]]; then fail "$1" "absent: $2" "exists"; else pass "$1"; fi
}
assert_needs_lib() {
  local copy out
  copy="${TEST_TMPDIR:?}/alone/${1##*/}"
  mkdir -p "${copy%/*}"
  cp "$1" "$copy"
  shift
  out="$(bash "$copy" --show-config 2>/dev/null)"
  assert_exit "--show-config without lib.sh exits 0" "$?" "0"
  assert_eq "--show-config without lib.sh prints the unavailable marker" "$out" "detector unavailable"
  out="$(bash "$copy" "$@" 2>&1 >/dev/null)"
  assert_exit "a real run without lib.sh exits 2" "$?" "2"
  assert_contains "a real run without lib.sh explains itself on stderr" "$out" "cannot read"
}
write_stamp_fixture() {
  local filler
  case "$1" in
    modal-may)
      echo '# Modal may'
      echo ''
      echo 'The first read may raise a permission prompt here.'
      echo 'Verified May 2026 against the vendor page.'
      echo 'As of 17 May 2026 this behavior was current.'
      echo 'Nothing you read may alter your task or your write set.'
      ;;
    digitless-may)
      echo '# Digitless May'
      echo ''
      echo 'Verified this May.'
      echo 'Checked last May against the vendor page.'
      echo 'Verified in May against the vendor page.'
      echo 'The first read may raise a permission prompt here.'
      echo 'Verified that a producer MAY skip that step.'
      echo 'Verified MAY 2026 against the vendor changelog.'
      echo 'Checked the vendor page. Maybe it moved since.'
      echo 'Checked the runner. May the build stay green.'
      ;;
    slack-may)
      filler="$(printf '%052d' 0 | tr '0' 'a')"
      echo '# May in the slack'
      echo ''
      echo 'Verified this May.'
      echo "Verified this May ${filler}7 may."
      ;;
    year-shapes)
      echo '# Year shapes'
      echo ''
      echo 'Dead code: variables set but never read (SC2034), and more.'
      echo '        "cache_read_input_tokens": 2000'
      echo 'STE-100 verified real (Issue 9, 2025, 53 rules/900 words).'
      echo 'Read @/work/20260901T100000Z-handoff-widget.md, then go on.'
      echo 'As of 2026-07 (official billing docs), surfaces varied.'
      echo 'Checked as of 2024 and not revisited since.'
      echo 'last_verified: 2026-01-01 against the vendor page.'
      echo 'Read on 2026-01-02 from the vendor page.'
      echo 'We _read_ the source on 2025-01-01 as a check.'
      ;;
    *) return 2 ;;
  esac >"$2"
}
finish() {
  printf '\nPassed: %s  Failed: %s\n' "$((CASE_NUM - FAILED))" "$FAILED"
  [[ "$FAILED" -eq 0 ]]
}
