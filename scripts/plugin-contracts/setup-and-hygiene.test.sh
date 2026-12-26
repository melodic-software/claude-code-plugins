#!/usr/bin/env bash
# test-scope: scripts/plugin-contracts/setup-and-hygiene.mjs scripts/plugin-contracts/setup-and-hygiene.test.mjs scripts/plugin-contracts/context.mjs scripts/org-agnosticism-tokens.txt
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/setup-and-hygiene.test.mjs"
