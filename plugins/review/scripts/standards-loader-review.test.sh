#!/usr/bin/env bash
# test-scope: plugins/review/skills/quality-gate/context/self.md plugins/review/scripts/org-standards.sh plugins/review/reference/standards-contract.md lib/standards-loader-test-helpers.sh
set -uo pipefail

_repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
while [[ -n "$_repo_root" && ! -f "$_repo_root/.claude-plugin/marketplace.json" ]]; do _repo_root="${_repo_root%/*}"; done
# shellcheck source=lib/standards-loader-test-helpers.sh
source "$_repo_root/lib/standards-loader-test-helpers.sh"
unset _repo_root

check_stage review skills/quality-gate/context/self.md
finish
