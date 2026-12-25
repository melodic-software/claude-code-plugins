#!/usr/bin/env bash
# test-scope: scripts/plugin-bundles.d/contracts.txt scripts/plugin-bundles.d/cross-plugin.txt scripts/plugin-bundles.d/lib-docs.txt scripts/plugin-bundles.d/lib-js.txt scripts/plugin-bundles.d/lib-shell.txt scripts/plugin-bundles.d/prerequisites.txt scripts/plugin-bundles/package.json
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/check-view-medium-lists.test.mjs"
