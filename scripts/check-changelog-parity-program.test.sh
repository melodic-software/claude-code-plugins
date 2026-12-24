#!/usr/bin/env bash
# test-scope: scripts/check-changelog-parity.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh" || exit 2

repo=""
fixture_tree::build repo --sut check-changelog-parity.sh --plugins --git
mkdir -p "$repo/plugins/alpha/.claude-plugin" || exit 2
printf '{"name": "alpha", "version": "1.0.0"}\n' >"$repo/plugins/alpha/.claude-plugin/plugin.json"
printf '# Changelog\n\n## [1.0.0]\n\n- First.\n' >"$repo/plugins/alpha/CHANGELOG.md"
git -C "$repo" add -A && git -C "$repo" commit -qm "fixture" || exit 2

run_mode() {
  local -a args
  read -ra args <<<"$1"
  out="$(cd "$repo" && bash scripts/check-changelog-parity.sh "${args[@]}" 2>&1)" && rc=0 || rc=$?
}

expect_not_checked() {
  if [[ "$rc" -eq 2 && "$out" == *"$2"* && "$out" == *"no changelog was checked"* ]]; then
    ok "$1"
  else
    bad "$1" "rc=$rc out=$out"
  fi
}

# Each row pairs a mode with the program that mode reads.
while IFS='|' read -r mode program; do
  path="$repo/scripts/lib/$program"

  run_mode "$mode"
  if [[ "$rc" -eq 0 ]]; then
    ok "$mode passes while $program runs"
  else
    bad "$mode passes while $program runs" "rc=$rc out=$out"
  fi

  mv "$path" "$path.kept" || exit 2
  run_mode "$mode"
  expect_not_checked "$mode without $program exits 2 instead of passing" "$program"

  printf 'BEGIN {\n' >"$path"
  run_mode "$mode"
  expect_not_checked "$mode with a syntax error in $program exits 2 instead of passing" "$program"
  mv "$path.kept" "$path" || exit 2
done <<'ROWS'
--check|changelog-versions-batch.awk
--check-order|changelog-versions-batch.awk
--check-preserved HEAD|changelog-rendered-lines.awk
ROWS

test_harness::report
