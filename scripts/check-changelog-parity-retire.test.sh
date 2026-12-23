#!/usr/bin/env bash
# test-scope: scripts/check-changelog-parity.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SELF_DIR/check-changelog-parity.sh"

# shellcheck source=test-git-helpers.sh
. "$SELF_DIR/test-git-helpers.sh"
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh"

repo=""
for home in contracts conventions; do
  fixture_tree::build repo --sut "$SCRIPT"
  git_init_test_repo "$repo"
  mkdir -p "$repo/plugins/alpha/.claude-plugin" "$repo/docs/$home/demo"
  printf '{ "name": "alpha", "version": "1.0.0" }\n' >"$repo/plugins/alpha/.claude-plugin/plugin.json"
  printf '# Changelog\n\n## [1.0.0]\n' >"$repo/plugins/alpha/CHANGELOG.md"
  printf '# Demo\n' >"$repo/docs/$home/demo/README.md"
  printf '# Changelog\n\n## 2.0.0 - 2026-01-02\n\n- two\n' >"$repo/docs/$home/demo/CHANGELOG.md"
  git -C "$repo" add -A >/dev/null && git -C "$repo" commit -qm base
  base="$(git -C "$repo" rev-parse HEAD)"
  rm -f "$repo/docs/$home/demo/CHANGELOG.md"
  git -C "$repo" add -A >/dev/null && git -C "$repo" commit -qm "retire $home changelog"
  out="$(cd "$repo" && bash scripts/check-changelog-parity.sh --check-preserved "$base" 2>&1)"
  rc=$?
  if [[ $rc -eq 0 ]]; then
    ok "deleting docs/$home/*/CHANGELOG.md while its directory survives passes --check-preserved"
  else
    fail "docs/$home/*/CHANGELOG.md deletion failed: rc=$rc out='$out'"
  fi
  rm -rf "$repo"
done

test_harness::report
