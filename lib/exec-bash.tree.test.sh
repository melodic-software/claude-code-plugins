#!/usr/bin/env bash
# test-scope: lib/hook-utils.sh lib/fixtures/bps-corpus.jsonl
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
exec node exec-bash.tree.test.mjs
