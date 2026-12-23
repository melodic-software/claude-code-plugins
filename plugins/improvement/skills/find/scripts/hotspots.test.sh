#!/usr/bin/env bash
# test-scope: plugins/improvement/skills/find/scripts/hotspots.mjs plugins/improvement/schemas/improvement.schema.json plugins/improvement/lib/config-cascade.mjs plugins/improvement/lib/yaml-subset.mjs docs/contracts/candidate-handoff/candidate-handoff.schema.json
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/hotspots.test.mjs"
