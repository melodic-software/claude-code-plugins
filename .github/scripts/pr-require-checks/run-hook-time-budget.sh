#!/usr/bin/env bash
set -euo pipefail

base="${DIFF_BASE:-HEAD^1}"

if [[ "${1:-}" == "--scope-only" ]]; then
  github_output="${GITHUB_OUTPUT:?GITHUB_OUTPUT is required}"
  case "${GITHUB_EVENT_NAME:-}" in
    merge_group | pull_request)
      scripts/check-git-hook-time-budget.sh --base "$base" --scope-only >>"$github_output" ||
        echo "applies=true" >>"$github_output"
      ;;
    *) echo "applies=true" >>"$github_output" ;;
  esac
  exit 0
fi

if [[ "$#" -gt 0 ]]; then
  echo "::error::run-hook-time-budget.sh: unknown option $1" >&2
  exit 2
fi

mode_args=()
if [[ "${RUNNER_OS:-}" == Windows ]]; then
  mode_args=(--pre-commit-mode report)
fi

case "${GITHUB_EVENT_NAME:-}" in
  merge_group | pull_request) scripts/check-git-hook-time-budget.sh --base "$base" "${mode_args[@]}" ;;
  *) scripts/check-git-hook-time-budget.sh --force "${mode_args[@]}" ;;
esac
