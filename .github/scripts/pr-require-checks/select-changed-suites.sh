#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
# shellcheck source=scripts/lib/merge-group-diff.sh
. "$ROOT/scripts/lib/merge-group-diff.sh"

runner_temp="${RUNNER_TEMP:?RUNNER_TEMP is required}"
github_output="${GITHUB_OUTPUT:?GITHUB_OUTPUT is required}"
suites_file="$runner_temp/changed-suites.txt"

mg_diff::load
mg_diff::check_match '^scripts/(affected-tests|selection-audit|lib/(changed-files|read-list|shard-spec|pytest-python|test-git-env|suite-))'
if [[ "${DOCS_ONLY:-}" != true && "$MG_DIFF_MATCHED" -eq 0 ]]; then
  : >"$suites_file"
  echo "::notice::No scripts/affected-tests* or selection-audit* changed since $DIFF_BASE; Verify Test Scope runs on pull_request and scheduled main runs."
  echo "any=false" >>"$github_output"
  echo "list=[]" >>"$github_output"
  exit 0
fi

args=(changed --base "${DIFF_BASE:-}")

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
