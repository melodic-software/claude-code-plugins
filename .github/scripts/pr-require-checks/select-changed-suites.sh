#!/usr/bin/env bash
set -euo pipefail

runner_temp="${RUNNER_TEMP:?RUNNER_TEMP is required}"
github_output="${GITHUB_OUTPUT:?GITHUB_OUTPUT is required}"
suites_file="$runner_temp/changed-suites.txt"

args=(changed --base "${DIFF_BASE:-}")
if [[ "${DOCS_ONLY:-}" != true ]]; then
  args+=(--include-selected)
fi

if ! scripts/selection-audit.sh "${args[@]}" >"$suites_file"; then
  echo "::error::scripts/selection-audit.sh changed failed; Verify Test Scope cannot know what to trace."
  exit 1
fi
cat "$suites_file"

if [[ -s "$suites_file" && "${DOCS_ONLY:-}" = true ]]; then
  echo "::error::a docs-only diff changes suites, and Verify Test Scope runs the selection trace, which a docs-only diff skips."
  exit 1
fi

if [[ -s "$suites_file" ]]; then
  echo "any=true" >>"$github_output"
else
  echo "any=false" >>"$github_output"
fi
echo "list=$(jq -Rnc '[inputs]' <"$suites_file")" >>"$github_output"
