#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/read-go-pins.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/read-go-pins.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cat >"$TMP/pins.sh" <<'EOF'
#!/usr/bin/env bash
GO_VERSION=1.25.8
GOIMPORTS_VERSION=v0.39.0
EOF

: >"$TMP/out"
GITHUB_OUTPUT="$TMP/out" bash "$SCRIPT" "$TMP/pins.sh"
rc=$?
if [[ "$rc" -eq 0 ]] && grep -qxF 'go=1.25.8' "$TMP/out" && grep -qxF 'goimports=v0.39.0' "$TMP/out"; then
  ok "reads GO_VERSION and GOIMPORTS_VERSION into GITHUB_OUTPUT"
else
  bad "reads GO_VERSION and GOIMPORTS_VERSION into GITHUB_OUTPUT" "rc=$rc out=$(cat "$TMP/out")"
fi

GITHUB_OUTPUT="$TMP/out" bash "$SCRIPT" "$TMP/missing.sh" >/dev/null 2>&1
rc=$?
if [[ "$rc" -ne 0 ]]; then
  ok "fails when pin file is missing"
else
  bad "fails when pin file is missing" "rc=$rc"
fi

test_harness::report
