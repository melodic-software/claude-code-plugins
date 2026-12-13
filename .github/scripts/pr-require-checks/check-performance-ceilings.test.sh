#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/check-performance-ceilings.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/check-performance-ceilings.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/repo/scripts" "$TMP/repo/lib" "$TMP/repo/.performance" "$TMP/bin"
cat >"$TMP/repo/scripts/hook-census.test.sh" <<EOF
#!/usr/bin/env bash
printf 'census-test\n' >>"$TMP/calls.log"
exit "\${FAIL_TEST:-0}"
EOF
cat >"$TMP/repo/scripts/hook-census.sh" <<EOF
#!/usr/bin/env bash
printf 'census %s\n' "\$*" >>"$TMP/calls.log"
EOF
cat >"$TMP/bin/lizard" <<'EOF'
#!/usr/bin/env bash
echo "1.17.10"
EOF
cat >"$TMP/bin/python3" <<EOF
#!/usr/bin/env bash
printf 'python3 %s\n' "\$*" >>"$TMP/calls.log"
exit "\${FAIL_RATCHET:-0}"
EOF
chmod +x "$TMP/repo/scripts/hook-census.test.sh" "$TMP/repo/scripts/hook-census.sh" "$TMP/bin/lizard" "$TMP/bin/python3"

: >"$TMP/calls.log"
out="$(
  cd "$TMP/repo" || exit 1
  PATH="$TMP/bin:$PATH" bash "$SCRIPT" 2>&1
)"
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qxF 'census-test' "$TMP/calls.log" &&
  grep -qxF 'census --versions' "$TMP/calls.log" &&
  grep -qxF 'python3 lib/ratchet.py check --file .performance/ratchets.json' "$TMP/calls.log" &&
  grep -qF 'lizard 1.17.10' <<<"$out"; then
  ok "runs hook-census test/versions, logs lizard version, and checks performance ratchets"
else
  bad "runs hook-census test/versions, logs lizard version, and checks performance ratchets" "rc=$rc out=$out"
fi

(
  cd "$TMP/repo" || exit 1
  PATH="$TMP/bin:$PATH" FAIL_RATCHET=1 bash "$SCRIPT" >/dev/null 2>&1
)
rc=$?
if [[ "$rc" -ne 0 ]]; then
  ok "fails when ratchet check fails"
else
  bad "fails when ratchet check fails" "rc=$rc"
fi

test_harness::report
