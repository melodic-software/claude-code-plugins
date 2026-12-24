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

out="$(bash "$SCRIPT" 2>&1)" && rc=0 || rc=$?
if [[ $rc -eq 2 && "$out" == *"usage:"* ]]; then
  ok "bare invocation exits 2 with usage"
else
  fail "bare invocation: rc=$rc out='$out'"
fi

repo="$scratch/fresh"
make_repo "$repo"
cd "$repo" || exit 1
git checkout -qb feature
printf 'b\n' >feature-only.txt
git add -A && git commit -qm 'feature'
out="$(bash "$SCRIPT" --check main 2>&1)" && rc=0 || rc=$?
if [[ $rc -eq 0 && "$out" == *"up to date"* ]]; then
  ok "fresh base exits 0"
else
  fail "fresh base: rc=$rc out='$out'"
fi

repo="$scratch/overlap"
make_repo "$repo"
cd "$repo" || exit 1
git checkout -qb feature
printf 'feature-edit\n' >shared.txt
git add -A && git commit -qm 'feature edits shared'
git checkout -q main
printf 'main-edit\n' >shared.txt
git add -A && git commit -qm 'main also edits shared'
git checkout -q feature
out="$(bash "$SCRIPT" --check main 2>&1)" && rc=0 || rc=$?
if [[ $rc -eq 1 && "$out" == *"STALE BASE"* && "$out" == *"shared.txt"* ]]; then
  ok "overlapping behind-base fails"
else
  fail "overlapping behind-base: rc=$rc out='$out'"
fi
if [[ "$out" == *"integrate main (merge"* ]]; then
  ok "the refresh hint names the base ref as given, with no origin/ prefix added"
else
  fail "refresh hint ref: out='$out'"
fi

repo="$scratch/disjoint"
make_repo "$repo"
cd "$repo" || exit 1
git checkout -qb feature
printf 'feature\n' >feature-only.txt
git add -A && git commit -qm 'feature file'
git checkout -q main
printf 'main\n' >main-later.txt
git add -A && git commit -qm 'main file'
git checkout -q feature
out="$(bash "$SCRIPT" --check main 2>&1)" && rc=0 || rc=$?
if [[ $rc -eq 0 && "$out" == *"no overlapping paths"* ]]; then
  ok "disjoint behind-base exits 0"
else
  fail "disjoint behind-base: rc=$rc out='$out'"
fi

repo="$scratch/collation"
make_repo "$repo"
cd "$repo" || exit 1
mkdir -p docs
printf 'z\n' >docs/z.md
git add -A && git commit -qm 'add docs'
git checkout -qb feature
printf 'feature\n' >docs/z.md
git add -A && git commit -qm 'feature edits docs'
git checkout -q main
printf 'main\n' >docs/z.md
printf 'R\n' >README.md
git add -A && git commit -qm 'main edits docs and adds README'
git checkout -q feature
out="$(LC_ALL=en_US.UTF-8 bash "$SCRIPT" --check main 2>&1)" && rc=0 || rc=$?
if [[ $rc -ne 1 || "$out" != *"docs/z.md"* || "$out" == *"not in sorted order"* ]]; then
  fail "locale collation overlap: rc=$rc out='$out'"
elif [[ "$(printf 'R\nd\n' | LC_ALL=en_US.UTF-8 sort 2>/dev/null)" == $'d\nR' ]]; then
  ok "an overlap is found when an uppercase path sorts differently in the caller's locale"
else
  ok "SKIP an uppercase path in the caller's locale (sort puts en_US.UTF-8 in byte order here)"
fi

repo="$scratch/rename"
make_repo "$repo"
cd "$repo" || exit 1
git checkout -qb feature
printf 'feature-edit\n' >shared.txt
git add -A && git commit -qm 'feature edits shared'
git checkout -q main
git mv shared.txt renamed.txt
git commit -qm 'main renames shared'
git checkout -q feature
out="$(bash "$SCRIPT" --check main 2>&1)" && rc=0 || rc=$?
if [[ $rc -eq 1 && "$out" == *"shared.txt"* ]]; then
  ok "a rename on the base overlaps an edit to the pre-rename path"
