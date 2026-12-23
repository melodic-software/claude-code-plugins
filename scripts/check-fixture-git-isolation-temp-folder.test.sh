#!/usr/bin/env bash
# test-scope: scripts/check-fixture-git-isolation.sh scripts/lib/fixture-git-isolation-scan.awk
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=test-git-helpers.sh
. "$SCRIPT_DIR/test-git-helpers.sh" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SCRIPT_DIR/lib/test-harness.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

tree=""
new_tree() {
  tree="$(mktemp -d "$TMP/tree.XXXXXX")" || exit 2
  mkdir -p "$tree/scripts/lib"
  cp "$SCRIPT_DIR/check-fixture-git-isolation.sh" "$tree/scripts/"
  cp "$SCRIPT_DIR/lib/read-list.sh" "$SCRIPT_DIR/lib/fixture-git-isolation-scan.awk" "$tree/scripts/lib/"
  git_init_test_repo "$tree" || exit 2
}

run_check() {
  git_test_config "$tree" add -A
  out="$(bash "$tree/scripts/check-fixture-git-isolation.sh" 2>&1)"
  rc=$?
}

run_case() {
  new_tree
  {
    printf '%s\n' 'unset GIT_DIR GIT_WORK_TREE GIT_CONFIG; export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1'
    cat
  } >"$tree/case.test.sh"
  run_check
}

with_git() {
  cat
  cat <<'SH'
git -C "$repo" init -q
git -C "$repo" config user.email test@example.com
SH
}

flagged() {
  local label="$1" finding
  IFS= read -r finding
  run_case
  if [[ $rc -eq 1 && "$out" == *"  case.test.sh:$finding"$'\n'* ]]; then
    ok "flagged: $label"
  else
    fail "should be flagged: $label (rc=$rc): $out"
  fi
}

clean() {
  local label="$1"
  run_case
  if [[ $rc -eq 0 ]]; then ok "clean: $label"; else fail "should be clean: $label (rc=$rc): $out"; fi
}

flagged 'unchecked mktemp -d' < <(
  with_git <<'SH'
2: repo=$(mktemp -d)
repo="$(mktemp -d)"
SH
)
flagged 'set -e alone' < <(
  with_git <<'SH'
3: repo=$(mktemp -d)
set -euo pipefail
repo="$(mktemp -d)"
SH
)
flagged 'a commit without an identity' <<'SH'
2: repo=$(mktemp -d)
repo="$(mktemp -d)"
git -C "$repo" commit -qm seed
SH
for guard in 'true' ':' 'repo=""' 'return 1'; do
  flagged "|| $guard" < <(
    with_git <<SH
2: repo=\$(mktemp -d)
repo="\$(mktemp -d)" || $guard
SH
  )
