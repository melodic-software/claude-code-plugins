#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/report-configured-listing-budget.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/report-configured-listing-budget.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/repo/.claude" "$TMP/repo/plugins/skill-quality/scripts" "$TMP/repo/plugins/alpha/skills" "$TMP/repo/plugins/beta/skills"
cat >"$TMP/repo/plugins/skill-quality/scripts/check-listing-budget.sh" <<EOF
#!/usr/bin/env bash
printf '%s:%s\n' "\${CHECK_SKILL_LISTING_BUDGET_FRACTION:-}" "\$*" >"$TMP/budget.txt"
exit "\${FAIL_BUDGET:-0}"
EOF
chmod +x "$TMP/repo/plugins/skill-quality/scripts/check-listing-budget.sh"

printf '{}\n' >"$TMP/repo/.claude/settings.json"
out="$(
  cd "$TMP/repo" || exit 1
  bash "$SCRIPT" 2>&1
)"
rc=$?
if [[ "$rc" -eq 0 && ! -e "$TMP/budget.txt" && "$out" == *"::warning::.claude/settings.json no longer sets skillListingBudgetFraction"* ]]; then
  ok "warns and exits 0 when skillListingBudgetFraction is unset"
else
  bad "warns and exits 0 when skillListingBudgetFraction is unset" "rc=$rc out=$out"
fi

printf '{"skillListingBudgetFraction":0.025}\n' >"$TMP/repo/.claude/settings.json"
out="$(
  cd "$TMP/repo" || exit 1
  bash "$SCRIPT" 2>&1
)"
rc=$?
if [[ "$rc" -eq 0 ]] && grep -qxF '0.025:plugins/alpha/skills plugins/beta/skills' "$TMP/budget.txt"; then
  ok "exports configured fraction and runs check-listing-budget.sh"
else
  bad "exports configured fraction and runs check-listing-budget.sh" "rc=$rc out=$out val=$(cat "$TMP/budget.txt" 2>/dev/null)"
fi

(
  cd "$TMP/repo" || exit 1
  FAIL_BUDGET=1 bash "$SCRIPT" >/dev/null 2>&1
)
rc=$?
if [[ "$rc" -eq 1 ]]; then
  ok "propagates budget failure"
else
  bad "propagates budget failure" "rc=$rc"
fi

test_harness::report
