#!/usr/bin/env bash
# test-scope: scripts/plugin-contracts/manifests-and-catalog.mjs scripts/plugin-contracts/manifests-and-catalog.test.mjs scripts/plugin-contracts/context.mjs
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/manifests-and-catalog.test.mjs"
