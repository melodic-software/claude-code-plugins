#!/usr/bin/env bash
set -euo pipefail

: "${GITHUB_OUTPUT:?}"

base="${BASE_REF:+origin/$BASE_REF}"
if [[ -z "$base" ]]; then
  echo "::notice::A ${GITHUB_EVENT_NAME:-run} run with no usable base runs every Windows step."
elif [[ -x scripts/check-docs-only.sh ]] && [[ "$(scripts/check-docs-only.sh "$base" 2>/dev/null)" == "docs_only=true" ]]; then
  printf 'windows_lanes=[]\nrun_windows=false\nmacos_lanes=[]\nrun_macos=false\nwindows_steps=[]\n' >>"$GITHUB_OUTPUT"
  exit 0
fi

rc=0
timeout 10m scripts/plan-test-lanes.sh ${base:+--base "$base"} >>"$GITHUB_OUTPUT" || rc=$?
if [[ "$rc" -eq 124 ]]; then
  echo "::error::The planner ran past 10 minutes, so no Windows or macOS step ran. This is a failed plan, not an empty one."
fi
exit "$rc"
