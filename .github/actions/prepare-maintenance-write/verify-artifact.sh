#!/usr/bin/env bash
set -euo pipefail

DIR="${DIR:?DIR is required}"
MAX_BYTES="${MAX_BYTES:-1048576}"
FILE_1="${FILE_1:-}"
SHA_1="${SHA_1:-}"
FILE_2="${FILE_2:-}"
SHA_2="${SHA_2:-}"
OPTIONAL_2="${OPTIONAL_2:-false}"

pairs=()
if [[ -n "$FILE_1" ]]; then
  pairs+=("$FILE_1:$SHA_1")
fi
if [[ -n "$FILE_2" ]]; then
  if [[ "$OPTIONAL_2" != "true" ]] || [[ -n "$SHA_2" ]]; then
    pairs+=("$FILE_2:$SHA_2")
  elif [[ -e "$DIR/$FILE_2" ]] || [[ -L "$DIR/$FILE_2" ]]; then
    echo "::error::the artifact holds $FILE_2 with no recorded SHA-256"
    exit 1
  fi
fi

for pair in "${pairs[@]}"; do
  name="${pair%%:*}"
  want="${pair#*:}"
  file="$DIR/$name"
  if [[ -L "$file" ]] || [[ ! -f "$file" ]] || [[ "$(wc -c <"$file" | tr -d '[:space:]')" -gt "$MAX_BYTES" ]]; then
    echo "::error::the artifact holds no $name of at most $MAX_BYTES bytes"
    exit 1
  fi
  sum=$(sha256sum <"$file")
  if ! [[ "$want" =~ ^[0-9a-f]{64}$ ]] || [[ "${sum%% *}" != "$want" ]]; then
    echo "::error::$name does not match the SHA-256 the scan job recorded"
    exit 1
  fi
done
