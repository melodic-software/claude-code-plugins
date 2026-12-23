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

ENVIRONMENT='unset GIT_DIR GIT_WORK_TREE GIT_CONFIG; export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1'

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
  out="$(env "$@" bash "$tree/scripts/check-fixture-git-isolation.sh" 2>&1)"
  rc=$?
}

labels=()
findings=()
add_case() {
  labels+=("$1")
  findings+=("$2")
  {
    printf '%s\n' "$ENVIRONMENT"
    cat
  } >"$tree/case-${#labels[@]}.test.sh"
}

flagged() {
  local finding
  IFS= read -r finding
  add_case "$1" "$finding"
}

clean() { add_case "$1" ''; }

with_git() {
  cat
  cat <<'SH'
git -C "$repo" init -q
git -C "$repo" config user.email test@example.com
SH
}

with_new_repo() {
  cat <<'SH'
new_repo() {
  local repo
  repo="$(mktemp -d)" || exit 2
  git -C "$repo" init -q
  printf '%s\n' "$repo"
}
SH
  cat
}

flagged_lines() {
  local source
  while IFS= read -r source; do
    add_case "$source" "$2" < <("$1" <<<"$source")
  done
}

assert_cases() {
  local i found
  for i in "${!labels[@]}"; do
    found="$(grep -oE "^  case-$((i + 1))\.test\.sh:.*" <<<"$out")"
    found="${found#*.test.sh:}"
    if [[ "$found" == "${findings[i]}" ]]; then
      ok "${findings[i]:+flagged: }${labels[i]}"
    else
      fail "${labels[i]}: expected '${findings[i]:-no finding}', got '${found:-no finding}'"
    fi
  done
}

new_tree

flagged_lines with_git "2: repo=\$(mktemp -d)" <<'SH'
repo="$(mktemp -d)"
repo=`mktemp -d`
repo="$(env TMPDIR=/tmp mktemp -d)"
repo="$(/usr/bin/mktemp -d)"
repo="$(umask 077 && mktemp -d)"
repo="$(mktemp -d)" && touch "$repo/file"
repo="$(mktemp -d)" || true
repo="$(mktemp -d)" || :
repo="$(mktemp -d)" || repo=""
repo="$(mktemp -d)" || return 1
repo="$(mktemp -d)" || (exit 2)
repo="$(mktemp -d)" || echo "will exit now"
repo="$(mktemp -d)" || { echo "no folder; exit 2"; }
repo="$(mktemp -d)" || { [[ -n "${CI:-}" ]] && exit 2; }
repo="$(mktemp -d)" || { if [[ -n "${CI:-}" ]]; then exit 2; fi; }
repo="$(mktemp -d || true)" || exit 2
repo="$(mktemp -d 2>/dev/null || echo "")" || exit 2
repo="$(mktemp -d; echo)" || exit 2
repo="$(mktemp -d | head -n 1)" || exit 2
repo="$(mktemp -d)$(suffix)" || exit 2
if ! repo="$(mktemp -d)"; then :; fi
if ! repo="$(mktemp -d)"; then fail "no folder, exit 2"; fi
if ! repo="$(mktemp -d)"; then fail "no folder"; else exit 2; fi
if ! repo="$(mktemp -d)"; then if [[ -n "${CI:-}" ]]; then exit 2; fi; fi
if repo="$(mktemp -d)"; then touch "$repo/file"; fi
SH
flagged_lines with_git "2: \$(mktemp -d)" <<'SH'
prepare "$(mktemp -d)"
repo="$(cd "$(mktemp -d)" && pwd -P)" || exit 2
SH
flagged_lines with_new_repo "8: repo=\$(new_repo)" <<'SH'
repo="$(new_repo)"
repo=`new_repo`
repo="$(new_repo || true)" || exit 2
SH
flagged_lines with_new_repo "8: \$(new_repo)" <<'SH'
read -r repo < <(new_repo)
read -r repo <<<"$(new_repo)" || exit 2
SH

