#!/usr/bin/env bash
set -euo pipefail

if [[ "${1:-}" == "--scope-only" ]]; then
  github_output="${GITHUB_OUTPUT:?GITHUB_OUTPUT is required}"
  case "${GITHUB_EVENT_NAME:-}" in
    merge_group | pull_request)
      scripts/check-git-hook-time-budget.sh --base 'HEAD^1' --scope-only >>"$github_output" ||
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

case "${GITHUB_EVENT_NAME:-}" in
  merge_group | pull_request) scripts/check-git-hook-time-budget.sh --base 'HEAD^1' ;;
  *) scripts/check-git-hook-time-budget.sh --force ;;
esac
