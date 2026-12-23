#!/usr/bin/env bash
# test-scope: scripts/check-changelog-fragments.sh scripts/check-changelog-parity.sh scripts/sync-plugin-options-docs.py
# test-scope: scripts/generate-marketplace.mjs .github/capabilities/plugin-release/marketplace-projector.ts .github/capabilities/package.json scripts/generate-catalog.mjs
# test-scope: scripts/generate-cheatsheet.mjs scripts/cheatsheet-config.mjs scripts/fragment-plugins.txt scripts/lib/*
# test-scope: scripts/lint-ratchet.py scripts/run-ruff.sh ruff.toml biome.json
# test-scope: scripts/node-subprojects.txt scripts/outside-node-packages.txt scripts/outside-node-exclusions.txt
# test-scope: .github/lint-ratchets.json .github/requirements-ci.txt
# test-scope: .claude-plugin/marketplace.json plugins/*/.claude-plugin/plugin.json docs/catalog.md docs/skill-cheat-sheet.md
set -uo pipefail

unset GITHUB_EVENT_NAME MERGE_GROUP_BASE_SHA CHANGELOG_PR_HEAD CHANGELOG_HEAD_REF \
  CHANGELOG_PR_AUTHOR GITHUB_REPOSITORY VALIDATE_CONTRACTS_BASE_REF CHECK_DATA_ROOT CHANGELOG_PARITY_ROOT

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SELF_DIR/.." && pwd)"
HOOK="$SELF_DIR/pre-push-branch-checks.sh"
. "$SELF_DIR/test-git-helpers.sh"
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh"

ZERO=0000000000000000000000000000000000000000
REAL_HEAD="$(git -C "$REPO_ROOT" rev-parse HEAD)" || exit 2
OBJECTS="$(git -C "$REPO_ROOT" rev-parse --path-format=absolute --git-common-dir)/objects" || exit 2
f=""
PATH_OVERRIDE=""
DEADLINE_MS=600000
TMP_OVERRIDE=""
PUSHED_TO=""
windows_host=0
uncommitted_left="the working tree has uncommitted changes, so the whole-branch checks are left to CI"
case "$(uname -s 2>/dev/null)" in
  MINGW* | MSYS* | CYGWIN*) windows_host=1 ;;
  *) ;;
esac

commit() { git_test_config "$1" add -A && git_test_config "$1" commit -qm "$2"; }

snapshot() {
  local dir tree
  fixture_tree::build "$1" --git --label "$2" || return 1
  dir="${!1}"
  printf '%s\n' "$OBJECTS" >"$dir/.git/objects/info/alternates"
  git_test_config "$dir" read-tree "$REAL_HEAD" &&
    git_test_config "$dir" rm -r -q --cached --ignore-unmatch -- plugins .github .claude .lefthook lib prompts vendor \
      ':(exclude,glob)plugins/*/.claude-plugin/**' \
      ':(exclude,glob)plugins/*/README.md' \
      ':(exclude,glob)plugins/*/CHANGELOG.md' \
      ':(exclude,glob)plugins/*/skills/*/SKILL.md' \
      ':(exclude)plugins/session-flow/skills/workflow/context/steps.md' \
      ':(exclude).github/lint-ratchets.json' \
      ':(exclude).github/requirements-ci.txt' \
      ':(exclude).github/capabilities/package.json' \
      ':(exclude).github/capabilities/plugin-release/marketplace-projector.ts' &&
    tree="$(git_test_config "$dir" write-tree)" &&
    git_test_config "$dir" update-ref refs/heads/main "$(git_test_config "$dir" commit-tree "$tree" -p "$REAL_HEAD" -m "fixture: plugin files the hook reads")" &&
    git_test_config "$dir" symbolic-ref HEAD refs/heads/main &&
    git_test_config "$dir" read-tree -u --reset HEAD || return 1
  cp "$HOOK" "$dir/scripts/pre-push-branch-checks.sh"
  cp "$SELF_DIR/lint-ratchet.py" "$dir/scripts/lint-ratchet.py"
  git_test_config "$dir" add -A && git_test_config "$dir" commit -q --allow-empty -m hook &&
    git_test_config "$dir" update-ref refs/remotes/origin/main HEAD
}

topic() { git_test_config "$f" checkout -q -f -B topic main && git_test_config "$f" clean -qfdx; }

fragment() {
  mkdir -p "$f/.changes/$1"
  printf -- '---\nbump: patch\n---\n\n%s\n' "${3:-### Fixed

- Topic.}" >"$f/.changes/$1/topic-$2.md"
}

fragment_mode() { grep -qx "$1" "$f/scripts/fragment-plugins.txt"; }

first_plugin() {
  local path p
  while IFS= read -r path; do
    p="${path#plugins/}"
    p="${p%%/*}"
    fragment_mode "$p" && {
      printf '%s\n' "$path"
      cat >/dev/null
      return 0
    }
  done
  return 1
}

