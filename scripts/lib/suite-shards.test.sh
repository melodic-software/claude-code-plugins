#!/usr/bin/env bash
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="$SELF_DIR/suite-shards.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$SELF_DIR/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

rc=0
bash "$LIB" >/dev/null 2>&1 || rc=$?
if [[ "$rc" -eq 2 ]]; then
  ok "direct execution exits 2 as sourced-only"
else
  fail "direct execution exited $rc, want 2"
fi

# shellcheck source=scripts/lib/suite-shards.sh
. "$LIB"

rc=0
suite_shards::assign 0 </dev/null >/dev/null 2>&1 || rc=$?
if [[ "$rc" -eq 2 ]]; then
  ok "non-positive shard count returns 2"
else
  fail "shard count 0 returned $rc, want 2"
fi

printf '%s\n' \
  '# comment line' \
  '' \
  's90.test.sh 90' \
  's80.test.sh 80' \
  's70.test.sh 70' \
  's60.test.sh 60' \
  's50.test.sh 50' \
  's40.test.sh 40' \
  'zero.test.sh 0' \
  'neg.test.sh -5' >"$TMP/seconds.txt"

got="$(printf '%s\n' s40.test.sh s90.test.sh s50.test.sh s80.test.sh s60.test.sh s70.test.sh |
  suite_shards::assign 3 "$TMP/seconds.txt")"
want=$'0\ts90.test.sh\n1\ts80.test.sh\n2\ts70.test.sh\n2\ts60.test.sh\n1\ts50.test.sh\n0\ts40.test.sh'
if [[ "$got" == "$want" ]]; then
  ok "LPT balances six weighted suites across 3 shards to exact 130s/130s/130s parity"
else
  fail "LPT 3-shard balance: got [$got] want [$want]"
fi

got="$(printf '%s\n' s40.test.sh u1.test.sh zero.test.sh neg.test.sh u4.test.sh |
  suite_shards::assign 2 "$TMP/seconds.txt")"
want=$'0\ts40.test.sh\n1\tu1.test.sh\n1\tzero.test.sh\n1\tneg.test.sh\n0\tu4.test.sh'
if [[ "$got" == "$want" ]]; then
  ok "unlisted and non-positive entries receive positive default weight (15s) instead of stacking on one shard"
else
  fail "unlisted/non-positive default weight: got [$got] want [$want]"
fi

got="$(printf '%s\n' b.test.sh a.test.sh c.test.sh |
  suite_shards::assign 2 "$TMP/does-not-exist.txt")"
want=$'0\tb.test.sh\n1\ta.test.sh\n0\tc.test.sh'
if [[ "$got" == "$want" ]]; then
  ok "missing seconds file preserves input order deterministically across shards"
else
  fail "missing seconds file: got [$got] want [$want]"
fi

test_harness::report
