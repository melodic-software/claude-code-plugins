#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/validate-invocation-probes.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/validate-invocation-probes.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/repo/plugins/skill-quality/scripts" "$TMP/repo/plugins/alpha/probes" "$TMP/repo/plugins/beta/probes"
cat >"$TMP/repo/plugins/skill-quality/scripts/measure-invocation.sh" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >>"$TMP/calls.log"
if [[ "\${FAIL_DIR:-}" != "" && "\$2" == *"\${FAIL_DIR}"* ]]; then
  exit 1
fi
EOF
chmod +x "$TMP/repo/plugins/skill-quality/scripts/measure-invocation.sh"

: >"$TMP/calls.log"
(
  cd "$TMP/repo" || exit 1
  bash "$SCRIPT" >/dev/null
)
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qxF 'validate plugins/alpha/probes' "$TMP/calls.log" &&
  grep -qxF 'validate plugins/beta/probes' "$TMP/calls.log"; then
  ok "validates all sorted plugins/*/probes directories"
else
  bad "validates all sorted plugins/*/probes directories" "rc=$rc calls=$(cat "$TMP/calls.log")"
fi

: >"$TMP/calls.log"
(
  cd "$TMP/repo" || exit 1
  FAIL_DIR="alpha" bash "$SCRIPT" >/dev/null 2>&1
)
rc=$?
if [[ "$rc" -eq 1 ]] && grep -qxF 'validate plugins/beta/probes' "$TMP/calls.log"; then
  ok "continues across remaining probe directories and exits 1 when one fails"
else
  bad "continues across remaining probe directories and exits 1 when one fails" "rc=$rc"
fi

test_harness::report
