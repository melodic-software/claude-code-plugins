#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/block-dangerous-git.mjs plugins/guardrails/core/dangerous-git-policy.mjs plugins/guardrails/core/shell-parse.mjs
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/block-dangerous-git-node.test.mjs"
