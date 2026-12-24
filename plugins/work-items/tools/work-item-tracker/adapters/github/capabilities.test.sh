#!/usr/bin/env bash
set -uo pipefail
S="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/capabilities.sh"
source "$(dirname "$S")/../../lib/verb-test-helpers.sh"

assert_help "$S"
assert_usage_error "$S" unexpected-arg
[[ $FAILED -eq 0 ]] || exit 1
