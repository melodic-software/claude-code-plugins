#!/usr/bin/env bash
set -euo pipefail
shopt -s inherit_errexit

. scripts/lib/standards-cache.sh

github_output="${GITHUB_OUTPUT:?GITHUB_OUTPUT is required}"
base="${DIFF_BASE:-HEAD^1}"

budget_out="$(mktemp)"
jobs_out="$(mktemp)"
trap 'rm -f "$budget_out" "$jobs_out"' EXIT

GITHUB_OUTPUT="$budget_out" bash .github/scripts/pr-require-checks/run-hook-time-budget.sh --scope-only
scripts/check-excluded-hook-jobs.sh --scope-only HEAD "$base" >"$jobs_out" || echo "plugin_hooks=true" >"$jobs_out"

applies="$(awk -F= '$1 == "applies" { v = $2 } END { print v == "" ? "true" : v }' "$budget_out")"
plugin_hooks="$(awk -F= '$1 == "plugin_hooks" { v = $2 } END { print v == "" ? "false" : v }' "$jobs_out")"
excluded_tags="$(standards_cache::exclude_tags lefthook.yml)"
need_tools="false"
if [[ "$applies" == "true" || "$plugin_hooks" == "true" ]] || grep -q $'^pre-commit\t' <<<"$excluded_tags"; then
  need_tools="true"
fi

{
  printf 'applies=%s\n' "$applies"
  printf 'plugin_hooks=%s\n' "$plugin_hooks"
  printf 'need_tools=%s\n' "$need_tools"
} >>"$github_output"
