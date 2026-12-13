#!/usr/bin/env bash
set -euo pipefail

shard="${SHARD:?SHARD is required}"
leg_plan="${LEG_PLAN:?LEG_PLAN is required}"

command -v strace >/dev/null || sudo apt-get install -y --no-install-recommends strace || {
  echo "::error::strace is missing and could not be installed; the selection trace cannot run."
  exit 1
}

shard_needs=$(jq -er --arg shard "$shard" '.[$shard] // ""' <<<"$leg_plan") || {
  echo "::error::LEG_PLAN could not be parsed for shard $shard"
  exit 1
}

bash .github/scripts/pr-require-checks/setup-bash-toolchains.sh "$shard_needs"
