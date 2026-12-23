#!/usr/bin/env bash
# test-scope: plugins/overengineering/scripts/findings-artifact.mjs plugins/overengineering/scripts/findings-artifact.test.mjs plugins/overengineering/lib/yaml-subset.mjs plugins/overengineering/reference/consumer-config.md plugins/overengineering/context/findings-artifact.md
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
if ! command -v node >/dev/null 2>&1; then
  echo "findings-artifact.test.sh: node not found on PATH" >&2
  exit 2
fi

node --test "$SCRIPT_DIR/findings-artifact.test.mjs"