done
flagged '&& without an exit' < <(
  with_git <<'SH'
2: repo=$(mktemp -d)
repo="$(mktemp -d)" && touch "$repo/file"
SH
)
flagged 'local hides the failure' <<'SH'
3: repo=$(mktemp -d)
new_repo() {
  local repo="$(mktemp -d)" || exit 2
  git -C "$repo" init -q
}
SH
flagged 'a block that does not end the suite' < <(
  with_git <<'SH'
2: repo=$(mktemp -d)
repo="$(mktemp -d)" || {
  echo 'no folder'
}
SH
)
flagged 'cd into the result' < <(
  with_git <<'SH'
2: $(mktemp -d)
repo="$(cd "$(mktemp -d)" && pwd -P)" || exit 2
SH
)
flagged 'the result as an argument' < <(
  with_git <<'SH'
2: $(mktemp -d)
prepare "$(mktemp -d)"
SH
)
flagged 'after quoted text that looks like a heredoc' < <(
  with_git <<'SH'
6: repo=$(mktemp -d)
run "git commit -m \"\$(cat <<'END'\""
run $'cat <<A; x=\'\ncat <<B'
for cmd in "gh issue create --body-file - <<'DONE'
body"; do run "$cmd"; done
repo="$(mktemp -d)"
SH
)
flagged 'cd into the result, also without git in the suite' <<'SH'
2: $(mktemp -d)
TMP="$(cd "$(mktemp -d)" && pwd -P)" || exit 2
trap 'rm -rf "$TMP"' EXIT
SH
flagged 'unchecked capture of a function that prints the folder' <<'SH'
8: repo=$(new_repo)
new_repo() {
  local repo
  repo="$(mktemp -d)" || exit 2
  git -C "$repo" init -q
  printf '%s\n' "$repo"
}
repo="$(new_repo)"
SH
flagged 'a function that prints the folder on a line with another redirect' <<'SH'
7: repo=$(native_dir)
native_dir() {
  local d
  d="$(mktemp -d)" || exit 2
  if command -v cygpath >/dev/null 2>&1; then cygpath -m "$d"; else printf '%s' "$d"; fi
}
repo="$(native_dir)"
git -C "$repo" init -q
SH
flagged 'unchecked read from such a function' <<'SH'
8: $(new_repo)
new_repo() {
  local repo
  repo="$(mktemp -d)" || exit 2
  git -C "$repo" init -q
  printf '%s\n' "$repo"
}
read -r repo < <(new_repo)
SH
flagged 'a function that prints a folder from another function' <<'SH'
12: repo=$(outer)
new_repo() {
  local repo
  repo="$(mktemp -d)" || exit 2
  git -C "$repo" init -q
  printf '%s\n' "$repo"
}
outer() {
  local inner="" path
  inner="$(new_repo)" || exit 2; path="$inner/sub"; printf '%s' "$path"
}
repo="$(outer)"
SH

clean 'guarded folders and captures' <<'SH'
stop() {
  echo "$1" >&2
  exit 2
}
new_repo() {
  local repo
  repo="$(mktemp -d)" || exit 2
  git -C "$repo" init -q
  printf '%s\n' "$repo"
}
repo="$(mktemp -d)" || exit 2
repo="$(mktemp -d)/repo" || exit 2
repo="$(mktemp -d)" || stop 'no folder'
repo="$(mktemp -d)" || {
  echo 'no folder' >&2
  exit 2
}
if ! repo="$(mktemp -d)"; then
  exit 2
fi
repo="$(new_repo)" || exit 2
read -r repo < <(new_repo) || exit 2
repo="$(new_repo 'one #
two (')" || exit 2
SH
clean 'a suite without git fixtures' <<'SH'
dir="$(mktemp -d)"
touch "$dir/file"
SH
clean 'fixture text in a heredoc' <<'SH'
repo="$(mktemp -d)" || exit 2
git -C "$repo" init -q
cat >"$repo/x.sh" <<'INNER'
d="$(mktemp -d)"
INNER
SH

new_tree
mkdir -p "$tree/lib" "$tree/other"
cat >"$tree/lib/helpers.sh" <<'SH'
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
new_repo() {
  local repo
  repo="$(mktemp -d)" || exit 2
  git -C "$repo" init -q
  printf '%s\n' "$repo"
}
SH
printf '%s\n' 'new_repo() { echo fixed; }' >"$tree/other/helpers.sh"
cat >"$tree/lib/near.test.sh" <<'SH'
. "$(dirname "$0")/helpers.sh"
repo="$(new_repo)"
SH
cp "$tree/lib/near.test.sh" "$tree/other/far.test.sh"
run_check
if [[ $rc -eq 1 && "$out" == *"lib/near.test.sh:2: repo="* && "$out" != *far.test.sh* ]]; then
  ok "a function from the sourced helper counts; one with the same name in another helper does not"
else
  fail "sourced helper: rc=$rc out='$out'"
fi

flagged 'a declared scope does not switch the rule off' < <(
  with_git <<'SH'
3: repo=$(mktemp -d)
# fixture-isolation-scope: reads the host config
repo="$(mktemp -d)"
SH
)
if [[ "$out" == *'Fix: end the suite where the path is assigned'* && "$out" == *'Not a fix:'* ]]; then
  ok "the message gives the fix and what is not a fix"
else
  fail "message: $out"
fi

test_harness::report
