#!/usr/bin/env bash
# test-scope: lib/org-standards.sh lib/org-standards-checkout.sh lib/org-standards-test-helpers.sh
set -uo pipefail

# shellcheck source=org-standards-test-helpers.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/org-standards-test-helpers.sh"

export ORG_STANDARDS_CACHE="$TEST_TMPDIR/prune-cache"
LAYERS="$ORG_STANDARDS_CACHE/stranger/pruned"
sorted() { printf '%s\n' "$@" | sort | tr '\n' ' '; }
cached() {
  local d names=()
  for d in "$LAYERS"@*; do [[ ! -d "$d" ]] || names+=("${d##*@}"); done
  sorted ${names[@]+"${names[@]}"}
}
next_commit() {
  printf '%s\n' "$1" >"$TEST_TMPDIR/work/stranger/pruned/docs/standards/$1.md"
  push_main stranger/pruned "$1"
  head_of stranger/pruned
}

t=$(target prune 'pr_open_state: ready\n')
publish stranger/pruned "$HANDBOOK_INDEX"
C1=$(head_of stranger/pruned)
C2=$(next_commit two)
C3=$(next_commit three)
FAKE=$(printf '%040d' 7)

stamp=2000
for c in "$C1" "$C2" "$C3"; do
  pin stranger/pruned "$c"
  out=$(run subscriptions --root "$t" | cut -f1)
  touch -t "${stamp}01010000" "$LAYERS@$c"
  stamp=$((stamp + 1))
done
assert_eq "three pins in turn: the last pin is read" "stranger/pruned@$C3" "$out"
assert_eq "three pins in turn: the two newest checkouts stay and the oldest is pruned" \
  "$(sorted "$C2" "$C3")" "$(cached)"
assert_eq "a pruned checkout leaves no temporary directory behind" "" \
  "$(find "$ORG_STANDARDS_CACHE/stranger" -maxdepth 1 -name '.old.*')"

mkdir -p "$LAYERS@$FAKE/.git" "$LAYERS@not-a-sha" "$LAYERS/.git"
touch -t 200001010000 "$LAYERS@$C3"
touch -t 200101010000 "$LAYERS@$C2"
touch -t 200501010000 "$LAYERS@$FAKE"
out=$(run subscriptions --root "$t" | cut -f2)
assert_eq "the active checkout is never pruned, even when it is the oldest on disk" "$LAYERS@$C3" "$out"
assert_eq "the active checkout and the newest other stay; the rest is pruned" \
  "$(sorted "$C3" "$FAKE" not-a-sha)" "$(cached)"
assert_eq "an entry not named by a commit SHA is never pruned" "yes" "$([[ -d "$LAYERS@not-a-sha" ]] && echo yes)"
assert_eq "the org layer's clone beside the checkouts is never pruned" "yes" "$([[ -d "$LAYERS/.git" ]] && echo yes)"
assert_eq "reading the active checkout marks it the newest" "yes" "$([[ "$LAYERS@$C3" -nt "$LAYERS@$FAKE" ]] && echo yes)"

touch "$LAYERS@$FAKE"
pin stranger/pruned "$C2"
run subscriptions --root "$t" >/dev/null
assert_eq "a checkout used within the last day is never pruned, even past the two newest" \
  "$(sorted "$C2" "$C3" "$FAKE" not-a-sha)" "$(cached)"
touch -t 200901010000 "$LAYERS@$C2"
touch -t 200801010000 "$LAYERS@$FAKE"
pin stranger/pruned "$C3"
run subscriptions --root "$t" >/dev/null
assert_eq "once that day has passed, the extra checkout is pruned" "$(sorted "$C3" "$C2" not-a-sha)" "$(cached)"

rm -rf "${LAYERS:?}@$C3"
pin stranger/pruned "$C2"
changed=$(bash "$SCRIPT" subscriptions --root "$t" 2>&1)
assert_eq "a ref change whose earlier checkout was pruned reads the new pin" "1" "$(grep -c "^stranger/pruned@$C2	" <<<"$changed")"
assert_eq "a ref change whose earlier checkout was pruned says so instead of diffing" "1" \
  "$(grep -c "stranger/pruned moved from ${C3:0:12} to ${C2:0:12}; its earlier checkout was pruned, so no index diff or drift report" <<<"$changed")"
assert_eq "a pruned earlier checkout reports no index drift" "0" "$(grep -c 'index drift' <<<"$changed")"

finish
