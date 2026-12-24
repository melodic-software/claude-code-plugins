#!/usr/bin/env bash
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT="$SELF_DIR/check-gh-seam-coverage.sh"

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh"

P=plugins/p/scripts
BASELINE=scripts/gh-seam-coverage-baseline.txt
flagged_forms=(
  'n=$(gh pr view 7 --json number -q .number)'
  'while gh pr view 1 >/dev/null; do sleep 1; done'
  'until gh pr view 1 >/dev/null; do sleep 1; done'
  'if false; then :; elif gh api user; then :; fi'
  'GH_REPO=o/r gh pr view 1'
  'GH_REPO="o/r" gh pr view 1'
  "GH_REPO='o/r' gh pr view 1"
  'env GH_REPO=o/r gh pr view 1'
  'timeout 30 gh run list'
  'command gh api user'
  'time gh api user'
  'echo 1 | xargs gh pr view'
  'x=`gh api user`'
)
unflagged_forms=(
  'command -v gh >/dev/null'
  'echo "undo gh api user"'
  'echo "a `gh api -i` response"'
  'true && msg="the gh pr subcommand is not literal"'
  'BINS="claude gh dotnet"'
  "x=1 && y='a gh api call'"
  '# gh api is named in a comment only'
  'echo "run: gh repo set-default"'
)

mk_tree() {
  local dir i
  fixture_tree::build "$1" --sut "$SUT" --git --label gh-seam-coverage || return 1
  dir="${!1}"
  mkdir -p "$dir/$P/fixtures" "$dir/plugins/p/lib" "$dir/plugins/p/evals"
  for i in "${!flagged_forms[@]}"; do
    printf '#!/usr/bin/env bash\n%s\n' "${flagged_forms[$i]}" >"$dir/$P/flagged-$i.sh"
  done
  for i in "${!unflagged_forms[@]}"; do
    printf '#!/usr/bin/env bash\n%s\n' "${unflagged_forms[$i]}" >"$dir/$P/unflagged-$i.sh"
  done
  printf '#!/usr/bin/env bash\nsource "$(dirname "$0")/../lib/gh.sh"\ngh api user | jq .login\n' >"$dir/$P/seamed.sh"
  printf '#!/usr/bin/env bash\n# GENERATED from lib/gh.sh by scripts/sync-shared-copies.sh.\ngh api user\n' >"$dir/plugins/p/lib/gh.sh"
  touch "$dir/plugins/p/lib/"{gh-reads.sh,yaml-subset.awk,resolve-convention-home.sh}
  mkdir -p "$dir/$P/lib"
  # shellcheck disable=SC2016 # literal script text
  printf '. "${BASH_SOURCE[0]%%/*}/../../lib/gh.sh"\n' >"$dir/$P/lib/gh.sh"
  # shellcheck disable=SC2016 # literal script text
  printf '. "${BASH_SOURCE[0]%%/*}/gh.sh"\ngh api user\n' >"$dir/$P/lib/beside-seam.sh"
  for i in "$P/x.test.sh" "$P/fixtures/x.sh" plugins/p/evals/x.sh; do
    printf '#!/usr/bin/env bash\ngh api user\n' >"$dir/$i"
  done
}

run_case() { test_harness::check_case mk_tree check-gh-seam-coverage.sh "$@"; }

tree=""
if mk_tree tree; then
  err="$(bash "$tree/scripts/check-gh-seam-coverage.sh" --check 2>&1 >/dev/null)"
  rc=$?
  got="$(sed -n 's/: calls gh without sourcing .*//p' <<<"$err")"
  want="$(for i in "${!flagged_forms[@]}"; do printf '%s/flagged-%s.sh\n' "$P" "$i"; done | LC_ALL=C sort)"
  if [[ $rc -eq 1 && "$got" == "$want" ]]; then
    ok "every direct gh call form is named, and nothing else"
  else
    fail "direct gh call forms (rc=$rc): want [$want] got [$got]: $err"
  fi
  test_harness::assert_discover_quiet "$tree/scripts/check-gh-seam-coverage.sh"
