#!/usr/bin/env bash
# test-scope: scripts/check-changelog-fragments.sh scripts/check-changelog-parity.sh scripts/sync-plugin-options-docs.py
# test-scope: scripts/validate-plugin-contracts.mjs scripts/generate-marketplace.mjs scripts/generate-catalog.mjs
# test-scope: scripts/generate-cheatsheet.mjs scripts/cheatsheet-config.mjs scripts/fragment-plugins.txt scripts/lib/*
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
windows_host=0
uncommitted_left="the working tree has uncommitted changes, so the whole-branch checks are left to CI"
case "$(uname -s 2>/dev/null)" in
  MINGW* | MSYS* | CYGWIN*)
    windows_host=1
    uncommitted_left="on Windows only the fragment checks run"
    ;;
  *) ;;
esac

commit() { git_test_config "$1" add -A && git_test_config "$1" commit -qm "$2"; }

snapshot() {
  local dir
  fixture_tree::build "$1" --git --label "$2" || return 1
  dir="${!1}"
  printf '%s\n' "$OBJECTS" >"$dir/.git/objects/info/alternates"
  git_test_config "$dir" update-ref refs/heads/main "$REAL_HEAD" &&
    git_test_config "$dir" symbolic-ref HEAD refs/heads/main &&
    git_test_config "$dir" read-tree -u --reset HEAD || return 1
  cp "$HOOK" "$dir/scripts/pre-push-branch-checks.sh"
  cp "$SELF_DIR/lib/host-reference.sh" "$dir/scripts/lib/host-reference.sh"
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
    PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS="$DEADLINE_MS" bash scripts/pre-push-branch-checks.sh origin 2>&1)"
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
  run_hook
  expect "on Windows the whole-branch checks are left to CI" 0 "on Windows only the fragment checks run"
  git_test_config "$f" checkout -q -f -B topic main
  printf '\nTopic.\n' >>"$f/$README"
  commit "$f" windows-no-fragment
  run_hook
  expect "on Windows a missing fragment still stops the push" 1 "fix the fragment finding" "on Windows only the fragment checks run"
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
HINT_SKILL="$(cd "$f" && git grep -l -E '^\*\*Arguments\.\*\*' -- 'plugins/*/SKILL.md' | xargs grep -l -E '^argument-hint: *"?[a-z<[]' | first_plugin)"
HINT_PLUGIN="${HINT_SKILL#plugins/}"
HINT_PLUGIN="${HINT_PLUGIN%%/*}"
PARITY_LOG="$(cd "$f" && grep -Hc '^## \[' plugins/*/CHANGELOG.md | awk -F: '$2 >= 2 { print $1 }' | first_plugin)"
PARITY_PLUGIN="${PARITY_LOG#plugins/}"
PARITY_PLUGIN="${PARITY_PLUGIN%%/*}"
for v in PLAIN OPTIONS_PLUGIN HINT_PLUGIN PARITY_PLUGIN; do
  [[ -n "${!v}" ]] || fail "no fragment-mode plugin in HEAD has the shape $v needs"
done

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
if ((windows_host)); then
  expect "on Windows the clean branch runs only the fragment checks" 0 "on Windows only the fragment checks run"
elif [[ "$out" != *"left to CI"* && "$out" != *failed* ]]; then
  ok "the clean branch ran every check and none failed"
else
  fail "the clean branch skipped or failed a check: $out"
fi

topic
printf '\nTopic.\n' >>"$f/$README"
commit "$f" no-fragment
run_hook
expect "a shipped change with no fragment stops the push" 1 "fix the fragment finding"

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

if ((windows_host)); then
  printf 'SKIP: on Windows the hook runs only the fragment checks, so the whole-branch cases (CHANGELOG headings, options docs, plugin contracts, marketplace, catalog, cheat sheet, missing node or python3, the deadline) have nothing to run here; Linux CI covers them (no coverage here, not a pass)\n'
  windows_cases
  unfetched_base_case
  test_harness::report
  exit
fi

topic
fragment "$PARITY_PLUGIN" 0000000b
awk '/^## \[/ { n++; if (n == 2) next } { print }' "$f/$PARITY_LOG" >"$f/.git/parity.tmp" && mv "$f/.git/parity.tmp" "$f/$PARITY_LOG"
commit "$f" parity
run_hook
expect "a dropped released CHANGELOG heading stops the push" 1 "lost release section heading" \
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
expect "a plugin contract error stops the push" 1 "must not set defaultEnabled" \
  "plugin-contracts failed; fix: fix the manifest or skill finding, then re-run node scripts/validate-plugin-contracts.mjs"
if [[ "$out" != *"VALIDATE_CONTRACTS_BASE_REF unset"* ]]; then
  ok "the contract check runs with the push's base, so the retirements append-only check is not skipped"
else
  fail "the contract check ran without VALIDATE_CONTRACTS_BASE_REF: $out"
fi

topic
fragment "$HINT_PLUGIN" 0000000e
sed 's/^\*\*Arguments\.\*\*.*/**Arguments.** not-the-hint/' "$f/$HINT_SKILL" >"$f/.git/skill.tmp" && mv "$f/.git/skill.tmp" "$f/$HINT_SKILL"
commit "$f" contract-warning
run_hook
expect "a plugin contract warning stops the push like an error" 1 "warning: " "a contract warning fails like an error" \
  "plugin-contracts failed"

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

here="${HOSTNAME:-}/${OSTYPE:-}"
cache="$f/.git/pre-push-host-reference.${here//[^A-Za-z0-9._-]/_}"
cached_reference() {
  local ms at _key
  read -r ms at _key 2>/dev/null <"$cache" && [[ "$ms" =~ ^[1-9][0-9]*$ && "$ms $at" != "1 0" ]] && ((at >= $1))
}
topic
printf 'scratch\n' >"$f/scripts/host-reference-scratch.txt"
commit "$f" host-reference
rm -f "$cache"
run_hook
if [[ ! -e "$cache" ]]; then
  ok "a push with the deadline set times no host reference"
else
  fail "a push with the deadline set wrote a host reference: $(<"$cache")"
fi
DEADLINE_MS=""
awk 'NR == 2 { print "sleep 2" } { print }' "$f/scripts/check-changelog-fragments.sh" >"$f/.git/gate.tmp" &&
  cat "$f/.git/gate.tmp" >"$f/scripts/check-changelog-fragments.sh"
commit "$f" slow-fragment-gate
printf 'scratch\n' >"$f/scratch.txt"
run_hook
rm -f "$f/scratch.txt"
if [[ ! -e "$cache" ]]; then
  ok "a push from a dirty tree, which runs only the fragment checks, times no host reference"
else
  fail "a push from a dirty tree timed a host reference: $(<"$cache")"
fi
if [[ "$out" != *"over the"* ]]; then
  ok "a dirty-tree push with no cached host reference and 4 s of fragment checks prints no budget warning"
else
  fail "a dirty-tree push with no cached host reference warned against an unscaled budget: $out"
fi
printf '0 %s %s\n' "$(date +%s)" "$here" >"$cache"
printf 'scratch\n' >"$f/scratch.txt"
run_hook
rm -f "$f/scratch.txt" "$cache"
if [[ "$out" == *"over the 3000 ms hook budget"* ]]; then
  ok "a dirty-tree push after a cached reference failure keeps the unscaled 3000 ms budget and warns past it"
else
  fail "a dirty-tree push after a cached reference failure did not warn past 3000 ms: $out"
fi
topic
printf 'scratch\n' >"$f/scripts/host-reference-scratch.txt"
commit "$f" host-reference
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

windows_stub="$f/.git/windows-stub"
mkdir -p "$windows_stub"
printf '#!/bin/sh\necho MINGW64_NT-10.0-26100\n' >"$windows_stub/uname"
chmod +x "$windows_stub/uname"
rm -f "$f/.git/pre-push-host-reference"*
PATH_OVERRIDE="$windows_stub:$PATH"
run_hook
PATH_OVERRIDE=""
if ! compgen -G "$f/.git/pre-push-host-reference*" >/dev/null; then
  ok "a Windows push, which runs only the fragment checks, times no host reference"
else
  fail "a Windows push timed a host reference: $(compgen -G "$f/.git/pre-push-host-reference*")"
fi

rm -f "$cache"
before="$(date +%s)"
run_hook
if cached_reference "$before" && [[ "$out" != *"No such file"* ]]; then
  ok "a push with no cached host reference times one and caches it without an error"
else
  fail "a push with no cached host reference left the cache as '$(cat "$cache" 2>&1)' and printed: $out"
fi
printf '1 0\n' >"$cache"
run_hook
if cached_reference "$before"; then
  ok "a push with an hour-old host reference times it again"
else
  fail "a push with a stale host reference left the cache as: $(cat "$cache" 2>&1)"
fi

printf 'setTimeout(() => {}, 3500);\n' >"$f/scripts/generate-cheatsheet.mjs"
commit "$f" check-over-3s
printf '1000 %s %s\n' "$(date +%s)" "$here" >"$cache"
run_hook
expect "a 3.5 s check within a host's 30000 ms scaled budget (reference 1000 ms) passes" 0
if [[ "$out" != *"over the"* ]]; then
  ok "a push over 3 s but within the host's 30000 ms scaled budget prints no budget warning and leaves no check to CI"
else
  fail "a push within the host's 30000 ms scaled budget warned or left a check to CI: $out"
fi
printf '10 %s %s\n' "$(date +%s)" "$here" >"$cache"
run_hook
expect "a push past a host's 300 ms scaled budget (reference 10 ms) warns and leaves the slow check to CI" 0 \
  "cheatsheet is left to CI (over the 300 ms hook budget)" "over the 300 ms hook budget (owner-decisions L413)"
DEADLINE_MS=600000

unfetched_base_case

test_harness::report
