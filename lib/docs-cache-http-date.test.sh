#!/usr/bin/env bash
# The eval'd snippets expand in the sourcing shell, so single quotes are the correct spelling.
# shellcheck disable=SC2016
set -uo pipefail

SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/docs-cache.sh"
T1=1000000000
FAILED=0
CASE_NUM=0

assert_eq() {
  CASE_NUM=$((CASE_NUM + 1))
  if [[ "$2" == "$3" ]]; then
    printf 'PASS: %s\n' "$1"
  else
    FAILED=$((FAILED + 1))
    printf 'FAIL: %s\n  detail: expected [%s], got [%s]\n' "$1" "$2" "$3" >&2
  fi
}
lib_run() {
  DOCS_CACHE_NOW="$1" bash -c '. "$1"; eval "$2"' _ "$SCRIPT" "$2"
}

httpdate() {
  local now="$1"
  shift
  DOCS_CACHE_NOW="$now" bash -c '. "$1"; shift; sep=""
    for v in "$@"; do
      unset e
      dc_http_date_epoch e "$v" || [[ -n "${e+x}" ]] || e=no
      printf "%s%s" "$sep" "$e"; sep=" "
    done' _ "$SCRIPT" "$@"
}
assert_eq "http date: the three RFC 9110 section 5.6.7 forms name one time" "784111777 784111777 784111777" \
  "$(httpdate $T1 'Sun, 06 Nov 1994 08:49:37 GMT' 'Sunday, 06-Nov-94 08:49:37 GMT' 'Sun Nov  6 08:49:37 1994')"
assert_eq "http date: the epoch, a leap day, a leap second and a year before 1970" "0 1709208000 784111740 0" \
  "$(httpdate $T1 'Thu, 01 Jan 1970 00:00:00 GMT' 'Thu, 29 Feb 2024 12:00:00 GMT' 'Sun, 06 Nov 1994 08:48:60 GMT' 'Wed, 31 Dec 1969 23:59:59 GMT')"
assert_eq "http date: a two-digit day in the asctime form" 785148577 "$(httpdate $T1 'Fri Nov 18 08:49:37 1994')"
assert_eq "http date: in 2001 the year 51 is 2051, and 52, more than 50 years ahead, is 1952" "2556144000 0" \
  "$(httpdate $T1 'Sunday, 01-Jan-51 00:00:00 GMT' 'Tuesday, 01-Jan-52 00:00:00 GMT')"
bad_dates=('' 'sun, 06 nov 1994 08:49:37 gmt' 'Sun, 06 Nov 1994 08:49:37 UTC' 'Sun, 06 Nov 1994 08:49:37 +0000'
  'Sun,  06 Nov 1994 08:49:37 GMT' 'Sun, 06 Nov 1994 24:00:00 GMT' 'Sun, 06 Nov 1994 08:60:37 GMT'
  'Sun, 06 Nov 1994 08:49:61 GMT' 'Sun, 00 Nov 1994 08:49:37 GMT' 'Sun, 32 Nov 1994 08:49:37 GMT'
  'Sun, 6 Nov 1994 08:49:37 GMT' ' Sun, 06 Nov 1994 08:49:37 GMT' 'Sun, 06 Nov 1994 08:49:37 GMT x'
  'Sun Nov 6 08:49:37 1994' 120)
read -ra got <<<"$(httpdate $T1 "${bad_dates[@]}")"
for i in "${!bad_dates[@]}"; do
  assert_eq "http date: [${bad_dates[i]}] is refused and sets nothing" no "${got[i]:-}"
done
assert_eq "http date: an out-variable named s is set" 784111777 \
  "$(lib_run $T1 's=""; dc_http_date_epoch s "Sun, 06 Nov 1994 08:49:37 GMT"; printf %s "$s"')"
assert_eq "http date: epochs across leap years and centuries round-trip through dc_utc" "" "$(lib_run $T1 '
  months=(Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec)
  for ((t = 0; t < 8000000000; t += 20044799)); do
    dc_utc iso "$t" iso
    dc_http_date_epoch got "Mon, ${iso:8:2} ${months[10#${iso:5:2} - 1]} ${iso:0:4} ${iso:11:8} GMT"
    [[ "$got" == "$t" ]] || printf "%s read %s; " "$iso" "$got"
  done')"

echo
if [[ $FAILED -eq 0 ]]; then
  printf 'All %d assertions passed.\n' "$CASE_NUM"
else
  printf '%d of %d assertions failed.\n' "$FAILED" "$CASE_NUM" >&2
  exit 1
fi