else
  fail "direct gh call forms: fixture build failed"
fi

run_case "the seam, non-call mentions, generated copies, tests, evals and fixtures pass" 0 \
  "rm $P/flagged-*.sh" "every gh call goes through lib/gh.sh but 0 baselined"

run_case "a baselined direct call passes" 0 \
  "ls $P/flagged-*.sh >$BASELINE" "but ${#flagged_forms[@]} baselined script(s)"

run_case "a baseline entry routed through the seam is stale" 1 \
  "{ ls $P/flagged-*.sh; echo $P/seamed.sh; } >$BASELINE" "STALE BASELINE: " "'$P/seamed.sh'"

run_case "a baseline entry whose file is gone is stale" 1 \
  "{ ls $P/flagged-*.sh; echo $P/gone.sh; } >$BASELINE" "STALE BASELINE: " "'$P/gone.sh'"

run_case "a gh-reads.sh copy names each settings helper missing beside it" 1 \
  "rm $P/flagged-*.sh plugins/p/lib/yaml-subset.awk plugins/p/lib/resolve-convention-home.sh" \
  "plugins/p/lib/yaml-subset.awk: missing beside gh-reads.sh" \
  "plugins/p/lib/resolve-convention-home.sh: missing beside gh-reads.sh"

run_case "a gh-reads.sh copy with both settings helpers beside it passes" 0 \
  "rm $P/flagged-*.sh" \
  "every gh call goes through lib/gh.sh"

run_case "a lib/gh.sh copy without gh-reads.sh beside it is named" 1 \
  "rm $P/flagged-*.sh plugins/p/lib/gh-reads.sh" \
  "plugins/p/lib/gh-reads.sh: missing beside a copy of lib/gh.sh"

run_case "a script beside a gh.sh that does not reach lib/gh.sh is named" 1 \
  "rm $P/flagged-*.sh; echo ':' >$P/lib/gh.sh" \
  "$P/lib/beside-seam.sh: calls gh without sourcing"

run_case "a plugin-bundles.txt gh-reads.sh entry without registered helpers fails" 1 \
  "rm $P/flagged-*.sh plugins/p/lib/gh.sh plugins/p/lib/gh-reads.sh plugins/p/lib/yaml-subset.awk plugins/p/lib/resolve-convention-home.sh; printf 'lib/gh-reads.sh plugins/p/lib/gh-reads.sh\n' >scripts/plugin-bundles.txt" \
  "plugins/p/lib/yaml-subset.awk: missing beside gh-reads.sh" \
  "plugins/p/lib/resolve-convention-home.sh: missing beside gh-reads.sh"

run_case "a plugin-bundles.txt lib/gh.sh entry without registered gh-reads.sh fails" 1 \
  "rm $P/flagged-*.sh plugins/p/lib/gh.sh plugins/p/lib/gh-reads.sh; printf 'lib/gh.sh plugins/p/lib/gh.sh\n' >scripts/plugin-bundles.txt" \
  "plugins/p/lib/gh-reads.sh: missing beside a copy of lib/gh.sh"

run_case "a plugin-bundles.txt gh-reads.sh entry with both registered helpers passes" 0 \
  "rm $P/flagged-*.sh plugins/p/lib/gh.sh plugins/p/lib/gh-reads.sh plugins/p/lib/yaml-subset.awk plugins/p/lib/resolve-convention-home.sh; printf 'lib/gh-reads.sh plugins/p/lib/gh-reads.sh\nlib/yaml-subset.awk plugins/p/lib/yaml-subset.awk\nlib/resolve-convention-home.sh plugins/p/lib/resolve-convention-home.sh\n' >scripts/plugin-bundles.txt" \
  "every gh call goes through lib/gh.sh"

run_case "a tree with no plugin shell file exits 2" 2 "rm -rf plugins" "no plugin shell file found"

test_harness::assert_unknown_mode "$SUT"

test_harness::report