run_hook() {
  local input
  input="refs/heads/topic $(git -C "$f" rev-parse HEAD) refs/heads/topic $ZERO"
  out="$(cd "$f" && printf '%s\n' "${1:-$input}" | PATH="${PATH_OVERRIDE:-$PATH}" TMPDIR="${TMP_OVERRIDE:-${TMPDIR:-/tmp}}" \
    PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS="$DEADLINE_MS" bash scripts/pre-push-branch-checks.sh "${PUSHED_TO:-origin}" 2>&1)"
  rc=$?
}

expect() {
  local label="$1" want="$2" needle
  shift 2
  for needle in "$@"; do
    if [[ "$out" != *"$needle"* ]]; then
      fail "$label: want rc=$want and '$needle', got rc=$rc: $out"
      return
    fi
  done
  if ((rc == want)); then ok "$label"; else fail "$label: want rc=$want, got rc=$rc: $out"; fi
}

windows_cases() {
  local stub="$f/.git/stub"
  mkdir -p "$stub"
  printf '#!/bin/sh\necho MINGW64_NT-10.0-26100\n' >"$stub/uname"
  chmod +x "$stub/uname"
  PATH_OVERRIDE="$stub:$PATH"
  topic
  printf '\nTopic.\n' >>"$f/$README"
  commit "$f" windows-no-fragment
  run_hook
  expect "on Windows a shipped change with no fragment is left to CI" 0 "on Windows the pre-push checks are left to CI"
  PATH_OVERRIDE=""
}

unfetched_base_case() {
  git_test_config "$f" update-ref -d refs/remotes/origin/main
  run_hook
  expect "an unfetched base is left to CI" 0 "is not fetched"
}

snapshot f prepush || {
  fail "the snapshot fixture of HEAD could not be built"
  test_harness::report
}

README="$(cd "$f" && git ls-files 'plugins/*/README.md' | first_plugin)"
PLAIN="${README#plugins/}"
PLAIN="${PLAIN%%/*}"
OPTIONS_README="$(cd "$f" && git grep -l -F '<!-- END GENERATED: plugin options -->' -- 'plugins/*/README.md' | first_plugin)"
OPTIONS_PLUGIN="${OPTIONS_README#plugins/}"
OPTIONS_PLUGIN="${OPTIONS_PLUGIN%%/*}"
PARITY_LOG="$(cd "$f" && grep -Hc '^## \[' plugins/*/CHANGELOG.md | awk -F: '$2 >= 2 { print $1 }' | first_plugin)"
PARITY_PLUGIN="${PARITY_LOG#plugins/}"
PARITY_PLUGIN="${PARITY_PLUGIN%%/*}"
for v in PLAIN OPTIONS_PLUGIN PARITY_PLUGIN; do
  [[ -n "${!v}" ]] || fail "no fragment-mode plugin in HEAD has the shape $v needs"
done

windows_cases
if ((windows_host)); then
  printf 'SKIP: on Windows the hook leaves every pre-push check to CI, so the fragment and whole-branch cases have nothing to run here; Linux CI covers them (no coverage here, not a pass)\n'
  test_harness::report
  exit
fi

h="$(git -C "$f" rev-parse HEAD)"
run_hook "(delete) $ZERO refs/heads/topic $h"
expect "a deleted ref is not checked" 0
run_hook "refs/heads/topic $h refs/heads/main $h"
expect "a push to the default branch is not checked" 0
run_hook "refs/tags/v1 $h refs/tags/v1 $ZERO"
expect "a tag is not checked" 0
run_hook "refs/heads/other 1111111111111111111111111111111111111111 refs/heads/other $ZERO"
expect "a ref that is not HEAD is left to CI" 0 "is not HEAD"
run_hook " "
expect "blank stdin checks nothing" 0

topic
printf '\nTopic.\n' >>"$f/$README"
fragment "$PLAIN" 0000000a
commit "$f" clean
run_hook
expect "a clean branch with its fragment passes all seven checks" 0
if [[ "$out" != *"left to CI"* && "$out" != *failed* ]]; then
  ok "the clean branch ran every check and none failed"
else
  fail "the clean branch skipped or failed a check: $out"
fi

topic
printf '\nTopic.\n' >>"$f/$README"
commit "$f" no-fragment
run_hook
expect "a shipped change with no fragment stops the push" 1 "fix the fragment finding"

