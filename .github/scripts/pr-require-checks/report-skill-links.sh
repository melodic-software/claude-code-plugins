#!/usr/bin/env bash
set -euo pipefail

summary="${GITHUB_STEP_SUMMARY:?GITHUB_STEP_SUMMARY is required}"
{
  echo '### Skill links against the accepted table (report only)'
  echo '```text'
  scripts/check-skill-links.sh 2>&1 || echo "::warning::check-skill-links could not run (exit $?)"
  echo '```'
} | tee -a "$summary"
