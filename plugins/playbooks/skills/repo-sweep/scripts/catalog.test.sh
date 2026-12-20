#!/usr/bin/env bash
# test-scope: plugins/playbooks/skills/repo-sweep/catalogs/*.md
set -uo pipefail

SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/catalog.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

_sd="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/playbooks/lib/test-helpers.sh
source "${_sd%/*/*/*}/lib/test-helpers.sh"
unset _sd

cat_file="$TMP/good.md"
printf '%s\n' \
  '# Playbook: fixture' \
  '' \
  '## Phase 1: code' \
  '' \
  '### dead-code' \
  '' \
  '- skill: code-tidying:audit-dead-code' \
  '- args: .' \
  '- applies-when: repo has source code' \
  '- checked: true' \
  '- issue: #4503' \
  '' \
  '#### Override' \
  '' \
  'Stay on the current branch.' \
  '- skill: not-a-key:ignored' \
  '' \
  '#### Notes' \
  '' \
  'Resolve or delete only.' \
  '' \
  '## Phase 2: prose' \
  '' \
  '### residue-dissolve' \
  '' \
  '- skill: code-tidying:remove-comments' \
  '- args:' \
  '- applies-when: always' \
  '- checked: false' \
  >"$cat_file"

T=$'\t'
expected="dead-code${T}Phase 1: code${T}code-tidying:audit-dead-code${T}.${T}true${T}#4503${T}repo has source code${T}
residue-dissolve${T}Phase 2: prose${T}code-tidying:remove-comments${T}${T}false${T}${T}always${T}"
assert_eq "TSV rows in file order; override text never parsed as a key" "$expected" "$(bash "$SCRIPT" "$cat_file")"
assert_eq "every row keeps 8 columns, empty fields included" "8
8" "$(bash "$SCRIPT" "$cat_file" | awk -F'\t' '{print NF}')"

assert_eq "--override prints the block, blank edges trimmed" "Stay on the current branch.
- skill: not-a-key:ignored" "$(bash "$SCRIPT" --override dead-code "$cat_file")"
assert_eq "--notes prints the notes block" "Resolve or delete only." "$(bash "$SCRIPT" "$cat_file" --notes dead-code)"
out=$(bash "$SCRIPT" --override residue-dissolve "$cat_file")
assert_eq "entry without an override: exit 0" "0" "$?"
assert_eq "entry without an override: empty output" "" "$out"
out=$(bash "$SCRIPT" --override no-such-id "$cat_file" 2>/dev/null)
assert_eq "unknown id: exit 1" "1" "$?"
assert_eq "unknown id: no stdout" "" "$out"

crlf="$TMP/crlf.md"
awk '{ printf "%s\r\n", $0 }' "$cat_file" >"$crlf"
assert_eq "CRLF catalog parses the same" "$expected" "$(bash "$SCRIPT" "$crlf")"

prime="$TMP/prime.md"
printf '%s\n' \
  '### quiet' '- skill: p:quiet' '- prime: false' '- checked: true' \
  '### loud' '- skill: p:loud' '- prime: true' '- checked: true' \
  '### plain' '- skill: p:plain' '- checked: true' \
  >"$prime"
assert_eq "prime: false lands in column 8 as exactly false" "false" "$(bash "$SCRIPT" "$prime" | awk -F'\t' '$1 == "quiet" {print $8}')"
assert_eq "prime with another value is not false" "true" "$(bash "$SCRIPT" "$prime" | awk -F'\t' '$1 == "loud" {print $8}')"
assert_eq "no prime key leaves column 8 empty" "" "$(bash "$SCRIPT" "$prime" | awk -F'\t' '$1 == "plain" {print $8}')"
assert_eq "prime fixture keeps 8 columns" "8
8
8" "$(bash "$SCRIPT" "$prime" | awk -F'\t' '{print NF}')"

fleet="$TMP/fleet.md"
printf '%s\n' \
  '## Phase 1: audit' \
  '### ro-one' '- skill: p:audit-one' '- checked: true' '- fleet-audit: true' \
  '### rw-step' '- skill: p:edit-one' '- checked: true' \
  '### ro-two' '- skill: p:audit-two' '- checked: false' '- fleet-audit: true' \
  >"$fleet"
assert_eq "--fleet-audit keeps only entries with fleet-audit: true" "ro-one
ro-two" "$(bash "$SCRIPT" --fleet-audit "$fleet" | awk -F'\t' '{print $1}')"
assert_eq "--fleet-audit preserves 8 columns" "8
8" "$(bash "$SCRIPT" --fleet-audit "$fleet" | awk -F'\t' '{print NF}')"
bash "$SCRIPT" --fleet-audit --override ro-one "$fleet" >/dev/null 2>&1
assert_eq "--fleet-audit with --override exits 2" "2" "$?"

shipped_hygiene="$(dirname "$SCRIPT")/../catalogs/hygiene.md"
assert_eq "hygiene catalog --fleet-audit selects the 6 docs-hygiene audit steps" \
  "derivability
audit-noise
extract-ssot
progressive-disclosure
encapsulation
compress" \
  "$(bash "$SCRIPT" --fleet-audit "$shipped_hygiene" | awk -F'\t' '{print $1}')"

bad_run() {
  local out err rc
  out=$(bash "$SCRIPT" "$2" 2>"$TMP/err")
  rc=$?
  err=$(cat "$TMP/err")
  assert_eq "$1: non-zero exit" "1" "$rc"
  assert_eq "$1: no stdout" "" "$out"
  case "$err" in *"$3"*) pass "$1: stderr names the problem" ;; *) fail "$1: stderr" "*$3*" "$err" ;; esac
}

printf '%s\n' '## Phase 1: x' '### a' '- skill: p:s' '### b' '- skill: p:t' '### a' '- skill: p:u' >"$TMP/dup.md"
bad_run "duplicate id" "$TMP/dup.md" "duplicate id: a"

printf '%s\n' '### a' '- skill: p:s' '### b' '- args: .' '#### Override' '- skill: p:hidden' >"$TMP/noskill.md"
bad_run "entry with no skill line" "$TMP/noskill.md" "b has no skill"

printf '%s\n' '### a' '- skill:' '- args: .' >"$TMP/emptyskill.md"
bad_run "entry with an empty skill value" "$TMP/emptyskill.md" "a has no skill"

bash "$SCRIPT" >/dev/null 2>&1
assert_eq "no catalog argument: usage exit 2" "2" "$?"

for shipped in "$(dirname "$SCRIPT")"/../catalogs/*.md; do
  name=$(basename "$shipped")
  rows=$(bash "$SCRIPT" "$shipped")
  assert_eq "$name parses" "0" "$?"
  while IFS=' ' read -r id issue; do
    [[ -n $issue ]] || continue
    override=$(bash "$SCRIPT" --override "$id" "$shipped")
    if [[ $override == *"${issue#\#}"* ]]; then pass "$name $id override names $issue"; else fail "$name $id override names $issue" "$issue" "$override"; fi
  done < <(awk -F'\t' '{print $1, $6}' <<<"$rows")
done

if ((FAILED)); then
  printf '%d FAILED\n' "$FAILED" >&2
  exit 1
fi
printf 'catalog.test.sh: all passed\n'
