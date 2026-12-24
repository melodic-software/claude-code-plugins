#!/usr/bin/env bash
# test-scope: scripts/plugin-contracts/retirements.mjs scripts/plugin-contracts/retirements-parser.mjs scripts/plugin-contracts/retirements.test.mjs scripts/plugin-contracts/context.mjs scripts/plugin-bundles/bundle-manifest.ts scripts/plugin-bundles/manifest-files.ts scripts/plugin-bundles/package.json
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/retirements.test.mjs"
