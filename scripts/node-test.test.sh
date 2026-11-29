#!/usr/bin/env bash
set -euo pipefail
exec node --test --test-concurrency=1 "$(dirname "${BASH_SOURCE[0]}")/node-test.test.mjs"
