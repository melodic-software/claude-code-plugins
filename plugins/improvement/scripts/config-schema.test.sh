#!/usr/bin/env bash
# test-scope: plugins/improvement/schemas/improvement.schema.json plugins/improvement/.claude-plugin/plugin.json plugins/improvement/skills/setup/SKILL.md plugins/improvement/skills/find/SKILL.md plugins/improvement/reference/config.md plugins/improvement/lib/config-cascade.mjs
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! command -v node >/dev/null 2>&1; then
  echo "SKIP: node not installed" >&2
  exit 0
fi

exec node --test "$SCRIPT_DIR/config-schema.test.mjs"
