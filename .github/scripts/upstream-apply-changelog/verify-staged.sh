#!/usr/bin/env bash
set -euo pipefail

: "${IN:?}" "${STAGED_MANIFEST:?}"

MAX_PLAN_BYTES=262144
MAX_BUNDLE_BYTES=393216

IFS='|' read -r _artifact plan_sha bundle_sha extra <<<"$STAGED_MANIFEST"
if [[ -n "$extra" ]]; then
  echo "::error::malformed staged manifest"
  exit 1
fi

verify_file() {
  local name="$1"
  local expected="$2"
  local max_bytes="$3"
  local file="$IN/$name"
  if [[ -z "$expected" ]]; then
    if [[ -e "$file" ]]; then
      echo "::error::unexpected staged file $name without expected hash"
      exit 1
    fi
    return 0
  fi
  if [[ ! "$expected" =~ ^[0-9a-f]{64}$ ]]; then
    echo "::error::invalid expected hash for staged file $name"
    exit 1
  fi
  if [[ ! -f "$file" || -L "$file" ]]; then
    echo "::error::missing staged file $name"
    exit 1
  fi
  local size
  size=$(wc -c <"$file")
  if ((size > max_bytes)); then
    echo "::error::staged file $name is $size bytes, over cap $max_bytes"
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

while IFS= read -r -d '' entry; do
  base="${entry##*/}"
  case "$base" in
    plan.json | branches.bundle) ;;
    *)
      echo "::error::unexpected staged entry $base"
      exit 1
      ;;
  esac
done < <(find "$IN" -mindepth 1 -maxdepth 1 -print0)

verify_file "plan.json" "$plan_sha" "$MAX_PLAN_BYTES"
verify_file "branches.bundle" "$bundle_sha" "$MAX_BUNDLE_BYTES"
