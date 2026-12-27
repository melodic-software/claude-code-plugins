#!/usr/bin/env bash
# test-scope: lib/publish-gate.mjs lib/package.json lib/references/* lib/references/*/* prompts/loops/*
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/docs-hygiene.test.mjs"
