#!/usr/bin/env bash
# test-scope: plugins/guardrails/core/shell-parse.mjs plugins/guardrails/core/dangerous-git-policy.mjs
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/dangerous-git-policy.test.mjs"
