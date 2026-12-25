#!/usr/bin/env bash
# test-scope: lib/hook-bash-bind.jq lib/hook-git.sh lib/hook-json.sh lib/hook-path.sh lib/hook-shell-words.sh
# test-scope: plugins/guardrails/core/*.mjs
# test-scope: plugins/guardrails/hooks/command-folders.jq plugins/guardrails/hooks/command-folders.sh plugins/guardrails/hooks/discard-loss.sh
set -euo pipefail
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1
exec node --test "$(dirname "${BASH_SOURCE[0]}")/dangerous-git-policy.test.mjs"
