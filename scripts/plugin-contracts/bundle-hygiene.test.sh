#!/usr/bin/env bash
# test-scope: scripts/plugin-contracts/bundle-hygiene.mjs scripts/plugin-contracts/bundle-hygiene.test.mjs scripts/plugin-contracts/context.mjs scripts/plugin-bundles/adapters.ts scripts/plugin-bundles/assembler.ts scripts/plugin-bundles/bundle-manifest.ts scripts/plugin-bundles/manifest-files.ts scripts/plugin-bundles/ports.ts scripts/plugin-bundles/package.json scripts/plugin-bundles/regular-file.ts scripts/plugin-bundles/shared-sources.ts
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/bundle-hygiene.test.mjs"
