#!/usr/bin/env bash
# test-scope: scripts/check-declared-prerequisites.mjs scripts/check-declared-prerequisites.test.mjs scripts/plugin-bundles/manifest-files.ts scripts/plugin-bundles/bundle-manifest.ts scripts/plugin-bundles/package.json
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/check-declared-prerequisites.test.mjs"
