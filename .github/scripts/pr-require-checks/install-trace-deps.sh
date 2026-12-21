#!/usr/bin/env bash
set -euo pipefail

partition="${PARTITION:-${SHARD:-}}"
: "${partition:?PARTITION is required}"
partition_needs_json="${PARTITION_NEEDS:-${LEG_PLAN:-}}"
: "${partition_needs_json:?PARTITION_NEEDS is required}"

command -v strace >/dev/null || sudo apt-get install -y --no-install-recommends strace || {
  echo "::error::strace is missing and could not be installed; the selection trace cannot run."
  exit 1
}

partition_needs=$(jq -er --arg partition "$partition" '.[$partition]' <<<"$partition_needs_json") || {
  echo "::error::PARTITION_NEEDS could not be parsed for partition $partition"
  exit 1
}

bash .github/scripts/pr-require-checks/setup-bash-toolchains.sh "$partition_needs"
