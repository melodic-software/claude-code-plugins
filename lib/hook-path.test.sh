#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=hook-path.sh
source "$LIB_DIR/hook-path.sh"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
WORK="$(cd -P "$WORK" && pwd)"

PASS=0
FAIL=0
ok() {
  PASS=$((PASS + 1))
  printf 'ok: %s\n' "$1"
}
fail() {
  FAIL=$((FAIL + 1))
  printf 'FAIL: %s\n' "$*" >&2
}

np="" dn="" dn_plain="" phys="" real_phys="" cached="" rel="" rel_out="" hit=""
hook::normalize_path_to np 'a\x\c'
if [[ "$np" == "a/x/c" ]]; then ok "normalize_path_to converts backslashes"; else fail "normalize_path_to: $np"; fi

hook::dirname_to dn "/a/b/c.sh"
hook::dirname_to dn_plain "plain.sh"
if [[ "$dn" == "/a/b" && "$dn_plain" == "." ]]; then ok "dirname_to handles rooted and bare names"; else fail "dirname_to: $dn / $dn_plain"; fi

mkdir -p "$WORK/real/sub"
ln -s "$WORK/real" "$WORK/link"
hook::physical_path_to phys "$WORK/link/sub"
hook::physical_path_to real_phys "$WORK/real/sub"
if [[ "$phys" == "$real_phys" && "$HOOK_PHYSICAL_PATH_UNRESOLVED" -eq 0 ]]; then
  ok "physical_path_to resolves symlinked directory"
else
  fail "physical_path_to: got '$phys', want '$real_phys'"
fi

hook::_physical_prime "$WORK/real" "$WORK/real/sub"
hook::_physical_cached_to cached "$WORK/real/sub"
if [[ "$cached" == "$real_phys" ]]; then ok "_physical_prime and _physical_cached_to return physical path"; else fail "_physical_cached_to: $cached"; fi

hook::repo_relative_path_to rel "$WORK/real/sub/file.sh" "$WORK/real/"
if [[ "$rel" == "sub/file.sh" && "$HOOK_REPO_RELATIVE_DEGRADED" -eq 0 ]]; then
  ok "repo_relative_path_to strips trailing slash root"
else
  fail "repo_relative_path_to: rel=$rel degraded=$HOOK_REPO_RELATIVE_DEGRADED"
fi

hook::repo_relative_path_to rel_out "/outside/dir/file.sh" "$WORK/real"
if [[ "$rel_out" == "file.sh" && "$HOOK_REPO_RELATIVE_DEGRADED" -eq 1 ]]; then
  ok "repo_relative_path_to degrades outside root"
else
  fail "repo_relative_path_to outside: rel=$rel_out degraded=$HOOK_REPO_RELATIVE_DEGRADED"
fi

if hook::path_matches "/a/b/foo.sh" "*.py" "*.sh" && ! hook::path_matches "/a/b/foo.txt" "*.py" "*.sh"; then
  ok "path_matches matches glob list"
else
  fail "path_matches failed"
fi

mkdir -p "$WORK/walk/a/b"
has_walk_a() { [[ "$1" == "$WORK/walk/a" ]]; }
hook::walk_up_to hit "$WORK/walk/a/b" "$WORK/walk" has_walk_a
if [[ "$hit" == "$WORK/walk/a" ]]; then ok "walk_up_to stops at predicate match"; else fail "walk_up_to: $hit"; fi

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
((FAIL == 0))
