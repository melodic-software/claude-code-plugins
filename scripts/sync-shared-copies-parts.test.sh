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

fixture
printf 'awk -f lib/scan-new-rows.awk\n' >"$root/lib/scan.sh"
printf '{ print }\n' >"$root/lib/scan-new-rows.awk"
printf 'lib/scan.sh plugins/alpha/lib/scan.sh\n' >>"$root/scripts/shared-copies.txt"
LAST_OUTPUT="$(run --check)"
expect "a program that a copied shell script reads and no list registers is rejected" 2 $? "$LAST_OUTPUT"
assert_output_contains "the rejection gives the row to add" "add the row 'lib/scan.sh lib/scan-new-rows.awk' to $parts"
printf 'lib/scan.sh lib/scan-new-rows.awk\n' >>"$root/$parts"
out="$(run && run --check)"
expect "adding that row and running the sync clears the rejection" 0 $? "$out"
if [[ -f "$root/plugins/alpha/lib/scan-new-rows.awk" ]]; then
  pass "the program lands beside the script's copy"
else
  bad "the program lands beside the script's copy" "$out"
fi

fixture
printf 'awk -f lib/rows.awk\n' >"$root/lib/scan.sh"
printf '{ print }\n' >"$root/lib/rows.awk"
printf '%s\n' 'lib/scan.sh plugins/alpha/lib/scan.sh' 'lib/scan.sh plugins/beta/hooks/scan.sh' \
  'lib/rows.awk plugins/alpha/lib/rows.awk' >>"$root/scripts/shared-copies.txt"
LAST_OUTPUT="$(run --check)"
expect "a plugin that carries the script but not its separately registered program is rejected" 2 $? "$LAST_OUTPUT"
assert_output_contains "the rejection gives the row to add for that plugin" "add the row 'lib/rows.awk plugins/beta/hooks/rows.awk' to scripts/shared-copies.txt"
printf 'lib/rows.awk plugins/beta/hooks/rows.awk\n' >>"$root/scripts/shared-copies.txt"
out="$(run && run --check)"
expect "registering the program for that plugin clears the rejection" 0 $? "$out"

fixture_tree::build root --sut sync-shared-copies.sh --label shared-copy-parts-live || exit 2
mkdir -p "$root/lib" "$root/plugins/fresh"
grep -v '\.sh ' "$SELF_DIR/shared-copy-parts.txt" >"$root/$parts"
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
done <"$root/$parts"
out="$(run)"
expect "a fresh plugin registers only the entry modules" 0 $? "$out"
for entry in "${entries[@]}"; do
  out="$(cd "$root/plugins/fresh" && node --input-type=module -e "await import('./$entry')" 2>&1)"
  expect "the fresh copy of $entry loads with its parts" 0 $? "$out"
done

test_harness::report
