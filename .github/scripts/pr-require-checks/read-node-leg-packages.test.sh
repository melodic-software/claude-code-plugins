#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/read-node-leg-packages.sh .github/scripts/pr-require-checks/fixtures/plan-test-lanes.txt
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/read-node-leg-packages.sh"
FIXTURE="$SELF_DIR/fixtures/plan-test-lanes.txt"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

node_plan="$(sed -n 's/^node_plan=//p' "$FIXTURE")"
expected_packages="plugins/miro/server .github/scripts/lib .github/scripts/pr-require-checks .github/actions/log-api-budget .github/scripts/upstream-apply-changelog"

: >"$TMP/env"
out="$(LEG=0 PLAN="$node_plan" GITHUB_ENV="$TMP/env" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ "$rc" -eq 0 && "$out" == "This leg tests: $expected_packages" ]] && grep -qxF "PACKAGES=$expected_packages" "$TMP/env"; then
  ok "exports space-joined PACKAGES list to GITHUB_ENV"
else
  bad "exports space-joined PACKAGES list to GITHUB_ENV" "rc=$rc out=$out env=$(cat "$TMP/env")"
fi

: >"$TMP/env"
out="$(LEG=9 PLAN="$node_plan" GITHUB_ENV="$TMP/env" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ "$rc" -eq 1 && "$out" == *"::error::the plan gives leg 9 no packages"* && ! -s "$TMP/env" ]]; then
  ok "fails closed when leg has no packages"
else
  bad "fails closed when leg has no packages" "rc=$rc out=$out"
fi

test_harness::report
