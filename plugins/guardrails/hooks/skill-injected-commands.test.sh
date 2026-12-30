#!/usr/bin/env bash
# test-scope: lib/hook-bash-parse.jq plugins/guardrails/hooks/quoted-text.jq
set -euo pipefail
exec node --test "$(dirname "${BASH_SOURCE[0]}")/skill-injected-commands.test.mjs"
