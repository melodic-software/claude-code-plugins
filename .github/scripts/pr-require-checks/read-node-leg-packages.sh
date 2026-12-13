#!/usr/bin/env bash
set -euo pipefail

leg="${LEG:?LEG is required}"
plan="${PLAN:?PLAN is required}"
github_env="${GITHUB_ENV:?GITHUB_ENV is required}"

packages=$(jq -er --arg leg "$leg" '.[$leg] // [] | join(" ")' <<<"$plan") && [[ -n "$packages" ]] || {
  echo "::error::the plan gives leg $leg no packages; a leg exists only to run some."
  exit 1
}
echo "This leg tests: $packages"
echo "PACKAGES=$packages" >>"$github_env"
