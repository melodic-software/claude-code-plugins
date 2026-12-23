#!/usr/bin/env bash
# test-scope: plugins/planning/skills/interview/SKILL.md plugins/planning/skills/interview/context/loop.md plugins/planning/scripts/org-standards.sh plugins/planning/reference/standards-contract.md lib/standards-loader-test-helpers.sh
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

assert_eq "planning/skills/interview: SKILL.md sends an engineering session to the loop spoke's engineering defaults" 1 \
  "$(grep -cF "[\`context/loop.md\`](context/loop.md) \"Engineering defaults\"" "$SCRIPT_DIR/../plugins/planning/skills/interview/SKILL.md")"
check_stage planning skills/interview/context/loop.md
finish