no_fragment="$(git -C "$f" rev-parse HEAD)"
base="$(git -C "$f" rev-parse refs/remotes/origin/main)"
PUSHED_TO=https://example.test/org/unconfigured.git
run_hook
expect "a push to a URL no remote has is checked against origin" 1 "fix the fragment finding"
run_hook "refs/heads/topic $no_fragment refs/heads/main $h"
expect "a push to the default branch of a URL no remote has is not checked" 0
git_test_config "$f" config remote.canonical.url https://example.test/org/canonical.git
git_test_config "$f" config remote.canonical.pushurl git@example.test:org/canonical.git
git_test_config "$f" update-ref refs/remotes/canonical/main "$base"
git_test_config "$f" update-ref refs/remotes/origin/main "$no_fragment"
for PUSHED_TO in canonical https://example.test/org/canonical.git git@example.test:org/canonical.git; do
  run_hook
  expect "a push to $PUSHED_TO is checked against the remote that has it, not origin" 1 "fix the fragment finding"
done
git_test_config "$f" config --remove-section remote.canonical
git_test_config "$f" update-ref -d refs/remotes/canonical/main
git_test_config "$f" update-ref refs/remotes/origin/main "$base"
PUSHED_TO=""

fragment "$PLAIN" 0123abcd "Missing section heading."
commit "$f" bad-fragment
run_hook
expect "a malformed fragment stops the push" 1 "fix the fragment finding"
fragment "$PLAIN" 0123abcd
run_hook
expect "an uncommitted repair leaves the committed fragment's format and the whole-branch checks to CI" 0 \
  "the pushed fragments' format is left to CI" "$uncommitted_left"
commit "$f" good-fragment
fragment "$PLAIN" 89abcdef "Unfinished."
run_hook
expect "an untracked unfinished fragment does not block a valid push" 0 "$uncommitted_left"
rm -f "$f/.changes/$PLAIN/topic-89abcdef.md"
fragment not-yet-a-plugin 89abcdef "Unfinished."
run_hook
expect "an unfinished fragment in an untracked .changes/ folder does not block a valid push" 0 \
  "the pushed fragments' format is left to CI" "$uncommitted_left"
rm -rf "${f:?}/.changes/not-yet-a-plugin"
git -C "$f" config status.showUntrackedFiles no
fragment "$PLAIN" 89abcdef "Unfinished."
run_hook
expect "with status.showUntrackedFiles=no an untracked unfinished fragment still does not block a valid push" 0 \
  "the pushed fragments' format is left to CI" "$uncommitted_left"
git -C "$f" config --unset status.showUntrackedFiles
rm -f "$f/.changes/$PLAIN/topic-89abcdef.md"
run_hook
expect "the valid branch passes once the untracked fragment is gone" 0

topic
fragment "$PARITY_PLUGIN" 0000000b
awk '/^## \[/ { n++; if (n == 2) next } { print }' "$f/$PARITY_LOG" >"$f/.git/parity.tmp" && mv "$f/.git/parity.tmp" "$f/$PARITY_LOG"
commit "$f" parity
run_hook
expect "a dropped released CHANGELOG heading stops the push" 1 "lost release section heading" \
  "changelog-parity failed; fix: fix the CHANGELOG or version finding"

topic
fragment "$PARITY_PLUGIN" 00000011
awk '/^## \[/ && n < 2 { h[++n] = NR } { line[NR] = $0 } END { t = line[h[1]]; line[h[1]] = line[h[2]]; line[h[2]] = t; for (i = 1; i <= NR; i++) print line[i] }' \
  "$f/$PARITY_LOG" >"$f/.git/parity.tmp" && mv "$f/.git/parity.tmp" "$f/$PARITY_LOG"
commit "$f" parity-order
run_hook
expect "a misordered CHANGELOG stops the push" 1 "MISORDERED CHANGELOG: $PARITY_LOG" \
  "changelog-parity failed; fix: fix the CHANGELOG or version finding"

topic
fragment "$OPTIONS_PLUGIN" 0000000c
awk '/<!-- END GENERATED: plugin options -->/ { print "stale row" } { print }' "$f/$OPTIONS_README" >"$f/.git/readme.tmp" && mv "$f/.git/readme.tmp" "$f/$OPTIONS_README"
commit "$f" options
run_hook
expect "a stale plugin options block stops the push" 1 "STALE options docs" \
  "plugin-options-docs failed; fix: python3 scripts/sync-plugin-options-docs.py"

topic
fragment "$PLAIN" 0000000d
jq '. + {defaultEnabled: true}' "$f/plugins/$PLAIN/.claude-plugin/plugin.json" >"$f/.git/m.tmp" && mv "$f/.git/m.tmp" "$f/plugins/$PLAIN/.claude-plugin/plugin.json"
commit "$f" contract-error
run_hook
expect "a plugin contract error does not stop the push; Check Catalog runs the contract validator" 0
if [[ "$out" != *"defaultEnabled"* && "$out" != *"plugin-contracts"* ]]; then
  ok "the push neither runs the contract validator nor reports leaving it to CI"
else
  fail "the push ran or named the contract validator: $out"
