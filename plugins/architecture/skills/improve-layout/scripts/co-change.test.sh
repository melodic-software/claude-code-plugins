#!/usr/bin/env bash
# Exit 0 clean, 1 findings, 2 environment (node or git missing).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2

for tool in node git; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "co-change: $tool not found on PATH" >&2
    exit 2
  fi
done

work="$(mktemp -d)" || exit 2
trap 'rm -rf "$work"' EXIT

node "$SCRIPT_DIR/co-change-checks.mjs" "$SCRIPT_DIR" "$work"
