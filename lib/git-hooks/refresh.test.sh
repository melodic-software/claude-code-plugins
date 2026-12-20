#!/usr/bin/env bash
# test-scope: lib/git-hooks/refresh.mjs lib/git-hooks/install.mjs lib/git-hooks/common.mjs lib/git-hooks/manifest.mjs lib/git-hooks/retirement.mjs lib/git-hooks/detection.mjs lib/git-hooks/dispatcher.mjs lib/git-hooks/remote.mjs lib/git-hooks/machine.mjs lib/git-hooks/check-lib.sh lib/git-hooks/test-helpers.mjs plugins/*/.claude-plugin/plugin.json plugins/*/git-hooks/entries.json
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
node --test "$dir/refresh.test.mjs"
