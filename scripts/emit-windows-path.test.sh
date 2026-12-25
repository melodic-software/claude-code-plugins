#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT="$SCRIPT_DIR/emit-windows-path.sh"

# shellcheck source=lib/test-harness.sh
. "$SCRIPT_DIR/lib/test-harness.sh"

note() { printf 'NOT EXERCISED - %s\n' "$1"; }

run() {
  local ostype="$1"
  shift
  OUT="$(OSTYPE="$ostype" bash "$SUT" "$@" 2>&1)"
  RC=$?
}

expect_exact() {
  local label="$1" want="$2"
  shift 2
  run "$@"
  if ((RC == 0)) && [[ "$OUT" == "$want" ]]; then
    ok "$label"
  else
    fail "$label: rc=$RC out=$OUT want=$want"
  fi
}

expect_text() {
  local label="$1" want="$2" needle="$3"
  shift 3
  run "$@"
  if ((RC == want)) && [[ "$OUT" == *"$needle"* ]]; then
    ok "$label"
  else
    fail "$label: want rc=$want and '$needle', got rc=$RC out=$OUT"
  fi
}

expect_text "no arguments is a usage error (exit 2)" 2 'at least one path' msys
expect_text "an unknown option is a usage error (exit 2)" 2 'unknown option' msys --nope /tmp/x
expect_text "--help prints usage and exits 0" 0 'usage:' linux-gnu --help
for opt in -m --mixed -w --backslash; do
  if grep -q -- "$opt" <<<"$OUT"; then
    ok "the usage banner documents $opt"
  else
    fail "usage banner omits an accepted option ($opt): $OUT"
  fi
done
for opt in -m --mixed; do
  expect_exact "$opt is accepted as the mixed-form selector" /srv/build/out.zip linux-gnu "$opt" /srv/build/out.zip
done

expect_exact "a POSIX host passes the path through unchanged (exit 0)" /srv/build/out.zip linux-gnu /srv/build/out.zip
expect_exact "a POSIX host passes every argument through, one per line" $'/a/one\n/b/two' darwin24 /a/one /b/two
expect_exact "-- ends option parsing so an option-shaped path is treated as a path" -w linux-gnu -- -w

BASH_ABS="$(command -v bash)"
OUT="$(OSTYPE=msys PATH="$SCRIPT_DIR/__no_such_dir__" "$BASH_ABS" "$SUT" /d/x 2>&1)"
RC=$?
if ((RC == 2)) && grep -q 'cygpath not found' <<<"$OUT"; then
  ok "a Windows host without cygpath exits 2 rather than emitting the input"
else
  fail "missing cygpath should fail loud: rc=$RC out=$OUT"
fi
if ! grep -qx '/d/x' <<<"$OUT"; then
  ok "the unconverted path is never printed on stdout when conversion fails"
else
  fail "unconverted path leaked to output: $OUT"
fi

if [[ "${OSTYPE:-}" == msys* || "${OSTYPE:-}" == cygwin* || "${OSTYPE:-}" == win32 ]] &&
  command -v cygpath >/dev/null 2>&1; then
  probe="$(cygpath -m -- / 2>/dev/null)"
  drive="${probe:0:1}"
  if [[ -z "$drive" ]]; then
    fail "cygpath -m / returned nothing; cannot derive this host's drive letter"
  else
    expect_m="${drive}:/emit-fixture/out.zip"
    expect_exact "an MSYS absolute path converts to mixed form by default ($expect_m)" "$expect_m" \
      "$OSTYPE" "/${drive,}/emit-fixture/out.zip"

    expect_w="${drive}:\\emit-fixture\\out.zip"
    expect_exact "-w converts to backslash form ($expect_w)" "$expect_w" \
      "$OSTYPE" -w "/${drive,}/emit-fixture/out.zip"

    if [[ "$OUT" != /* ]]; then
      ok "the emitted path no longer starts with the MSYS root slash"
    else
      fail "emitted path still starts with '/': $OUT"
    fi

    expect_exact "every argument is converted, one per line" "${drive}:/one"$'\n'"${drive}:/two" \
      "$OSTYPE" "/${drive,}/one" "/${drive,}/two"
    expect_exact "a relative path survives conversion as a relative path" sub/dir/out.zip \
      "$OSTYPE" sub/dir/out.zip
  fi
else
  note "cygpath conversion cases: this host is not Windows/Git Bash (OSTYPE=${OSTYPE:-unset})"
fi

test_harness::report
