#!/usr/bin/env bash
# test-scope: plugins/improvement/skills/find/scripts/dependency-staleness.mjs plugins/improvement/skills/find/scripts/dependency-staleness-parsers.mjs plugins/improvement/skills/find/scripts/stage1-lib.mjs docs/contracts/candidate-handoff/candidate-handoff.schema.json
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/dependency-staleness.test.mjs"
