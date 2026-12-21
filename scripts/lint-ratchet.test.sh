#!/usr/bin/env bash
# test-scope: scripts/run-ruff.sh ruff.toml biome.json package-lock.json .github/requirements-ci.txt
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
python3 "$repo_root/scripts/test_lint_ratchet.py" -v
