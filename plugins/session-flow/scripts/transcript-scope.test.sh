#!/usr/bin/env bash
# test-scope: plugins/session-flow/scripts/transcript-scope.mjs plugins/session-flow/schemas/session-flow.schema.json plugins/session-flow/lib/hook-enabled.mjs plugins/session-flow/lib/yaml-subset.mjs
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/transcript-scope.test.mjs"