fi
if [[ "$out" != *"left to CI"* && "$out" != *"could not run"* ]]; then
  ok "a plugin.json branch runs all five whole-branch checks to completion on the fixture"
else
  fail "a whole-branch check did not run to completion on the fixture: $out"
fi

topic
jq '.plugins[0].tags = ["drift"]' "$f/.claude-plugin/marketplace.json" >"$f/.git/mp.tmp" && mv "$f/.git/mp.tmp" "$f/.claude-plugin/marketplace.json"
commit "$f" marketplace
run_hook
expect "a marketplace entry out of step with its manifest stops the push" 1 "Marketplace drift" \
  "marketplace failed; fix: node scripts/generate-marketplace.mjs"

topic
awk '/<!-- END GENERATED: catalog -->/ { print "- stale row" } { print }' "$f/docs/catalog.md" >"$f/.git/cat.tmp" && mv "$f/.git/cat.tmp" "$f/docs/catalog.md"
commit "$f" catalog
run_hook
expect "a stale catalog stops the push" 1 "Catalog drift" "catalog failed; fix: node scripts/generate-catalog.mjs"
CATALOG_HEAD="$(git -C "$f" rev-parse HEAD)"

printf 'scratch\n' >"$f/scratch.txt"
run_hook
expect "an uncommitted file leaves the whole-branch checks to CI" 0 "$uncommitted_left"
rm -f "$f/scratch.txt"

windows_cases

git_test_config "$f" checkout -q -f -B topic "$CATALOG_HEAD"
farm="$f/.git/farm"
mkdir -p "$farm"
IFS=: read -r -a path_dirs <<<"$PATH"
for d in "${path_dirs[@]}"; do
  [[ -d "$d" ]] || continue
  find "$d" -maxdepth 1 \( -type f -o -type l \) ! -name node ! -name python3 -exec ln -s -t "$farm" {} + 2>/dev/null
done
PATH_OVERRIDE="$farm"
run_hook
expect "with no node or python3 their checks are left to CI" 0 \
  "node is not on PATH, so catalog is left to CI" "python3 is not on PATH, so plugin-options-docs is left to CI"
PATH_OVERRIDE=""

topic
awk '/<!-- END GENERATED: cheatsheet -->/ { print "stale row" } { print }' "$f/docs/skill-cheat-sheet.md" >"$f/.git/cs.tmp" && mv "$f/.git/cs.tmp" "$f/docs/skill-cheat-sheet.md"
commit "$f" cheatsheet
run_hook
expect "a stale cheat sheet stops the push" 1 "Cheat sheet drift" "cheatsheet failed; fix: node scripts/generate-cheatsheet.mjs --root ."

topic
cat >"$f/scripts/generate-cheatsheet.mjs" <<'EOF'
import { spawn } from "node:child_process";
import { appendFileSync } from "node:fs";
const child = spawn("sleep", ["30"], { stdio: "ignore" });
appendFileSync(process.env.STUB_PIDS, `${process.pid}\n${child.pid}\n`);
setTimeout(() => {}, 30000);
EOF
commit "$f" sleeping-check
export STUB_PIDS="$f/.git/stub-pids"
: >"$STUB_PIDS"
DEADLINE_MS=0
run_hook
expect "a check still running at the deadline is left to CI and does not stop the push" 0 \
  "cheatsheet is left to CI (over the 0 ms deadline)"

printf 'process.exit(1);\n' >"$f/scripts/generate-catalog.mjs"
commit "$f" failing-check
: >"$STUB_PIDS"
TMP_OVERRIDE="$f/.git/tmp"
mkdir -p "$TMP_OVERRIDE"
DEADLINE_MS=8000
run_hook
expect "a check that fails inside the deadline still stops the push while a slower one is left to CI" 1 \
  "catalog failed; fix: node scripts/generate-catalog.mjs" "cheatsheet is left to CI (over the 8000 ms deadline)"
mapfile -t stub_pids <"$STUB_PIDS"
for _ in {1..100}; do
  alive=""
  for p in "${stub_pids[@]}"; do
    kill -0 "$p" 2>/dev/null || continue
    [[ "$(awk '{ print $3 }' "/proc/$p/stat" 2>/dev/null)" != Z ]] || continue
    alive+=" $p"
  done
  [[ -n "$alive" ]] || break
  sleep 0.1
