#!/usr/bin/env bash
# test-scope: .github/actions/prepare-maintenance-write/verify-artifact.sh .github/actions/prepare-maintenance-write/action.yml
set -uo pipefail

SCRIPT_DIR="$(cd "${BASH_SOURCE[0]%/*}" && pwd)"
SCRIPT="$SCRIPT_DIR/verify-artifact.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

PASS=0
FAIL=0

assert_rc() {
  local desc="$1" want="$2" got="$3"
  if [[ "$want" -eq "$got" ]]; then
    echo "PASS: $desc"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $desc (want rc=$want, got rc=$got)" >&2
    FAIL=$((FAIL + 1))
  fi
}

mkdir -p "$TMP/good"
printf '{"ok":true}\n' >"$TMP/good/plan.json"
printf 'bundle-bytes\n' >"$TMP/good/branches.bundle"
PLAN_SHA="$(sha256sum <"$TMP/good/plan.json" | awk '{print $1}')"
BUNDLE_SHA="$(sha256sum <"$TMP/good/branches.bundle" | awk '{print $1}')"

rc=0
DIR="$TMP/good" FILE_1="plan.json" SHA_1="$PLAN_SHA" FILE_2="branches.bundle" SHA_2="$BUNDLE_SHA" \
  bash "$SCRIPT" >/dev/null 2>&1 || rc=$?
assert_rc "accepts matching two-file artifact" 0 "$rc"

rc=0
DIR="$TMP/good" FILE_1="plan.json" SHA_1="$PLAN_SHA" \
  bash "$SCRIPT" >/dev/null 2>&1 || rc=$?
assert_rc "accepts matching single-file artifact" 0 "$rc"

rc=0
DIR="$TMP/good" FILE_1="plan.json" SHA_1="$PLAN_SHA" FILE_2="branches.bundle" SHA_2="" \
  bash "$SCRIPT" >/dev/null 2>&1 || rc=$?
assert_rc "rejects empty SHA_2 when FILE_2 is required (default)" 1 "$rc"

rc=0
DIR="$TMP/good" FILE_1="plan.json" SHA_1="$PLAN_SHA" FILE_2="branches.bundle" SHA_2="" OPTIONAL_2="true" \
  bash "$SCRIPT" >/dev/null 2>&1 || rc=$?
assert_rc "rejects unexpected file 2 when SHA_2 is empty and OPTIONAL_2 is true" 1 "$rc"

mkdir -p "$TMP/plan-only"
cp "$TMP/good/plan.json" "$TMP/plan-only/plan.json"
rc=0
DIR="$TMP/plan-only" FILE_1="plan.json" SHA_1="$PLAN_SHA" FILE_2="branches.bundle" SHA_2="" OPTIONAL_2="true" \
  bash "$SCRIPT" >/dev/null 2>&1 || rc=$?
assert_rc "accepts absent optional file 2 when OPTIONAL_2 is true" 0 "$rc"

rc=0
DIR="$TMP/good" FILE_1="plan.json" SHA_1="0000000000000000000000000000000000000000000000000000000000000000" \
  bash "$SCRIPT" >/dev/null 2>&1 || rc=$?
assert_rc "rejects mismatched SHA-256" 1 "$rc"

rc=0
DIR="$TMP/good" FILE_1="plan.json" SHA_1="not-hex" \
  bash "$SCRIPT" >/dev/null 2>&1 || rc=$?
assert_rc "rejects non-64-hex SHA-256" 1 "$rc"

rc=0
DIR="$TMP/good" MAX_BYTES=5 FILE_1="plan.json" SHA_1="$PLAN_SHA" \
  bash "$SCRIPT" >/dev/null 2>&1 || rc=$?
assert_rc "rejects file larger than MAX_BYTES" 1 "$rc"

mkdir -p "$TMP/symlink"
ln -s "$TMP/good/plan.json" "$TMP/symlink/plan.json"
rc=0
DIR="$TMP/symlink" FILE_1="plan.json" SHA_1="$PLAN_SHA" \
  bash "$SCRIPT" >/dev/null 2>&1 || rc=$?
assert_rc "rejects symlinked artifact file" 1 "$rc"

echo "$PASS passed, $FAIL failed"
exit "$FAIL"
