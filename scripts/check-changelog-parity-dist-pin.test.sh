#!/usr/bin/env bash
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
out=""
rc=0

mk_git_repo() {
  fixture_tree::build repo --sut "$SCRIPT"
  git_init_test_repo "$repo"
}

commit_all() { git -C "$repo" add -A >/dev/null && git -C "$repo" commit -qm "$1"; }

mk_plugin() {
  local name="$1" version="$2"
  mkdir -p "$repo/plugins/$name/.claude-plugin"
  printf '{ "name": "%s", "version": "%s" }\n' "$name" "$version" >"$repo/plugins/$name/.claude-plugin/plugin.json"
  printf '# Changelog\n\n## [%s] - 2026-01-01\n\n- Initial release.\n' "$version" >"$repo/plugins/$name/CHANGELOG.md"
}

mk_marketplace() {
  local sha="$1" ref="${2:-dist}"
  mkdir -p "$repo/.claude-plugin"
  printf '{\n  "plugins": [\n    {\n      "name": "alpha",\n      "source": {\n        "source": "git-subdir",\n        "url": "https://github.com/melodic-software/claude-code-plugins.git",\n        "path": "plugins/alpha",\n        "ref": "%s",\n        "sha": "%s"\n      }\n    }\n  ]\n}\n' "$ref" "$sha" >"$repo/.claude-plugin/marketplace.json"
}

bump_alpha() {
  printf '{ "name": "alpha", "version": "1.1.0" }\n' >"$repo/plugins/alpha/.claude-plugin/plugin.json"
  printf '# Changelog\n\n## [1.1.0] - 2026-01-02\n\n- Rebuilt plugin bundle for updated shared source(s): lib/shared.sh.\n\n## [1.0.0] - 2026-01-01\n\n- Initial release.\n' >"$repo/plugins/alpha/CHANGELOG.md"
}

run_case() {
  local base_sha="$1" head_sha="$2" head_ref="$3" mode="${4:-fragment}" ref="${5:-dist}"
  mk_git_repo
  mk_plugin alpha 1.0.0
  [[ "$mode" == fragment ]] && printf 'alpha\n' >"$repo/scripts/fragment-plugins.txt"
  mk_marketplace "$base_sha" "$ref"
  commit_all base
  local base
  base="$(git -C "$repo" rev-parse HEAD)"
  bump_alpha
  mk_marketplace "$head_sha" "$ref"
  commit_all change
  out="$(cd "$repo" && CHANGELOG_HEAD_REF="$head_ref" bash scripts/check-changelog-parity.sh --check-bump "$base" 2>&1)"
  rc=$?
  rm -rf "$repo"
}

SHA_A="1111111111111111111111111111111111111111"
SHA_B="2222222222222222222222222222222222222222"

run_case "$SHA_A" "$SHA_B" release/plugins fragment dist
if [[ $rc -eq 0 ]]; then
  ok "release bump without a fragment passes when marketplace.json advances its dist pin sha"
else
  fail "release dist bundle rebuild bump wrongly failed: rc=$rc out='$out'"
fi

run_case "$SHA_A" "$SHA_A" release/plugins fragment dist
if [[ $rc -eq 1 && "$out" == *"BUMP WITHOUT CHANGE: alpha went 1.0.0 -> 1.1.0"* ]]; then
  ok "release bump with an unchanged marketplace.json dist pin sha still fails BUMP WITHOUT CHANGE"
else
  fail "unchanged dist pin sha wrongly excused bump: rc=$rc out='$out'"
fi

run_case "$SHA_A" "$SHA_B" release/plugins fragment main
if [[ $rc -eq 1 && "$out" == *"BUMP WITHOUT CHANGE: alpha went 1.0.0 -> 1.1.0"* ]]; then
  ok "release bump with a non-dist marketplace ref does not excuse BUMP WITHOUT CHANGE"
else
  fail "non-dist ref wrongly excused bump: rc=$rc out='$out'"
fi

run_case "$SHA_A" "$SHA_B" "" legacy dist
if [[ $rc -eq 1 && "$out" == *"BUMP WITHOUT CHANGE: alpha went 1.0.0 -> 1.1.0"* ]]; then
  ok "non-release branch cannot bypass BUMP WITHOUT CHANGE by editing marketplace.json dist sha"
else
  fail "non-release marketplace dist sha edit wrongly excused bump: rc=$rc out='$out'"
fi

mk_git_repo
mk_plugin alpha 1.0.0
printf 'alpha\n' >"$repo/scripts/fragment-plugins.txt"
mk_marketplace "$SHA_A" dist
commit_all base
base="$(git -C "$repo" rev-parse HEAD)"
bump_alpha
printf '{not valid json\n' >"$repo/.claude-plugin/marketplace.json"
commit_all corrupt
out="$(cd "$repo" && CHANGELOG_HEAD_REF=release/plugins bash scripts/check-changelog-parity.sh --check-bump "$base" 2>&1)"
rc=$?
rm -rf "$repo"
if [[ $rc -eq 2 && "$out" == *"failed to parse .claude-plugin/marketplace.json"* ]]; then
  ok "malformed marketplace.json on release branch fails closed with exit 2"
else
  fail "malformed marketplace.json did not fail closed: rc=$rc out='$out'"
fi

test_harness::report
