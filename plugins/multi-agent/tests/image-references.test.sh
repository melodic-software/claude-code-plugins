#!/usr/bin/env bash
# test-scope: plugins/multi-agent/skills/route/SKILL.md plugins/multi-agent/reference/vendors.md
# test-scope: docs/adr/0127-keep-routing-switches-in-config-layers-and-trial-outcomes-per-machine.md
# test-scope: plugins/user-interface/reference/types/web/icons.md docs/upstream/aiforui-course.md
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! command -v node >/dev/null 2>&1; then
  echo "SKIP: node not installed" >&2
  exit 0
fi

exec node --test "$SCRIPT_DIR/image-references.test.mjs"
