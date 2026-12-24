#!/usr/bin/env bash
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/scripts/check-stale-base-overlap.sh"

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$ROOT/scripts/lib/fixture-tree.sh"

scratch=""
fixture_tree::build scratch --label stale-base-overlap

make_repo() {
  local dir="$1"
  mkdir -p "$dir"
  git_init_test_repo "$dir"
  git -C "$dir" symbolic-ref HEAD refs/heads/main
  printf 'a\n' >"$dir/shared.txt"
  printf 'x\n' >"$dir/only-main.txt"
  git -C "$dir" add -A
  git -C "$dir" commit -qm 'initial'
}

start_repo() {
  make_repo "$scratch/$1"
  cd "$scratch/$1" || exit 1
}

commit_all() { git add -A && git commit -qm "$1"; }

commit_on() {
  local branch="$1" message="$2" text="$3"
  shift 3
  git checkout -q "$branch" 2>/dev/null || git checkout -qb "$branch"
  printf '%s\n' "$text" | tee "$@" >/dev/null
  commit_all "$message"
}

check_main() { test_harness::expect_run "$@" -- bash "$SCRIPT" --check main; }

out="$(bash "$SCRIPT" 2>&1)" && rc=0 || rc=$?
if [[ $rc -eq 2 && "$out" == *"usage:"* ]]; then
  ok "bare invocation exits 2 with usage"
else
  fail "bare invocation: rc=$rc out='$out'"
fi

start_repo fresh
commit_on feature 'feature' 'b' feature-only.txt
check_main 0 "fresh base exits 0" "up to date"

start_repo overlap
commit_on feature 'feature edits shared' 'feature-edit' shared.txt
commit_on main 'main also edits shared' 'main-edit' shared.txt
git checkout -q feature
check_main 1 "overlapping behind-base fails" "STALE BASE" "shared.txt"
assert_output_contains "the refresh hint names the base ref as given, with no origin/ prefix added" "integrate main (merge"

start_repo disjoint
commit_on feature 'feature file' 'feature' feature-only.txt
commit_on main 'main file' 'main' main-later.txt
git checkout -q feature
check_main 0 "disjoint behind-base exits 0" "no overlapping paths"

start_repo collation
mkdir -p docs
printf 'z\n' >docs/z.md
commit_all 'add docs'
commit_on feature 'feature edits docs' 'feature' docs/z.md
git checkout -q main
printf 'main\n' >docs/z.md
printf 'R\n' >README.md
commit_all 'main edits docs and adds README'
git checkout -q feature
out="$(LC_ALL=en_US.UTF-8 bash "$SCRIPT" --check main 2>&1)" && rc=0 || rc=$?
if [[ $rc -ne 1 || "$out" != *"docs/z.md"* || "$out" == *"not in sorted order"* ]]; then
  fail "locale collation overlap: rc=$rc out='$out'"
elif [[ "$(printf 'R\nd\n' | LC_ALL=en_US.UTF-8 sort 2>/dev/null)" == $'d\nR' ]]; then
  ok "an overlap is found when an uppercase path sorts differently in the caller's locale"
else
  ok "SKIP an uppercase path in the caller's locale (sort puts en_US.UTF-8 in byte order here)"
fi

start_repo rename
commit_on feature 'feature edits shared' 'feature-edit' shared.txt
git checkout -q main
git mv shared.txt renamed.txt
git commit -qm 'main renames shared'
git checkout -q feature
check_main 1 "a rename on the base overlaps an edit to the pre-rename path" "shared.txt"

start_repo generated
mkdir -p docs
printf 'c\n' >docs/catalog.md
printf 's\n' >docs/skill-cheat-sheet.md
commit_all 'add generated docs'
commit_on feature 'feature regenerates docs' 'feature' docs/catalog.md docs/skill-cheat-sheet.md
commit_on main 'main regenerates docs' 'main' docs/catalog.md docs/skill-cheat-sheet.md
git checkout -q feature
check_main 0 "generated docs changed on both sides do not count as overlap" "no overlapping paths"
commit_on main 'main edits shared' 'main-edit' shared.txt
commit_on feature 'feature edits shared' 'feature-edit' shared.txt
out="$(bash "$SCRIPT" --check main 2>&1)" && rc=0 || rc=$?
if [[ $rc -eq 1 && "$out" == *"shared.txt"* && "$out" != *"catalog.md"* ]]; then
  ok "a real overlap beside generated docs still fails, listing only the real path"
else
  fail "generated docs plus real overlap: rc=$rc out='$out'"
fi

start_repo release-notes
mkdir -p plugins/p .changes/p
printf '# Changelog\n' >plugins/p/CHANGELOG.md
printf 'f\n' >.changes/p/one.md
commit_all 'add release notes'
git checkout -qb feature
printf 'feature\n' | tee -a plugins/p/CHANGELOG.md >>.changes/p/one.md
commit_all 'feature edits release notes'
git checkout -q main
printf 'main\n' | tee -a plugins/p/CHANGELOG.md >>.changes/p/one.md
commit_all 'main edits release notes'
git checkout -q feature
check_main 0 "an overlap of only a CHANGELOG.md and a .changes/ fragment warns and exits 0" "WARNING" "plugins/p/CHANGELOG.md" ".changes/p/one.md"
printf 'feature-edit\n' >shared.txt
commit_all 'feature edits shared'
commit_on main 'main edits shared' 'main-edit' shared.txt
git checkout -q feature
check_main 1 "a non-changelog overlap beside release notes still fails" "STALE BASE" "shared.txt"

out="$(bash "$SCRIPT" --warn main 2>&1)" && rc=0 || rc=$?
if [[ $rc -eq 0 && "$out" == *"::warning"*"shared.txt"* && "$out" == *"::warning"*"plugins/p/CHANGELOG.md"* ]]; then
  ok "--warn turns a non-changelog overlap into a ::warning listing the paths and exits 0"
else
  fail "--warn overlap: rc=$rc out='$out'"
fi
out="$(bash "$SCRIPT" --warn 2>&1)" && rc=0 || rc=$?
if [[ $rc -eq 2 && "$out" == *"usage:"* ]]; then
  ok "--warn without a base ref exits 2 with usage"
else
  fail "--warn without a ref: rc=$rc out='$out'"
fi
out="$(bash "$SCRIPT" --warn does-not-exist 2>&1)" && rc=0 || rc=$?
if [[ $rc -eq 2 && "$out" == *"not resolvable"* ]]; then
  ok "--warn with a missing base ref still exits 2"
else
  fail "--warn missing base ref: rc=$rc out='$out'"
fi

start_repo badref
out="$(bash "$SCRIPT" --check does-not-exist 2>&1)" && rc=0 || rc=$?
if [[ $rc -eq 2 && "$out" == *"not resolvable"* ]]; then
  ok "missing base ref exits 2"
else
  fail "missing base ref: rc=$rc out='$out'"
fi

test_harness::report
