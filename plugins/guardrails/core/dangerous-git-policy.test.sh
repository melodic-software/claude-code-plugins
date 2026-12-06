#!/usr/bin/env bash
# test-scope: plugins/guardrails/core/*.mjs
set -euo pipefail
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1
exec node --test "$(dirname "${BASH_SOURCE[0]}")/dangerous-git-policy.test.mjs"
