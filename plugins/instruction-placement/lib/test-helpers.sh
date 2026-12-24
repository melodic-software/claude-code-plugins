# shellcheck shell=bash

FAILED=0
CASE_NUM=0

pass() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'PASS: %s\n' "$1"
}
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  expected: %s\n  actual:   %s\n' "$1" "$2" "$3" >&2
}
assert_eq() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "$2" "$3"; fi
}
assert_contains() {
  if [[ "$2" == *"$3"* ]]; then pass "$1"; else fail "$1" "contains: $3" "$2"; fi
}
assert_not_contains() {
  if [[ "$2" != *"$3"* ]]; then pass "$1"; else fail "$1" "must not contain: $3" "$2"; fi
}
assert_has() {
  if [[ $'\n'"$2"$'\n' == *$'\n'"$3"$'\n'* ]]; then pass "$1"; else fail "$1" "row: $3" "$2"; fi
}
commit_all() {
  git -C "$1" -c user.email=t@example.invalid -c user.name=t add -A >/dev/null 2>&1
  git -C "$1" -c user.email=t@example.invalid -c user.name=t commit -qm "${2:-t}" --no-verify >/dev/null 2>&1
}
new_git_dir() {
  local dir
  dir="$(mktemp -d "${TMP:?}/x.XXXX")" || exit 2
  git -C "$dir" init -q .
  printf '%s' "$dir"
}
rule_file() {
  mkdir -p "$(dirname "$1")"
  printf -- '---\npaths:\n  - "%s"\n---\n\n# %s\n' "$2" "${3:-Rule}" >"$1"
}
raw_rule() {
  mkdir -p "$1/.claude/rules"
  printf '%b' "$3" >"$1/.claude/rules/$2.md"
}
