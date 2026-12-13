#!/usr/bin/env bash
set -euo pipefail

status=0
while IFS= read -r dir; do
  echo "::group::$dir"
  bash plugins/skill-quality/scripts/measure-invocation.sh validate "$dir" || status=1
  echo "::endgroup::"
done < <(find plugins -mindepth 2 -maxdepth 2 -name probes -type d | sort)
exit "$status"
