#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/read-node-partition-packages.sh .github/scripts/pr-require-checks/fixtures/plan-test-lanes.txt
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/read-node-partition-packages.sh"
FIXTURE="$SELF_DIR/fixtures/plan-test-lanes.txt"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

node_plan="$(sed -n 's/^node_plan=//p' "$FIXTURE")"
expected_packages=".github/scripts/pr-merge .github/capabilities .github/scripts/pr-require-checks plugins/miro/server .github/scripts/lib .github/actions/log-api-budget .github/scripts/upstream-apply-changelog .github/scripts/plugin-eval .github/scripts/security-outside-actor .github/actions/check-kill-switch .github/scripts/post-merge-demotion-alert"

: >"$TMP/env"
out="$(PARTITION=ci-automation-miro PLAN="$node_plan" GITHUB_ENV="$TMP/env" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ "$rc" -eq 0 && "$out" == "This partition tests: $expected_packages" ]] && grep -qxF "PACKAGES=$expected_packages" "$TMP/env"; then
  ok "exports space-joined PACKAGES list to GITHUB_ENV for semantic slug partition"
else
  bad "exports space-joined PACKAGES list to GITHUB_ENV for semantic slug partition" "rc=$rc out=$out env=$(cat "$TMP/env")"
fi

: >"$TMP/env"
out="$(PARTITION=unknown-partition PLAN="$node_plan" GITHUB_ENV="$TMP/env" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ "$rc" -eq 1 && "$out" == *"::error::the plan gives partition unknown-partition no packages"* && ! -s "$TMP/env" ]]; then
  ok "fails closed when partition has no packages"
else
  bad "fails closed when partition has no packages" "rc=$rc out=$out"
fi

test_harness::report
