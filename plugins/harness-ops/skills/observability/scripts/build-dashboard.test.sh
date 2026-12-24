#!/usr/bin/env bash
# Exit 0 clean, 1 findings, 2 environment (node missing).
# test-scope: plugins/harness-ops/skills/observability/SKILL.md plugins/harness-ops/.claude-plugin/plugin.json
set -euo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2

if ! command -v node >/dev/null 2>&1; then
  echo "build-dashboard: node not found on PATH" >&2
  exit 2
fi

work="$(mktemp -d)" || exit 2
trap 'rm -rf "$work"' EXIT

node "$SCRIPT_DIR/tests/build-dashboard-cases.mjs" "$SCRIPT_DIR" "$work"

echo "build-dashboard: all cases passed"
