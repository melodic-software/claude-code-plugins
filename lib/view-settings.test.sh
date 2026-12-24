#!/usr/bin/env bash
# test-scope: plugins/*/.claude-plugin/plugin.json scripts/shared-copies.txt scripts/plugin-bundles.d/*.txt lib/view-settings.fixtures.mjs lib/view-settings.mjs lib/config-cascade.mjs lib/yaml-subset.mjs lib/view-registry.mjs scripts/plugin-bundles/manifest-files.ts scripts/plugin-bundles/bundle-manifest.ts scripts/plugin-bundles/package.json
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/view-settings.test.mjs"
