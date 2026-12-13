#!/usr/bin/env bash
set -euo pipefail

if [[ "${GITHUB_EVENT_NAME:-}" != pull_request && -n "${DIFF_BASE:-}" ]]; then
  touched=$(git diff --name-only "$DIFF_BASE" HEAD -- plugins/skill-quality/scripts \
    'scripts/check-all-skills-verb-contract*.sh' \
    scripts/lib .github/workflows/pr-require-checks.yml \
    .github/scripts/pr-require-checks/run-skill-verb-contract.sh) ||
    touched="(git diff failed)"
  if [[ -z "$touched" ]]; then
    echo "::notice::No check-25 input changed since $DIFF_BASE; the scheduled run checks every skill."
    exit 0
  fi
fi
bash scripts/check-all-skills-verb-contract.sh
