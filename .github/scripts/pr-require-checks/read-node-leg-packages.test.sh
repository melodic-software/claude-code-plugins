#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/read-node-leg-packages.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/read-node-leg-packages.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

: >"$TMP/env"
out="$(LEG=0 PLAN='{"0":["pkg/a","pkg/b"]}' GITHUB_ENV="$TMP/env" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ "$rc" -eq 0 && "$out" == "This leg tests: pkg/a pkg/b" ]] && grep -qxF 'PACKAGES=pkg/a pkg/b' "$TMP/env"; then
  ok "exports space-joined PACKAGES list to GITHUB_ENV"
else
  bad "exports space-joined PACKAGES list to GITHUB_ENV" "rc=$rc out=$out env=$(cat "$TMP/env")"
fi

: >"$TMP/env"
out="$(LEG=1 PLAN='{"0":["pkg/a"]}' GITHUB_ENV="$TMP/env" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ "$rc" -eq 1 && "$out" == *"::error::the plan gives leg 1 no packages"* && ! -s "$TMP/env" ]]; then
  ok "fails closed when leg has no packages"
else
  bad "fails closed when leg has no packages" "rc=$rc out=$out"
fi

test_harness::report
