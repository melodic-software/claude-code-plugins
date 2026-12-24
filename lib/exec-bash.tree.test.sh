#!/usr/bin/env bash
# test-scope: lib/hook-bash-parse.sh lib/hook-bash-parse.jq lib/fixtures/bps-corpus.jsonl
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
exec node exec-bash.tree.test.mjs
