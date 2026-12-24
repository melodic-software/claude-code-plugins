#!/usr/bin/env bash
# test-scope: lib/hook-bash-parse.sh lib/hook-bash-parse.jq lib/hook-bash-parse-oracle-run.sh lib/hook-test-helpers.sh
exec bash "$(dirname "${BASH_SOURCE[0]}")/hook-bash-parse-oracle-run.sh" b
