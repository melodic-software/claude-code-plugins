#!/usr/bin/env bash
# test-scope: plugins/session-flow/hooks/hooks.json plugins/session-flow/hooks/fixtures/* plugins/session-flow/lib/hook-enabled.mjs docs/contracts/hook-telemetry/envelope.schema.json
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/agent-brief-check.test.mjs"
