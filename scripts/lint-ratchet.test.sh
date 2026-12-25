#!/usr/bin/env bash
# test-scope: .github/requirements-pyright.txt
# test-scope: scripts/pre-pr-check.sh scripts/lib/gate-entry.sh scripts/lib/generated-checks.sh scripts/lib/plugin-bundle-manifests.sh scripts/lib/standards-cache.sh scripts/lib/standards-cache-*.awk scripts/lib/pre-pr-parity.sh scripts/lib/shell-portability-scope.sh scripts/lib/changed-files.sh
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
python3 "$repo_root/scripts/test_lint_ratchet.py" -v
