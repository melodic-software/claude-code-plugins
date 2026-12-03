#!/usr/bin/env bash
# test-scope: lib/fixtures/posttoolbatch-docs-sample.json
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
exec node exec-bash.gates.test.mjs
