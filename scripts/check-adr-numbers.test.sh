#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT_SRC="$SCRIPT_DIR/check-adr-numbers.sh"

# shellcheck source=lib/test-harness.sh
. "$SCRIPT_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SCRIPT_DIR/lib/fixture-tree.sh"

mk_tree() {
  local dir
  fixture_tree::build "$1" --sut "$SUT_SRC" --label adr-numbers || return 1
  dir="${!1}"
  mkdir -p "$dir/docs/adr"
  printf 'seed\n' >"$dir/docs/adr/0001-first.md"
  printf 'seed\n' >"$dir/docs/adr/0002-second.md"
  printf 'seed\n' >"$dir/docs/adr/0003-old-a.md"
  printf 'seed\n' >"$dir/docs/adr/0003-old-b.md"
  printf 'seed\n' >"$dir/docs/adr/README.md"
  printf '# known pair\n0003-old-a.md\n0003-old-b.md  # inline comment\n' >"$dir/scripts/adr-numbers-baseline.txt"
}

run_case() { test_harness::check_case mk_tree check-adr-numbers.sh "$@"; }

run_case "clean tree with a baselined pair passes" 0 ":" "reused numbers not checked: git history is shallow or missing"

run_case "a fresh duplicate fails and names both files" 1 \
  "printf 'seed\n' >docs/adr/0002-second-again.md" \
  "0002: docs/adr/0002-second-again.md, docs/adr/0002-second.md" "highest number ever used plus one"

run_case "a third record on a baselined number fails" 1 \
  "printf 'seed\n' >docs/adr/0003-old-c.md" \
  "0003: docs/adr/0003-old-a.md, docs/adr/0003-old-b.md, docs/adr/0003-old-c.md"

run_case "a baseline entry that no longer collides fails as stale" 1 \
  "rm docs/adr/0003-old-b.md" \
  "0003-old-a.md, whose number no longer collides" "0003-old-b.md, which does not exist"

run_case "a baseline entry naming a missing file fails as stale" 1 \
  "printf '0009-gone.md\n' >>scripts/adr-numbers-baseline.txt" \
  "docs/adr/0009-gone.md, which does not exist"

run_case "no docs/adr directory passes" 0 \
  "rm -r docs/adr && : >scripts/adr-numbers-baseline.txt"

run_case "a malformed baseline entry is an environment error" 2 \
  "printf 'not-an-adr\n' >>scripts/adr-numbers-baseline.txt" \
  "not-an-adr is not an ADR basename"

run_case "a missing baseline is an environment error" 2 \
  "rm scripts/adr-numbers-baseline.txt"

commit_all() { git add -A && git commit -qm "$1"; }

mk_history_tree() {
  local dir
  mk_tree "$1" || return 1
  dir="${!1}"
  git_init_test_repo "$dir" || return 1
  printf 'one\ntwo\nthree\nfour\nfive\n' >"$dir/docs/adr/0004-retired.md"
  (cd "$dir" && commit_all seed && git rm -q docs/adr/0004-retired.md && commit_all retire) || return 1
}

run_history_case() { test_harness::check_case mk_history_tree check-adr-numbers.sh "$@"; }

run_history_case "a retired number leaves a gap that passes" 0 ":" "no record takes a retired number"

run_history_case "a new record on a retired number fails" 1 \
  "printf 'seed\n' >docs/adr/0004-reuse.md && commit_all reuse" \
  "0004: docs/adr/0004-reuse.md takes the number of the deleted docs/adr/0004-retired.md"

run_history_case "an uncommitted record on a retired number fails" 1 \
  "printf 'seed\n' >docs/adr/0004-reuse.md" \
  "0004: docs/adr/0004-reuse.md takes the number"

run_history_case "a successor on its predecessor's number in one commit fails" 1 \
  "git rm -q docs/adr/0002-second.md && printf 'another decision\n' >docs/adr/0002-other.md && commit_all swap" \
  "0002: docs/adr/0002-other.md takes the number"

run_history_case "a number freed by renumbering stays used" 1 \
  "git mv docs/adr/0002-second.md docs/adr/0005-second.md && commit_all renumber && printf 'another decision\n' >docs/adr/0002-other.md && commit_all reuse" \
  "0002: docs/adr/0002-other.md takes the number"

run_history_case "a number whose record moved to the archive stays used" 1 \
  "mkdir docs/adr/archive && git mv docs/adr/0002-second.md docs/adr/archive/ && commit_all archive && printf 'another decision\n' >docs/adr/0002-other.md && commit_all reuse" \
  "0002: docs/adr/0002-other.md takes the number"

run_history_case "a renamed reuse still fails" 1 \
  "printf 'x\ny\nz\n' >docs/adr/0004-reuse.md && commit_all reuse && git mv docs/adr/0004-reuse.md docs/adr/0004-again.md && commit_all rename" \
  "0004: docs/adr/0004-again.md takes the number"

run_history_case "a branch record on a number main retired meanwhile fails after the merge" 1 \
  "git checkout -qb topic HEAD~1 && printf 'seed\n' >docs/adr/0004-reuse.md && commit_all reuse && git checkout -q - && git merge -q --no-ff -m merge topic" \
  "0004: docs/adr/0004-reuse.md takes the number"

run_history_case "a plain rename passes" 0 \
  "git mv docs/adr/0002-second.md docs/adr/0002-renamed.md && commit_all rename"

run_history_case "restoring a deleted record passes" 0 \
  "git revert --no-edit HEAD"

run_history_case "the survivor of a pruned baselined pair passes" 0 \
  "git rm -q docs/adr/0003-old-b.md && : >scripts/adr-numbers-baseline.txt && commit_all prune"

tree="" shallow=""
if mk_history_tree tree && printf 'seed\n' >"$tree/docs/adr/0004-reuse.md" && (cd "$tree" && commit_all reuse) &&
  shallow="$tree/shallow" && git clone -q --depth 1 "file://$tree" "$shallow" &&
  LAST_OUTPUT="$(bash "$shallow/scripts/check-adr-numbers.sh" --check 2>&1)"; then
  assert_output_contains "shallow history passes and says it was not checked" \
    "reused numbers not checked: git history is shallow or missing"
else
  fail "shallow history: expected a pass, got: ${LAST_OUTPUT:-no output}"
fi

tree=""
if mk_tree tree; then
  printf 'seed\n' >"$tree/docs/adr/0001-first-again.md"
  test_harness::assert_discover_quiet "$tree/scripts/check-adr-numbers.sh"
else
  fail "discover mode: fixture build failed"
fi

test_harness::assert_unknown_mode "$SUT_SRC"

test_harness::report
