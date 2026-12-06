#!/usr/bin/env bash
# test-scope: plugins/guardrails/core/*.mjs
# test-scope: plugins/guardrails/hooks/block-dangerous-git.mjs plugins/guardrails/hooks/session-attended.mjs plugins/guardrails/hooks/session-attended.env
# test-scope: plugins/guardrails/hooks/abort-boundary.sh plugins/guardrails/hooks/block-dangerous-git.sh plugins/guardrails/hooks/guard-requires.sh plugins/guardrails/hooks/hook-bash-parse.sh plugins/guardrails/hooks/hook-git-parse.sh plugins/guardrails/hooks/hook-git.sh plugins/guardrails/hooks/hook-json.sh plugins/guardrails/hooks/hook-output.sh plugins/guardrails/hooks/hook-path.sh plugins/guardrails/hooks/hook-shell-words.sh plugins/guardrails/hooks/hook-stdin.sh plugins/guardrails/hooks/hook-telemetry.sh plugins/guardrails/hooks/refuse.sh plugins/guardrails/hooks/session-attended.sh
# test-scope: plugins/guardrails/lib/powershell/ps-command.sh
set -euo pipefail
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1
exec node --test "$(dirname "${BASH_SOURCE[0]}")/block-dangerous-git-node.test.mjs"