flagged 'a helper that prints a folder it read from another helper' <<'SH'
12: repo=$(clone_of)
new_repo() {
  repo="$(mktemp -d)" || exit 2
  printf '%s\t%s\n' "$repo" origin
}
clone_of() {
  local repo
  IFS=$'\t' read -r repo _ < <(new_repo) || exit 2
  git -C "$repo" init -q
  printf '%s' "$repo"
}
repo="$(clone_of)"
SH

flagged 'set -e alone' <<'SH'
3: repo=$(mktemp -d)
set -euo pipefail
repo="$(mktemp -d)"
git -C "$repo" init -q
SH
flagged 'a folder that only later git commands use' <<'SH'
2: repo=$(mktemp -d)
repo="$(mktemp -d)"
git -C "$repo" add -A
git -C "$repo" config commit.gpgsign false
git -C "$repo" remote add origin /x
SH
flagged 'a wrapped line without an exit' <<'SH'
2: repo=$(mktemp -d)
repo="$(mktemp -d)" ||
  echo 'no folder'
git -C "$repo" init -q
SH
flagged 'local hides the failure' <<'SH'
3: repo=$(mktemp -d)
new_repo() {
  local repo="$(mktemp -d)" || exit 2
  git -C "$repo" init -q
}
SH
flagged 'a block that does not end the suite' <<'SH'
2: repo=$(mktemp -d)
repo="$(mktemp -d)" || {
  echo 'no folder'
}
git -C "$repo" init -q
exit 2
SH
flagged 'a handler that only names exit' <<'SH'
3: repo=$(mktemp -d)
stop() { echo "$1: will exit now"; }
repo="$(mktemp -d)" || stop 'no folder'
git -C "$repo" init -q
SH
flagged 'after quoted text that looks like a heredoc' <<'SH'
6: repo=$(mktemp -d)
run "git commit -m \"\$(cat <<'END'\""
run $'cat <<A; x=\'\ncat <<B'
for cmd in "gh issue create --body-file - <<'DONE'
body"; do run "$cmd"; done
repo="$(mktemp -d)"
git -C "$repo" init -q
SH
flagged 'after a shift, which opens no heredoc' <<'SH'
6: repo=$(mktemp -d)
mask=$((mask & ((1 << bits) - 1)))
((flags = 1 << i))
x="${x#'}'}${y//[$'\r\n']/ }${z:-it's}"
trap 'rm -rf "$repo"' EXIT
repo="$(mktemp -d)"
git -C "$repo" init -q
SH

clean 'a heredoc that opens where a quote from an earlier line ends' <<'SH'
python3 -c 'import sys
print(sys.stdin.read())' <<EOF
repo="$(mktemp -d)"
git -C "$repo" init -q
EOF
printf '%s' "one
two" - <<EOF
repo="$(mktemp -d)"
git -C "$repo" init -q
EOF
SH

flagged 'cd into the result, also without git in the suite' <<'SH'
2: $(mktemp -d)
TMP="$(cd "$(mktemp -d)" && pwd -P)" || exit 2
trap 'rm -rf "$TMP"' EXIT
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
flagged 'a function that calls such a function' <<'SH'
4: repo=$(outer)
new_dir() { mktemp -d; }
outer() { new_dir "$@"; }
repo="$(outer)"
git -C "$repo" init -q
SH
flagged 'a declared scope does not switch the rule off' <<'SH'
3: repo=$(mktemp -d)
# fixture-isolation-scope: reads the host config
repo="$(mktemp -d)"
git -C "$repo" init -q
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
repo=`mktemp -d` || exit 2
repo="$(env TMPDIR=/tmp mktemp -d)/my repo" || exit 2
repo="$(mktemp -d || mktemp -d -t repo)" || exit 2
repo="$(mktemp -d 2>/dev/null || exit 2)" || exit 2
repo="$(mktemp -d)" && [[ -d "$repo" ]] || exit 2
repo="$(mktemp -d)" || stop 'no folder'
repo="$(mktemp -d "${TMPDIR:-/tmp}/a-long-prefix.XXXXXX")" || # the reason
  exit 2
