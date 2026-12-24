#!/usr/bin/env bash
# test-scope: scripts/plugin-contracts/hook-enablement-and-keying.mjs scripts/plugin-contracts/hook-enablement-and-keying.test.mjs scripts/plugin-contracts/context.mjs scripts/plugin-bundles/bundle-manifest.ts scripts/plugin-bundles/manifest-files.ts scripts/plugin-bundles/package.json
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/hook-enablement-and-keying.test.mjs"