done
if ((${#stub_pids[@]} == 2)) && [[ -z "$alive" ]]; then
  ok "the stopped check and the process it started are gone when the hook exits"
else
  fail "want the stub check and its child (2 pids) gone, got pids '${stub_pids[*]}', still running after 10 s:${alive:- none}"
  for p in $alive; do kill "$p" 2>/dev/null; done
fi
if [[ -z "$(ls -A "$TMP_OVERRIDE")" ]]; then
  ok "the stopped checks leave no temp files"
else
  fail "the hook left temp files: $(ls -A "$TMP_OVERRIDE")"
fi
DEADLINE_MS=600000
TMP_OVERRIDE=""
unset STUB_PIDS

topic
DEADLINE_MS=""
awk 'NR == 2 { print "sleep 2" } { print }' "$f/scripts/check-changelog-fragments.sh" >"$f/.git/gate.tmp" &&
  cat "$f/.git/gate.tmp" >"$f/scripts/check-changelog-fragments.sh"
commit "$f" slow-fragment-gate
printf 'scratch\n' >"$f/scratch.txt"
run_hook
rm -f "$f/scratch.txt"
if [[ "$out" == *"over the 3000 ms hook budget"* ]]; then
  ok "a dirty-tree push with 4 s of fragment checks warns past the 3000 ms hook budget"
else
  fail "a dirty-tree push with 4 s of fragment checks did not warn past 3000 ms: $out"
fi
topic
printf 'scratch\n' >"$f/scripts/deadline-scratch.txt"
commit "$f" deadline
DEADLINE_MS=5s
run_hook
expect "a deadline that is not a whole number of ms is ignored with a notice" 0 \
  "PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS=5s is not a whole number of ms, so it is ignored"
if [[ "$out" != *"syntax error"* && "$out" != *"value too great"* ]]; then
  ok "a deadline that is not a whole number of ms causes no arithmetic error"
else
  fail "a deadline of 5s caused an arithmetic error: $out"
fi
DEADLINE_MS=08
run_hook
if [[ "$out" != *"value too great"* && "$out" != *"syntax error"* ]]; then
  ok "a deadline with a leading zero reads as decimal, with no arithmetic error"
else
  fail "a deadline of 08 caused an arithmetic error: $out"
fi

slow_git="$f/.git/slow-git"
mkdir -p "$slow_git"
printf '#!/bin/sh\nsleep 1.2\nexec %s "$@"\n' "$(command -v git)" >"$slow_git/git"
chmod +x "$slow_git/git"
PATH_OVERRIDE="$slow_git:$PATH"
DEADLINE_MS=""
run_hook "(delete) $ZERO refs/heads/topic $(git -C "$f" rev-parse HEAD)"
PATH_OVERRIDE=""
if [[ "$out" != *"over the"* ]]; then
  ok "a push that checks nothing prints no budget warning, however slow its git calls"
else
  fail "a push that checked nothing warned: $out"
fi

printf 'setTimeout(() => {}, 3500);\n' >"$f/scripts/generate-cheatsheet.mjs"
commit "$f" check-over-3s
here="${HOSTNAME:-}/${OSTYPE:-}"
cache="$f/.git/pre-push-host-reference.${here//[^A-Za-z0-9._-]/_}"
for state in missing stale fresh; do
  rm -f "$f/.git/pre-push-host-reference"*
  case "$state" in
    stale) printf '10 0 %s\n' "$here" >"$cache" ;;
    fresh) printf '10 %s %s\n' "$(date +%s)" "$here" >"$cache" ;;
    *) ;;
  esac
  before="$(cat "$cache" 2>/dev/null)"
  run_hook
  expect "a 3.5 s check is left to CI past the fixed 1500 ms deadline with a $state 10 ms host reference cache" 0 \
    "cheatsheet is left to CI (over the 1500 ms deadline)"
  if [[ "$out" =~ fragment\ checks\ ([0-9]+)\ ms,\ whole-branch\ checks\ ([0-9]+)\ ms ]] && ((BASH_REMATCH[1] >= 1500 && BASH_REMATCH[2] < 500)); then
    ok "the 3.5 s check is stopped within ${BASH_REMATCH[2]} ms; the ${BASH_REMATCH[1]} ms before the checks started is what put this push over 3000 ms"
  elif [[ "$out" == *"over the 3000 ms hook budget"* ]]; then
    fail "a 3.5 s check stopped at 1500 ms should leave the push within the 3000 ms hook budget with a $state host reference cache: $out"
  else
    ok "a 3.5 s check stopped at 1500 ms leaves the push within the 3000 ms hook budget with a $state host reference cache"
  fi
  after="$(cat "$cache" 2>/dev/null)"
  if [[ "$after" == "$before" ]] && { [[ "$state" != missing ]] || ! compgen -G "$f/.git/pre-push-host-reference*" >/dev/null; }; then
    ok "a push with a $state host reference cache writes no cache file"
  else
    fail "a push with a $state host reference cache changed it from '$before' to '$after': $(compgen -G "$f/.git/pre-push-host-reference*")"
  fi
done
rm -f "$cache"
DEADLINE_MS=600000

