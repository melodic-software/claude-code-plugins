#!/usr/bin/env bash
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
command -v jq >/dev/null 2>&1 || {
  echo "redact.sh: jq not found; do not show the unredacted text" >&2
  exit 2
}
exec jq -Rr -f "$SCRIPT_DIR/redact-lines.jq"
