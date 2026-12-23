# shellcheck shell=bash

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf 'scripts/lib/skill-budget-test.sh is sourced-only\n' >&2
  exit 2
fi

if [[ -n "${SKILL_BUDGET_TEST_SOURCED:-}" ]]; then
  return 0
fi
SKILL_BUDGET_TEST_SOURCED=1

_skill_budget_lib_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || return 2
# shellcheck source=test-harness.sh
. "$_skill_budget_lib_dir/test-harness.sh" || return 2

: "${ROOT:=$(cd "$_skill_budget_lib_dir/../.." && pwd)}"

check_budget() {
  local rel="$1" max_bytes="$2"
  local path="$ROOT/$rel"
  if [[ ! -f "$path" ]]; then
    bad "$rel exists" "missing $path"
    return
  fi
  local bytes
  bytes="$(wc -c <"$path" | tr -d '[:space:]')"
  if ((bytes <= max_bytes)); then
    ok "$rel (${bytes} B <= ${max_bytes} B)"
  else
    bad "$rel ceiling" "${bytes} B > ${max_bytes} B"
  fi
}

check_contains() {
  local rel="$1" needle="$2" label="$3"
  local path="$ROOT/$rel"
  if [[ ! -f "$path" ]]; then
    bad "$rel missing $label" "missing $path"
    return
  fi
  if grep -Fq -- "$needle" "$path"; then
    ok "$rel keeps $label"
  else
    bad "$rel missing $label" "expected substring: $needle"
  fi
}
