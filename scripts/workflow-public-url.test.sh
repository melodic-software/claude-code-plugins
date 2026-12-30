#!/usr/bin/env bash
# test-scope: scripts/workflow-public-url.test.mjs plugins/discovery/workflows/research-sweep.js plugins/knowledge/workflows/docpage-digest-batch.js plugins/multi-agent/workflows/drift-audit.js plugins/multi-agent/workflows/registry-audit.js
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/workflow-public-url.test.mjs"