repo="$(mktemp -d)" || {
  echo 'no folder' >&2
  exit 2
}
repo="$(mktemp -d)" || { echo 'no folder' >&2; stop 'no folder'; }
if ! repo="$(mktemp -d)"; then
  if [[ -n "${CI:-}" ]]; then echo 'no folder' >&2; fi
  exit 2
fi
if ! repo="$(mktemp -d)" || ! other="$(mktemp -d)" || [[ ! -d "$repo" ]]; then
  stop 'no folder'
fi
repo="$(new_repo)" || exit 2
read -r repo < <(new_repo) || exit 2
repo="$(new_repo 'one #
two (')" || exit 2
SH
clean 'a suite without git' <<'SH'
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

run_check
assert_cases
if [[ $rc -eq 1 && "$out" == *'Fix: end the suite where the path is assigned'* && "$out" == *'Not a fix:'* ]]; then
  ok "the message gives the fix and what is not a fix"
else
  fail "message: rc=$rc out='$out'"
fi

new_tree
labels=() findings=()
mkdir -p "$tree/lib" "$tree/other" "$tree/hooks"
{
  printf '%s\n' "$ENVIRONMENT"
  cat <<'SH'
new_repo() {
  local repo
  repo="$(mktemp -d)" || return 1
  git -C "$repo" init -q
  printf '%s\n' "$repo"
}
setup_repo() { git -C "$1" init -q; }
SH
} >"$tree/lib/helpers.sh"
cat >"$tree/lib/roots.sh" <<'SH'
REPO="$(new_repo)"
SH
cat >"$tree/lib/out-variable.sh" <<'SH'
build_repo() {
  local -n out="$1"
  local root
  root="$(mktemp -d)" || return 1
  out="$root"
}
build_global() {
  REPO="$(mktemp -d)" || return 1
}
SH
cat >"$tree/hooks/shipped.sh" <<'SH'
make_cache() {
  CACHE="$(mktemp -d)" || return 1
}
SH
cat >"$tree/hooks/hook.sh" <<'SH'
. "$(dirname "$0")/shipped.sh"
SH
printf '%s\n' 'new_repo() { echo fixed; }' >"$tree/other/helpers.sh"
cat >"$tree/lib/near.test.sh" <<'SH'
. "$(dirname "$0")/helpers.sh"
. "$(dirname "$0")/roots.sh"
. "$(dirname "$0")/out-variable.sh"
. "$(dirname "$0")/../hooks/shipped.sh"
repo="$(new_repo)"
SH
cat >"$tree/lib/setup.test.sh" <<'SH'
. "$(dirname "$0")/helpers.sh"
repo="$(mktemp -d)"
setup_repo "$repo"
SH
cat >"$tree/other/far.test.sh" <<'SH'
. "$(dirname "$0")/helpers.sh"
repo="$(new_repo)"
SH
run_check
while IFS='|' read -r finding label; do
  if [[ "$out" == *"  $finding"$'\n'* ]]; then ok "flagged: $label"; else fail "should be flagged: $label: $out"; fi
done <<'SH'
lib/near.test.sh:5: repo=$(new_repo)|a function from the sourced helper
lib/roots.sh:1: REPO=$(new_repo)|a helper that calls a function of the helper next to it
lib/out-variable.sh:4: root=$(mktemp -d)|a helper that returns and leaves the output variable empty
lib/out-variable.sh:8: REPO=$(mktemp -d)|a helper that returns and leaves a global variable empty
lib/setup.test.sh:2: repo=$(mktemp -d)|a folder that only a sourced helper gives to git
SH
while IFS='|' read -r file label; do
  if [[ "$out" == *"$file:"* ]]; then fail "should be clean: $label: $out"; else ok "clean: $label"; fi
done <<'SH'
lib/helpers.sh|a helper that returns and prints nothing
hooks/shipped.sh|code that shipped scripts also source may return
far.test.sh|a function with the same name in another helper
SH

plain="$out"
run_check GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=grep.lineNumber GIT_CONFIG_VALUE_0=true \
  GIT_CONFIG_KEY_1=color.grep GIT_CONFIG_VALUE_1=always
if [[ "$out" == "$plain" ]]; then ok "the user's git grep settings change nothing"; else fail "git grep settings: $out"; fi

test_harness::report
