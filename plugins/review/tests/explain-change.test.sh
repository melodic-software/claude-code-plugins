#!/usr/bin/env bash
# test-scope: plugins/review/skills/explain-change/SKILL.md
# test-scope: plugins/review/.claude-plugin/plugin.json config/review-digest.yaml plugins/review/view-bridge/session-bridge.conf lib/claude_config_dir.py
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! command -v node >/dev/null 2>&1; then
  echo "SKIP: node not installed" >&2
  exit 0
fi

exec node --test "$SCRIPT_DIR/explain-change.test.mjs"
