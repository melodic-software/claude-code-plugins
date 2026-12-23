#!/usr/bin/env bash
# test-scope: scripts/check-git-hook-time-budget.sh scripts/check-git-hook-time-budget-test-fixtures.sh
set -uo pipefail
unset GITHUB_ACTIONS

# shellcheck source=check-git-hook-time-budget-test-fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/check-git-hook-time-budget-test-fixtures.sh" || exit 2

# shellcheck disable=SC2016
WHOLE_TREE='git ls-files | while read -r f; do git hash-object "$f" >/dev/null; done'
r="$TMP/small"
make_root "$r" ':' "$WHOLE_TREE"
small="$(bash "$SCRIPT" --sizes 120 --root "$r" --force --runs 1 --budget-ms $((300 * x)) 2>&1)"
small_rc=$?
r="$TMP/big"
make_root "$r" ':' "$WHOLE_TREE"
mkdir -p "$r/plugins/bulk"
for i in $(seq 1 1500); do printf 'file %d\n' "$i" >"$r/plugins/bulk/f$i.txt"; done
g "$r" add -A
g "$r" commit -q -m "a bigger repository"
big="$(bash "$SCRIPT" --sizes 120 --root "$r" --force --runs 1 --budget-ms $((300 * x)) 2>&1)"
big_rc=$?
ref_small="$(sed -n 's/^reference workload: \([0-9]*\) ms.*/\1/p' <<<"$small")"
ref_big="$(sed -n 's/^reference workload: \([0-9]*\) ms.*/\1/p' <<<"$big")"
if [[ $small_rc -eq 0 && $big_rc -eq 1 && "$big" == *"FAIL: pre-push took"* ]]; then
  ok "a whole-tree pre-push entry passes on a small repository and fails on one with 1500 more files"
else
  fail "expected small to pass and big to fail (small rc $small_rc, big rc $big_rc): $small // $big"
fi
if [[ -n "$ref_small" && -n "$ref_big" ]] && ((ref_big * 2 > ref_small && ref_small * 2 > ref_big)); then
  ok "the reference stays flat as the repository grows (${ref_small} ms, then ${ref_big} ms)"
else
  fail "the reference should not grow with the repository: ${ref_small:-none} ms, then ${ref_big:-none} ms"
fi

test_harness::report
