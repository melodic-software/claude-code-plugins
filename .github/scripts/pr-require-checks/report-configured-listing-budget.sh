#!/usr/bin/env bash
set -euo pipefail

fraction="$(jq -r '.skillListingBudgetFraction // empty' .claude/settings.json)"
if [[ -z "$fraction" ]]; then
  echo "::warning::.claude/settings.json no longer sets skillListingBudgetFraction, so this repo is back on the harness default (0.01) and there is no configured fraction to measure. Restore the key or retire this step."
  exit 0
fi
echo "skillListingBudgetFraction read from .claude/settings.json: $fraction"
CHECK_SKILL_LISTING_BUDGET_FRACTION="$fraction" \
  bash plugins/skill-quality/scripts/check-listing-budget.sh plugins/*/skills
