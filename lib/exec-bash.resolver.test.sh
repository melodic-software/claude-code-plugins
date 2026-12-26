#!/usr/bin/env bash
# test-scope: lib/package.json
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
exec node exec-bash.resolver.test.mjs