orig_origin_main="$(git -C "$f" rev-parse refs/remotes/origin/main)"
topic
printf '#!/usr/bin/env bash\nexit 1\n' >"$f/scripts/check-changelog-parity.sh"
chmod +x "$f/scripts/check-changelog-parity.sh"
printf 'import sys\nsys.exit(1)\n' >"$f/scripts/sync-plugin-options-docs.py"
printf 'process.exit(1);\n' >"$f/scripts/validate-plugin-contracts.mjs"
printf 'process.exit(1);\n' >"$f/scripts/generate-marketplace.mjs"
printf 'process.exit(1);\n' >"$f/scripts/generate-catalog.mjs"
printf 'process.exit(1);\n' >"$f/scripts/generate-cheatsheet.mjs"
printf 'import sys\nsys.exit(1)\n' >"$f/scripts/lint-ratchet.py"
commit "$f" stub-whole-branch-base
stub_base="$(git -C "$f" rev-parse HEAD)"
git_test_config "$f" update-ref refs/remotes/origin/main "$stub_base"
mkdir -p "$f/.github/workflows"
printf 'name: CI\n' >"$f/.github/workflows/ci.yml"
commit "$f" non-plugin-change
run_hook
expect "a non-plugin branch skips whole-branch checks" 0
printf 'scratch\n' >"$f/scratch-nonplugin.txt"
run_hook
if ((rc == 0)) && [[ "$out" != *"$uncommitted_left"* ]]; then
  ok "a non-plugin branch with an untracked non-.changes file skips full-repo dirty scan"
else
  fail "a non-plugin branch ran full-repo dirty scan unexpectedly (rc=$rc): $out"
fi
rm -f "$f/scratch-nonplugin.txt"
printf '\nTopic.\n' >>"$f/$README"
fragment "$PLAIN" 0000000f
commit "$f" plugin-change
run_hook
expect "a plugin branch triggers changelog-parity" 1 "changelog-parity failed"
if [[ "$out" != *"plugin-contracts"* ]]; then
  ok "a plugin branch leaves the contract validator to Check Catalog"
else
  fail "a plugin branch ran or named the contract validator: $out"
fi
git_test_config "$f" reset --hard "$stub_base" >/dev/null
mkdir -p "$f/docs/contracts/sample"
printf '# Changelog\n' >"$f/docs/contracts/sample/CHANGELOG.md"
commit "$f" contract-changelog-change
run_hook
expect "a docs/contracts/*/CHANGELOG.md branch triggers changelog-parity" 1 "changelog-parity failed"
# shellcheck disable=SC2016  # the stub expands these when it runs
printf '#!/usr/bin/env bash\n[[ "$1" != --check-order ]] || { echo "MISORDERED CHANGELOG: stub"; exit 1; }\nexit 2\n' \
  >"$f/scripts/check-changelog-parity.sh"
commit "$f" parity-order-fails-beside-unrunnable-mode
run_hook
expect "a misorder found beside a parity mode that could not run still stops the push" 1 \
  "MISORDERED CHANGELOG: stub" "changelog-parity failed"
git_test_config "$f" reset --hard "$stub_base" >/dev/null
mkdir -p "$f/docs"
printf '# Catalog\n' >"$f/docs/catalog.md"
commit "$f" catalog-only-change
run_hook
expect "a docs/catalog.md branch triggers catalog only" 1 "catalog failed"
if [[ "$out" != *"plugin-contracts"* && "$out" != *"changelog-parity failed"* && "$out" != *"cheatsheet failed"* ]]; then
  ok "a docs/catalog.md branch skips unrelated whole-branch checks"
else
  fail "a docs/catalog.md branch ran unrelated whole-branch checks: $out"
fi
git_test_config "$f" reset --hard "$stub_base" >/dev/null
mkdir -p "$f/docs/upstream"
printf '# Upstream\n' >"$f/docs/upstream/cursor-pstack.md"
commit "$f" upstream-cheatsheet-change
run_hook
expect "a docs/upstream/* branch triggers cheatsheet" 1 "cheatsheet failed"
git_test_config "$f" reset --hard "$stub_base" >/dev/null
mkdir -p "$f/plugins/$PLAIN/.claude-plugin"
printf '{"name":"%s"}\n' "$PLAIN" >"$f/plugins/$PLAIN/.claude-plugin/plugin.json"
fragment "$PLAIN" 00000010
commit "$f" manifest-change
run_hook
expect "a plugin.json branch triggers all five whole-branch checks" 1 \
  "changelog-parity failed" "plugin-options-docs failed" \
  "marketplace failed" "catalog failed" "cheatsheet failed"
if [[ "$out" != *"plugin-contracts"* ]]; then
  ok "a plugin.json branch leaves the contract validator to Check Catalog"
else
  fail "a plugin.json branch ran or named the contract validator: $out"
fi
git_test_config "$f" reset --hard "$stub_base" >/dev/null
printf '#!/usr/bin/env bash\nset -euo pipefail\necho hi | grep -q hi\n' >"$f/scripts/bad-pipefail.sh"
chmod +x "$f/scripts/bad-pipefail.sh"
commit "$f" bad-pipefail-shell-script
run_hook
expect "a branch adding piped grep -q in a .sh file stops push via pipefail-grep-q" 1 \
  "PIPED EARLY-EXIT GREP" "pipefail-grep-q failed"
