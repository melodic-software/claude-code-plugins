#!/usr/bin/env bash
# test-scope: scripts/plugin-contracts/bundle-hygiene.mjs scripts/plugin-contracts/bundle-hygiene.test.mjs scripts/plugin-contracts/context.mjs scripts/plugin-bundles/bundle-manifest.ts scripts/plugin-bundles/package.json
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/bundle-hygiene.test.mjs"
