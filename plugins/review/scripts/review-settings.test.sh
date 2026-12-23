#!/usr/bin/env bash
# test-scope: plugins/review/scripts/review-settings.mjs plugins/review/scripts/review-settings.test.mjs plugins/review/schemas/review.schema.json plugins/review/.claude-plugin/plugin.json plugins/review/lib/resolve-convention-home.sh
# test-scope: plugins/review/skills/setup/scripts/setup-apply.mjs plugins/review/lib/setup-apply.mjs plugins/review/lib/yaml-subset.mjs plugins/review/lib/parse-concern-value.sh plugins/review/lib/yaml-subset.awk
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
if ! command -v node >/dev/null 2>&1; then
  echo "review-settings.test.sh: node not found on PATH" >&2
  exit 2
fi

node --test "$SCRIPT_DIR/review-settings.test.mjs"
