#!/usr/bin/env bash
# test-scope: scripts/node-test.mjs scripts/node-test.test.mjs scripts/prepare-shared-files.sh shared-files.json shared-files.mjs scripts/plugin-bundles/adapters.ts scripts/plugin-bundles/link-library.ts scripts/plugin-bundles/regular-file.ts scripts/plugin-bundles/shared-sources.ts
set -euo pipefail
exec node --test --test-concurrency=1 "$(dirname "${BASH_SOURCE[0]}")/node-test.test.mjs"
