#!/usr/bin/env bash
set -euo pipefail

: "${IN:?}" "${STAGED_MANIFEST:?}"

MAX_PLAN_BYTES=262144

IFS='|' read -r _artifact plan_sha extra <<<"$STAGED_MANIFEST"
if [[ -n "$extra" ]]; then
  echo "::error::malformed staged manifest"
  exit 1
fi

while IFS= read -r -d '' entry; do
  base="${entry##*/}"
  case "$base" in
    plan.json) ;;
    *)
      echo "::error::unexpected staged entry $base"
      exit 1
      ;;
  esac
done < <(find "$IN" -mindepth 1 -maxdepth 1 -print0)

file="$IN/plan.json"
if [[ ! "$plan_sha" =~ ^[0-9a-f]{64}$ ]]; then
  echo "::error::invalid expected hash for staged file plan.json"
  exit 1
fi
if [[ ! -f "$file" || -L "$file" ]]; then
  echo "::error::missing staged file plan.json"
  exit 1
fi
size=$(wc -c <"$file")
if ((size > MAX_PLAN_BYTES)); then
  echo "::error::staged file plan.json is $size bytes, over cap $MAX_PLAN_BYTES"
  exit 1
fi
actual=$(sha256sum <"$file")
if [[ "${actual%% *}" != "$plan_sha" ]]; then
  echo "::error::staged file plan.json hash mismatch"
  exit 1
fi
