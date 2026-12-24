#!/usr/bin/env bash
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SUT="$ROOT/scripts/select-shell-lint-files.sh"

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"
# shellcheck source=test-git-helpers.sh
. "$ROOT/scripts/test-git-helpers.sh"

TMP_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT

REPO="$TMP_ROOT/repo"
mkdir -p "$REPO/lib" "$REPO/scripts" "$REPO/plugins/p/lib" "$REPO/plugins/p/hooks" "$REPO/plugins/q"
git_init_test_repo "$REPO" || exit 1

write() { printf '%s\n' "$2" >"$REPO/$1"; }
write lib/base.sh 'base_fn() { :; }'
# shellcheck disable=SC2016 # fixture source text, expanded by the fixture
write scripts/mid-tool.sh '. "$(dirname "$0")/../lib/base.sh"'
# shellcheck disable=SC2016 # fixture source text, expanded by the fixture
write scripts/top.sh '. "$(dirname "$0")/mid-tool.sh"'
write scripts/unrelated.sh 'echo unrelated'
write scripts/notes.md 'base.sh is described here'
write plugins/p/lib/plib.sh 'plib_fn() { :; }'
write plugins/p/hooks/h.sh 'echo hook'
write plugins/q/x.sh '# shellcheck source=../p/lib/plib.sh'
write lib/common.sh 'common_fn() { :; }'
for n in 1 2 3 4 5 6 7 8; do
  write "scripts/user-$n.sh" '# shellcheck source=../lib/common.sh'
done
write .shellcheckrc 'external-sources=true'
mkdir -p "$REPO/tools.d/bin" "$REPO/plugins/r/lib" "$REPO/plugins/r/bin"
write lib/launcher.sh 'launcher_fn() { :; }'
write tools.d/bin/launch $'#!/usr/bin/env bash\n. "${0%/*}/../../lib/launcher.sh"'
write tools.d/bin/launch.txt '#!/usr/bin/env bash launcher.sh'
write tools.d/bin/launch-node $'#!/usr/bin/env node\n// launcher.sh'
write plugins/r/lib/rlib.sh 'rlib_fn() { :; }'
write plugins/r/bin/run $'#!/bin/sh\necho run'
write plugins/r/bin/notes 'plain text'
git_test_config "$REPO" add -A
git_test_config "$REPO" commit -q -m base
BASE=$(git -C "$REPO" rev-parse HEAD)

select_after_change() {
  git_test_config "$REPO" checkout -q -B "case-$RANDOM" "$BASE"
  local path
  for path in "$@"; do
    printf '# changed\n' >>"$REPO/$path"
  done
  git_test_config "$REPO" commit -q -am change
  (cd "$REPO" && "$SUT" "$BASE" 2>"$TMP_ROOT/stderr")
}

expect_selection() {
  local label=$1 expected=$2 actual=$3
  if [[ "$actual" = "$expected" ]]; then
    ok "$label"
  else
    fail "$label: expected [$expected], got [$actual]"
  fi
}

expect_selection "a root lib change selects its direct and transitive sourcers (3 of 20 shell files), and no unrelated file" \
  "$(printf '%s\n' lib/base.sh scripts/mid-tool.sh scripts/top.sh)" \
  "$(select_after_change lib/base.sh)"

expect_selection "a plugin lib change selects the plugin's shell files and its sourcers in other plugins" \
  "$(printf '%s\n' plugins/p/hooks/h.sh plugins/p/lib/plib.sh plugins/q/x.sh)" \
  "$(select_after_change plugins/p/lib/plib.sh)"

expect_selection "a library change selects an extensionless shell script that sources it, and no other file type" \
  "$(printf '%s\n' lib/launcher.sh tools.d/bin/launch)" \
  "$(select_after_change lib/launcher.sh)"

expect_selection "a plugin lib change selects the plugin's extensionless shell scripts" \
  "$(printf '%s\n' plugins/r/bin/run plugins/r/lib/rlib.sh)" \
  "$(select_after_change plugins/r/lib/rlib.sh)"

git_test_config "$REPO" checkout -q -B renamed-lib "$BASE"
git_test_config "$REPO" mv lib/base.sh lib/renamed.sh
git_test_config "$REPO" commit -q -m rename
expect_selection "a renamed library selects the files that still source its old name" \
  "$(printf '%s\n' lib/base.sh lib/renamed.sh scripts/mid-tool.sh scripts/top.sh)" \
  "$(cd "$REPO" && "$SUT" "$BASE" 2>/dev/null)"

expect_selection "a script no file sources selects only itself" \
  scripts/unrelated.sh \
  "$(select_after_change scripts/unrelated.sh)"

expect_selection "a library whose dependents make 9 of the tree's 20 shell files selects the whole tree" \
  "" \
  "$(select_after_change lib/common.sh)"
if grep -q 'whole tree: 9 of 20 shell files selected' "$TMP_ROOT/stderr"; then
  ok "the whole-tree notice names the selected and total shell file counts"
else
  fail "the whole-tree notice names the selected and total shell file counts: $(cat "$TMP_ROOT/stderr")"
fi

expect_selection "a .shellcheckrc change selects the whole tree" \
  "" \
  "$(select_after_change lib/base.sh .shellcheckrc)"
if grep -q 'whole tree: .shellcheckrc changed' "$TMP_ROOT/stderr"; then
  ok "the whole-tree notice names the path that forced it"
else
  fail "the whole-tree notice names the path that forced it: $(cat "$TMP_ROOT/stderr")"
fi

mkdir -p "$REPO/scripts"
write scripts/select-shell-lint-files.sh '# selector'
git_test_config "$REPO" checkout -q -B with-selector "$BASE"
git_test_config "$REPO" add scripts/select-shell-lint-files.sh
git_test_config "$REPO" commit -q -m selector
expect_selection "a change to the selector itself selects the whole tree" \
  "" \
  "$(cd "$REPO" && "$SUT" "$BASE" 2>/dev/null)"

git_test_config "$REPO" checkout -q -B with-scope-library "$BASE"
mkdir -p "$REPO/scripts/lib"
write scripts/lib/shell-portability-scope.sh '# scope'
git_test_config "$REPO" add scripts/lib/shell-portability-scope.sh
git_test_config "$REPO" commit -q -m scope
expect_selection "a change to the library that decides what a shell script is selects the whole tree" \
  "" \
  "$(cd "$REPO" && "$SUT" "$BASE" 2>/dev/null)"

expect_selection "no diff base selects the whole tree" \
  "" \
  "$(cd "$REPO" && "$SUT" '' 2>/dev/null)"

expect_selection "an unknown diff base selects the whole tree" \
  "" \
  "$(cd "$REPO" && "$SUT" 0000000000000000000000000000000000000000 2>/dev/null)"

test_harness::report
