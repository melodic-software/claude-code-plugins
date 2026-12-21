#!/usr/bin/env bash
set -euo pipefail

partition="${PARTITION:-${LEG:-}}"
: "${partition:?PARTITION is required}"
plan="${PLAN:?PLAN is required}"
github_env="${GITHUB_ENV:?GITHUB_ENV is required}"

packages=$(jq -er --arg partition "$partition" '.[$partition] // [] | join(" ")' <<<"$plan") && [[ -n "$packages" ]] || {
  echo "::error::the plan gives partition $partition no packages; a partition exists only to run some."
  exit 1
}
echo "This partition tests: $packages"
echo "PACKAGES=$packages" >>"$github_env"
