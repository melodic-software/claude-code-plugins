#!/usr/bin/env bash
# test-scope: plugins/improvement/skills/find/SKILL.md plugins/improvement/scripts/org-standards.sh plugins/improvement/reference/standards-contract.md lib/standards-loader-test-helpers.sh scripts/plugin-bundles.d/contracts.txt
set -uo pipefail

_repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
while [[ -n "$_repo_root" && ! -f "$_repo_root/.claude-plugin/marketplace.json" ]]; do _repo_root="${_repo_root%/*}"; done
[[ -n "$_repo_root" ]] || {
  echo 'cannot locate repo root (.claude-plugin/marketplace.json)' >&2
  exit 2
}
# shellcheck source=lib/standards-loader-test-helpers.sh
source "$_repo_root/lib/standards-loader-test-helpers.sh"
unset _repo_root

check_stage improvement skills/find/SKILL.md
finish
