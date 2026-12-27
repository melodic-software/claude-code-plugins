#!/usr/bin/env bash
set -euo pipefail

threshold="${SHELL_SHARD_THRESHOLD:-400}"
if selected="$(scripts/select-shell-lint-files.sh "${DIFF_BASE:-}" 2>/dev/null)"; then
  count="$(printf '%s\n' "$selected" | sed '/^$/d' | wc -l)"
  if [[ -z "$selected" || "$count" -ge "$threshold" ]]; then
    partitions='["1/4","2/4","3/4","4/4"]'
  else
    partitions='["1/1"]'
  fi
else
  partitions='["1/4","2/4","3/4","4/4"]'
fi

printf 'partitions=%s\n' "$partitions" >>"${GITHUB_OUTPUT:?GITHUB_OUTPUT is required}"
