#!/usr/bin/env bash
set -euo pipefail

: "${IN:?}" "${STAGED_MANIFEST:?}"

IFS='|' read -r _artifact plan_sha bundle_sha _extra <<<"$STAGED_MANIFEST"

verify_file() {
  local name="$1"
  local expected="$2"
  local file="$IN/$name"
  if [[ -z "$expected" ]]; then
    if [[ -e "$file" ]]; then
      echo "::error::unexpected staged file $name without expected hash"
      exit 1
    fi
    return 0
  fi
  if [[ ! -f "$file" || -L "$file" ]]; then
    echo "::error::missing staged file $name"
    exit 1
  fi
  local actual
  actual=$(sha256sum <"$file")
  actual="${actual%% *}"
  if [[ "$actual" != "$expected" ]]; then
    echo "::error::staged file $name hash mismatch"
    exit 1
  fi
}

verify_file "plan.json" "$plan_sha"
verify_file "branches.bundle" "$bundle_sha"