git_test_config "$f" reset --hard "$stub_base" >/dev/null
printf '#!/usr/bin/env bash\nset -euo pipefail\ngrep -q hi <<<"hi"\n' >"$f/scripts/good-pipefail.sh"
chmod +x "$f/scripts/good-pipefail.sh"
commit "$f" good-pipefail-shell-script
run_hook
expect "a branch adding a clean .sh file passes pipefail-grep-q" 0
git_test_config "$f" update-ref refs/remotes/origin/main "$orig_origin_main"

topic
cat >"$f/scripts/strict_ruff_violation.py" <<'EOF'
import subprocess


def run_echo() -> None:
    subprocess.run(["echo", "hi"], check=False)
EOF
commit "$f" ruff-strict-violation
run_hook
expect "a new Python file with a strict Ruff violation stops the push" 1 \
  "ABOVE  ruff-violations: scripts/strict_ruff_violation.py violations=1 > ceiling 0" \
  "scripts/strict_ruff_violation.py:5 S607:" \
  "lint-ratchet-ruff failed; fix:"

topic
cat >"$f/scripts/strict_ruff_clean.py" <<'EOF'
"""Clean helper module."""


def add(a: int, b: int) -> int:
    return a + b
EOF
commit "$f" ruff-strict-clean
run_hook
expect "a clean new Python file passes the pre-push lint ratchet" 0
if [[ "$out" != *"left to CI"* && "$out" != *failed* ]]; then
  ok "the clean Python branch ran lint-ratchet-ruff without skipping or failing"
else
  fail "the clean Python branch skipped or failed a check: $out"
fi

topic
cat >"$f/scripts/strict_biome_violation.mjs" <<'EOF'
let value = 1;
export const out = value;
EOF
commit "$f" biome-strict-violation
run_hook
expect "a new JS file with a strict Biome violation stops the push" 1 \
  "ABOVE  biome-violations: scripts/strict_biome_violation.mjs violations=1 > ceiling 0" \
  "scripts/strict_biome_violation.mjs:1 style/useConst:" \
  "lint-ratchet-biome failed; fix:"

topic
cat >"$f/scripts/strict_biome_clean.mjs" <<'EOF'
const value = 1;
export const out = value;
EOF
commit "$f" biome-strict-clean
run_hook
expect "a clean new JS file passes the pre-push lint ratchet" 0
if [[ "$out" != *"left to CI"* && "$out" != *failed* ]]; then
  ok "the clean JS branch ran lint-ratchet-biome without skipping or failing"
else
  fail "the clean JS branch skipped or failed a check: $out"
fi

topic
printf 'notes\n' >"$f/docs/non-code-change.txt"
commit "$f" non-code-only
run_hook
expect "a non-Python non-JS branch skips lint-ratchet checks cleanly" 0
if [[ "$out" != *"lint-ratchet"* ]]; then
  ok "a non-Python non-JS branch emits no lint-ratchet output"
else
  fail "a non-Python non-JS branch unexpectedly ran lint-ratchet: $out"
fi

topic
awk 'BEGIN { for (i = 1; i <= 1005; i++) print "line " i }' >"$f/docs/too-long-nb.txt"
commit "$f" cross-non-blank-limit
run_hook
expect "a new file crossing 1,000 non-blank lines stops the push via line-crossing" 1 \
  "FAIL: docs/too-long-nb.txt crossed 1000 non-blank lines (0 -> 1005)" \
  "line-crossing failed; fix:"

topic
awk 'BEGIN { for (i = 1; i <= 900; i++) print "code " i; for (i = 1; i <= 110; i++) print "" }' >"$f/docs/too-long-phys.txt"
commit "$f" cross-physical-limit
run_hook
expect "a new file under 1,000 non-blank lines but over 1,000 physical lines stops the push via line-crossing" 1 \
  "FAIL: docs/too-long-phys.txt crossed 1000 physical lines (0 -> 1010)" \
  "line-crossing failed; fix:"

topic
awk 'BEGIN { for (i = 1; i <= 1010; i++) print "existing " i }' >"$f/docs/already-over.txt"
commit "$f" seed-already-over
already_over_base="$(git -C "$f" rev-parse HEAD)"
git_test_config "$f" update-ref refs/remotes/origin/main "$already_over_base"
printf 'existing 1011\n' >>"$f/docs/already-over.txt"
commit "$f" grow-already-over
run_hook
expect "a file already over 1,000 lines at base does not false-fail line-crossing" 0
git_test_config "$f" update-ref refs/remotes/origin/main "$orig_origin_main"

