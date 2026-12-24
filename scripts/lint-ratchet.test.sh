#!/usr/bin/env bash
# test-scope: biome.json package-lock.json lib/ratchet.py .github/scripts/pr-require-checks/install-ci-requirements.sh
# test-scope: scripts/run-lint-repo-hygiene.sh scripts/aggregate-hygiene-results.sh scripts/lib/hygiene-runner.sh scripts/lib/merge-group-diff.sh
# test-scope: scripts/pre-pr-check.sh scripts/lib/gate-entry.sh scripts/lib/standards-cache.sh scripts/lib/pre-pr-parity.sh scripts/lib/shell-portability-scope.sh scripts/lib/changed-files.sh
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
python3 "$repo_root/scripts/test_lint_ratchet.py" -v
