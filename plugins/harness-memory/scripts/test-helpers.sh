# shellcheck shell=bash

TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

FAILED=0
CASE_NUM=0

pass() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'PASS: %s\n' "$1"
}
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  detail: %s\n' "$1" "$2" >&2
}
assert_eq() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "expected: $2, actual: $3"; fi
}
assert_exit() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "expected exit $2, got $3"; fi
}
assert_contains() {
  case "$2" in
    *"$3"*) pass "$1" ;;
    *) fail "$1" "expected to contain: $3" ;;
  esac
}
assert_not_contains() {
  case "$2" in
    *"$3"*) fail "$1" "unexpected substring: $3" ;;
    *) pass "$1" ;;
  esac
}

HANDOFF_SCHEMA="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)/docs/contracts/candidate-handoff/candidate-handoff.schema.json"
assert_handoff_valid() {
  local file="$TEST_TMPDIR/handoff-$CASE_NUM.json" out
  printf '%s\n' "$2" >"$file"
  if command -v check-jsonschema >/dev/null 2>&1; then
    out="$(check-jsonschema --schemafile "$HANDOFF_SCHEMA" "$file" 2>&1)" || {
      fail "$1" "$out"
      return
    }
  elif python3 -I -c 'import jsonschema' >/dev/null 2>&1; then
    out="$(python3 -I -c 'import json, sys
from jsonschema import Draft202012Validator as V
V(json.load(open(sys.argv[1]))).validate(json.load(open(sys.argv[2])))' "$HANDOFF_SCHEMA" "$file" 2>&1)" || {
      fail "$1" "$out"
      return
    }
  else
    pass "$1 (skipped: no JSON Schema validator on PATH)"
    return
  fi
  pass "$1"
}

make_repo() {
  unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE GIT_COMMON_DIR GIT_CONFIG
  mkdir -p "$1"
  (cd "$1" && git init -q && git config user.email "test@example.com" && git config user.name "test" && git commit -q --allow-empty -m init)
}

report_and_exit() {
  if [[ "$FAILED" -eq 0 ]]; then
    printf '\nAll %d checks passed.\n' "$CASE_NUM"
    exit 0
  fi
  printf '\n%d/%d checks failed.\n' "$FAILED" "$CASE_NUM" >&2
  exit 1
}