topic
mkdir -p "$f/docs/conventions"
printf 'scope:\n  exclude:\n    - "docs/exempt-big.txt"\n' >"$f/docs/conventions/code-metrics.yaml"
awk 'BEGIN { for (i = 1; i <= 1020; i++) print "exempt " i }' >"$f/docs/exempt-big.txt"
commit "$f" code-metrics-excluded-big-file
run_hook
expect "a file excluded in docs/conventions/code-metrics.yaml passes line-crossing" 0

topic
printf 'docs/canonical-big.txt docs/copied-big.txt\n' >>"$f/scripts/shared-copies.txt"
awk 'BEGIN { for (i = 1; i <= 1020; i++) print "copied " i }' >"$f/docs/copied-big.txt"
commit "$f" shared-copy-big-file
run_hook
expect "a generated copy listed in scripts/shared-copies.txt passes line-crossing" 0

topic
{
  printf 'bin\0header\n'
  awk 'BEGIN { for (i = 1; i <= 1020; i++) print "row " i }'
} >"$f/docs/binary-big.dat"
commit "$f" binary-nul-big-file
run_hook
expect "a NUL-containing binary file over 1,000 lines is excluded from line-crossing" 0

topic
cat >"$f/scripts/unwrapped-suite.test.mjs" <<'EOF'
import assert from "node:assert/strict";
import { test } from "node:test";

test("passes", () => {
  assert.equal(1, 1);
});
EOF
commit "$f" unwrapped-node-suite
run_hook
expect "an unwrapped .test.mjs outside any Node package stops the push via node-suite-wrappers" 1 \
  "scripts/unwrapped-suite.test.mjs is a selected Node suite that no lane runs" \
  "node-suite-wrappers failed; fix:"

cat >"$f/scripts/unwrapped-suite.test.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
node scripts/node-test.mjs scripts/unwrapped-suite.test.mjs
EOF
chmod +x "$f/scripts/unwrapped-suite.test.sh"
commit "$f" wrapped-node-suite
run_hook
expect "a .test.mjs with a sibling .test.sh wrapper passes node-suite-wrappers" 0
if [[ "$out" != *"node-suite-wrappers"* ]]; then
  ok "wrapped .test.mjs emitted no node-suite-wrappers warning or failure"
else
  fail "wrapped .test.mjs unexpectedly triggered node-suite-wrappers output: $out"
fi

wrapped_base="$(git -C "$f" rev-parse HEAD)"
git_test_config "$f" update-ref refs/remotes/origin/main "$wrapped_base"
rm -f "$f/scripts/unwrapped-suite.test.sh"
commit "$f" deleted-sibling-wrapper
run_hook
expect "deleting a sibling .test.sh while leaving its .test.mjs stops the push via node-suite-wrappers" 1 \
  "scripts/unwrapped-suite.test.mjs is a selected Node suite that no lane runs" \
  "node-suite-wrappers failed; fix:"
git_test_config "$f" update-ref refs/remotes/origin/main "$orig_origin_main"

topic
mkdir -p "$f/.github/scripts/lib"
cat >"$f/.github/scripts/lib/covered-suite.test.mjs" <<'EOF'
import assert from "node:assert/strict";
import { test } from "node:test";

test("passes", () => {
  assert.equal(1, 1);
});
EOF
commit "$f" outside-node-package-suite
run_hook
expect "a .test.mjs under an outside-node-packages.txt package passes node-suite-wrappers without a .test.sh" 0

topic
printf 'scripts/custom-excluded/\n' >>"$f/scripts/outside-node-exclusions.txt"
mkdir -p "$f/scripts/custom-excluded"
cat >"$f/scripts/custom-excluded/excluded-suite.test.mjs" <<'EOF'
export const x = 1;
EOF
commit "$f" outside-node-exclusions-suite
run_hook
expect "a .test.mjs under outside-node-exclusions.txt passes node-suite-wrappers without a .test.sh" 0

topic
printf 'scripts/custom-subproject/pkg scripts/custom-subproject/\n' >>"$f/scripts/node-subprojects.txt"
mkdir -p "$f/scripts/custom-subproject"
cat >"$f/scripts/custom-subproject/subproject-suite.test.mjs" <<'EOF'
export const x = 1;
EOF
commit "$f" node-subproject-suite
run_hook
expect "a .test.mjs under a node-subprojects.txt owner passes node-suite-wrappers without a .test.sh" 0

topic
mkdir -p "$f/plugins/$PLAIN/hooks"
cat >"$f/plugins/$PLAIN/hooks/hook-suite.test.ts" <<'EOF'
export const x = 1;
EOF
fragment "$PLAIN" 0000000f
commit "$f" plugin-hooks-ts-suite
run_hook
expect "a plugins/*/hooks/*.test.ts suite passes node-suite-wrappers without a .test.sh" 0

unfetched_base_case

test_harness::report
