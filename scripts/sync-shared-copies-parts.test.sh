#!/usr/bin/env bash
# test-scope: scripts/sync-shared-copies.sh scripts/shared-copy-parts.txt lib/prerequisites.mjs lib/prerequisites-manifest.mjs lib/setup-apply.mjs lib/setup-apply-repo.mjs lib/setup-apply-schema.mjs lib/yaml-subset.mjs docs/contracts/ecosystem-resolution/generic-resolution.md docs/contracts/ecosystem-resolution/ecosystem-org-record.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh"

root=""
parts="scripts/shared-copy-parts.txt"

run() { (cd "$root" && bash scripts/sync-shared-copies.sh "$@" 2>&1); }

expect() {
  if [[ "$3" -eq "$2" ]]; then pass "$1"; else bad "$1" "want exit $2, got $3: $4"; fi
}

fixture() {
  fixture_tree::build root --sut sync-shared-copies.sh --label shared-copy-parts || exit 2
  mkdir -p "$root/lib" "$root/docs" "$root/plugins/alpha" "$root/plugins/beta"
  printf 'export { esc } from "./esc-rules.mjs";\n' >"$root/lib/esc.mjs"
  printf 'export const esc = (s) => String(s);\n' >"$root/lib/esc-rules.mjs"
  printf 'lib/esc.mjs plugins/alpha/lib/esc.mjs\nlib/esc.mjs plugins/beta/hooks/esc.mjs\n' >"$root/scripts/shared-copies.txt"
  printf 'lib/esc.mjs lib/esc-rules.mjs\n' >"$root/$parts"
}

fixture
out="$(run)"
expect "regen exits 0" 0 $? "$out"
for copy in plugins/alpha/lib/esc-rules.mjs plugins/beta/hooks/esc-rules.mjs; do
  if grep -q '^// GENERATED from lib/esc-rules.mjs by ' "$root/$copy"; then
    pass "regen writes $copy beside its entry copy"
  else
    bad "regen writes $copy beside its entry copy" "$out"
  fi
done
LAST_OUTPUT="$(run --print-manifest)"
assert_output_contains "--print-manifest lists the copies of a part" $'src\tlib/esc-rules.mjs\ncopy\tplugins/alpha/lib/esc-rules.mjs\ncopy\tplugins/beta/hooks/esc-rules.mjs'

rm "$root/plugins/beta/hooks/esc-rules.mjs"
LAST_OUTPUT="$(run --check)"
expect "--check fails when a carrier lacks a part" 1 $? "$LAST_OUTPUT"
assert_output_contains "--check names the missing part" "DRIFT: plugins/beta/hooks/esc-rules.mjs"

printf 'lib/esc.mjs docs/esc-rules.mjs\n' >"$root/$parts"
LAST_OUTPUT="$(run --check)"
expect "a part outside the canonical's folder is rejected" 2 $? "$LAST_OUTPUT"
assert_output_contains "the rejection says where the part goes" "Move the part beside lib/esc.mjs."

printf 'lib/none.mjs lib/esc-rules.mjs\n' >"$root/$parts"
LAST_OUTPUT="$(run --check)"
expect "parts of a canonical with no copy are rejected" 2 $? "$LAST_OUTPUT"
assert_output_contains "the rejection says to delete the rows" "Delete its rows."

printf 'lib/esc.mjs lib/gone.mjs\n' >"$root/$parts"
LAST_OUTPUT="$(run --check)"
expect "a part that does not exist is rejected" 2 $? "$LAST_OUTPUT"
assert_output_contains "the rejection names the parts list and the missing part" "error: $parts: part lib/gone.mjs does not exist."

printf 'lib/esc.mjs lib/esc-rules.mjs\nlib/esc.mjs lib/esc-rules.mjs\n' >"$root/$parts"
LAST_OUTPUT="$(run --check)"
expect "a part with two rows is rejected" 2 $? "$LAST_OUTPUT"
assert_output_contains "the rejection names the parts list and the repeated part" "error: $parts: part lib/esc-rules.mjs has two rows."

printf 'export const deep = 1;\n' >"$root/lib/esc-deep.mjs"
printf 'lib/esc.mjs lib/esc-rules.mjs\nlib/esc-rules.mjs lib/esc-deep.mjs\n' >"$root/$parts"
LAST_OUTPUT="$(run --check)"
expect "a part of a part is rejected" 2 $? "$LAST_OUTPUT"
assert_output_contains "the rejection says which canonical takes the part" "List them as parts of lib/esc.mjs."
printf 'lib/esc.mjs lib/esc-rules.mjs\nlib/esc.mjs lib/esc-deep.mjs\n' >"$root/$parts"
out="$(run)"
expect "listing the part under the canonical clears the rejection" 0 $? "$out"

fixture_tree::build root --sut sync-shared-copies.sh --label shared-copy-parts-live || exit 2
mkdir -p "$root/lib" "$root/plugins/fresh"
cp "$SELF_DIR/shared-copy-parts.txt" "$root/$parts"
cp "$SELF_DIR/../lib/yaml-subset.mjs" "$root/lib/"
printf 'lib/yaml-subset.mjs plugins/fresh/lib/yaml-subset.mjs\n' >"$root/scripts/shared-copies.txt"
entries=()
while read -r entry part; do
  [[ "$entry" != \#* ]] || continue
  mkdir -p "$root/${entry%/*}"
  cp "$SELF_DIR/../$part" "$root/$part"
  [[ ! -e "$root/$entry" ]] || continue
  cp "$SELF_DIR/../$entry" "$root/$entry"
  printf '%s plugins/fresh/%s\n' "$entry" "$entry" >>"$root/scripts/shared-copies.txt"
  [[ "$entry" != *.mjs ]] || entries+=("$entry")
done <"$SELF_DIR/shared-copy-parts.txt"
out="$(run)"
expect "a fresh plugin registers only the entry modules" 0 $? "$out"
for entry in "${entries[@]}"; do
  out="$(cd "$root/plugins/fresh" && node --input-type=module -e "await import('./$entry')" 2>&1)"
  expect "the fresh copy of $entry loads with its parts" 0 $? "$out"
done

test_harness::report
