#!/usr/bin/env bash
# test-scope: lib/git-hooks/standards-check-lib.sh lib/git-hooks/missing-tool.sh lib/git-hooks/changed-ranges.awk lib/git-hooks/nul-blob-paths.awk scripts/plugin-bundles/package.json
# test-scope: lib/git-hooks/detection.mjs lib/git-hooks/dispatcher.mjs lib/git-hooks/remote.mjs lib/git-hooks/machine.mjs lib/git-hooks/common.mjs lib/git-hooks/manifest.mjs lib/git-hooks/retirement.mjs lib/git-hooks/check-lib.sh lib/test-tmp.mjs
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
node --test "$dir/detection.test.mjs"
