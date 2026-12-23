#!/usr/bin/env bash
set -eo pipefail
: "${IN:=}" "${OUT:=}"

[[ -f "$IN/plan.json" ]] || {
  echo "::error::the apply-changelog job left no ci-plan.json"
  exit 1
}
node "$(dirname "${BASH_SOURCE[0]}")/upstream-apply-changelog.mjs" plan-files
rm -rf "${OUT:?}"
mkdir -p "$OUT"
cp "$IN/plan.json" "$OUT/plan.json"