else
  fail "rename overlap: rc=$rc out='$out'"
fi

repo="$scratch/generated"
make_repo "$repo"
cd "$repo" || exit 1
mkdir -p docs
printf 'c\n' >docs/catalog.md
printf 's\n' >docs/skill-cheat-sheet.md
git add -A && git commit -qm 'add generated docs'
git checkout -qb feature
printf 'feature\n' | tee docs/catalog.md >docs/skill-cheat-sheet.md
git add -A && git commit -qm 'feature regenerates docs'
git checkout -q main
printf 'main\n' | tee docs/catalog.md >docs/skill-cheat-sheet.md
git add -A && git commit -qm 'main regenerates docs'
git checkout -q feature
out="$(bash "$SCRIPT" --check main 2>&1)" && rc=0 || rc=$?
if [[ $rc -eq 0 && "$out" == *"no overlapping paths"* ]]; then
  ok "generated docs changed on both sides do not count as overlap"
else
  fail "generated docs overlap: rc=$rc out='$out'"
fi
git checkout -q main
printf 'main-edit\n' >shared.txt
git add -A && git commit -qm 'main edits shared'
git checkout -q feature
printf 'feature-edit\n' >shared.txt
git add -A && git commit -qm 'feature edits shared'
out="$(bash "$SCRIPT" --check main 2>&1)" && rc=0 || rc=$?
if [[ $rc -eq 1 && "$out" == *"shared.txt"* && "$out" != *"catalog.md"* ]]; then
  ok "a real overlap beside generated docs still fails, listing only the real path"
else
  fail "generated docs plus real overlap: rc=$rc out='$out'"
fi

repo="$scratch/release-notes"
make_repo "$repo"
cd "$repo" || exit 1
mkdir -p plugins/p .changes/p
printf '# Changelog\n' >plugins/p/CHANGELOG.md
printf 'f\n' >.changes/p/one.md
git add -A && git commit -qm 'add release notes'
git checkout -qb feature
printf 'feature\n' | tee -a plugins/p/CHANGELOG.md >>.changes/p/one.md
git add -A && git commit -qm 'feature edits release notes'
git checkout -q main
printf 'main\n' | tee -a plugins/p/CHANGELOG.md >>.changes/p/one.md
git add -A && git commit -qm 'main edits release notes'
git checkout -q feature
out="$(bash "$SCRIPT" --check main 2>&1)" && rc=0 || rc=$?
if [[ $rc -eq 0 && "$out" == *"WARNING"* && "$out" == *"plugins/p/CHANGELOG.md"* && "$out" == *".changes/p/one.md"* ]]; then
  ok "an overlap of only a CHANGELOG.md and a .changes/ fragment warns and exits 0"
else
  fail "release-notes-only overlap: rc=$rc out='$out'"
fi
printf 'feature-edit\n' >shared.txt
git add -A && git commit -qm 'feature edits shared'
git checkout -q main
printf 'main-edit\n' >shared.txt
git add -A && git commit -qm 'main edits shared'
git checkout -q feature
out="$(bash "$SCRIPT" --check main 2>&1)" && rc=0 || rc=$?
if [[ $rc -eq 1 && "$out" == *"STALE BASE"* && "$out" == *"shared.txt"* ]]; then
  ok "a non-changelog overlap beside release notes still fails"
else
  fail "release notes plus real overlap: rc=$rc out='$out'"
fi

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

repo="$scratch/badref"
make_repo "$repo"
cd "$repo" || exit 1
out="$(bash "$SCRIPT" --check does-not-exist 2>&1)" && rc=0 || rc=$?
if [[ $rc -eq 2 && "$out" == *"not resolvable"* ]]; then
  ok "missing base ref exits 2"
else
  fail "missing base ref: rc=$rc out='$out'"
fi

test_harness::report
