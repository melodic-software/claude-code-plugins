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
    *) fail "$1" "expected to contain: $3 in: $2" ;;
  esac
}
assert_not_contains() {
  case "$2" in
    *"$3"*) fail "$1" "unexpected substring: $3" ;;
    *) pass "$1" ;;
  esac
}

assert_cmd_exit() {
  local label="$1" want="$2" rc=0
  shift 2
  "$@" >/dev/null 2>&1 || rc=$?
  assert_exit "$label" "$want" "$rc"
}
assert_help() {
  local out rc=0
  out=$(bash "$1" --help) || rc=$?
  assert_exit "--help exits 0" 0 "$rc"
  assert_contains "--help prints usage" "$out" "Usage:"
}

HANDOFF_SCHEMA="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)/docs/contracts/candidate-handoff/candidate-handoff.schema.json"
HANDOFF_VALIDATOR=""
assert_handoff_valid() {
  local file="$TEST_TMPDIR/handoff-$CASE_NUM.json" out
  printf '%s\n' "$2" >"$file"
  if [[ -z "$HANDOFF_VALIDATOR" ]]; then
    if command -v check-jsonschema >/dev/null 2>&1; then
      HANDOFF_VALIDATOR=cli
    elif python3 -I -c 'import jsonschema' >/dev/null 2>&1; then
      HANDOFF_VALIDATOR=python
    else
      HANDOFF_VALIDATOR=none
    fi
  fi
  if [[ "$HANDOFF_VALIDATOR" == cli ]]; then
    out="$(check-jsonschema --schemafile "$HANDOFF_SCHEMA" "$file" 2>&1)" || {
      fail "$1" "$out"
      return
    }
  elif [[ "$HANDOFF_VALIDATOR" == python ]]; then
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
  (
    cd "$1" && git init -q &&
      git config user.email "test@example.com" &&
      git config user.name "test" &&
      git config commit.gpgsign false &&
      git config tag.gpgsign false &&
      git config core.hooksPath /dev/null &&
      git commit -q --allow-empty -m init
  ) || {
    printf 'FAIL: fixture repo setup failed: %s\n' "$1" >&2
    exit 1
  }
}

commit_all() {
  (cd "$1" && git add -A && git commit -q -m "${2:-fixture}") || {
    printf 'FAIL: fixture commit failed in %s\n' "$1" >&2
    exit 1
  }
}

path_slug() { (cygpath -w "$1" 2>/dev/null || printf '%s' "$1") | sed 's/[^a-zA-Z0-9]/-/g'; }

mem_dir_for() {
  local root dir
  root=$(cd "$2" && git rev-parse --show-toplevel 2>/dev/null | tr -d '\r')
  dir="$1/.claude/projects/$(path_slug "$root")/memory"
  mkdir -p "$dir"
  printf '%s' "$dir"
}

report_and_exit() {
  if [[ "$FAILED" -eq 0 ]]; then
    printf '\nAll %d checks passed.\n' "$CASE_NUM"
    exit 0
  fi
  printf '\n%d/%d checks failed.\n' "$FAILED" "$CASE_NUM" >&2
  exit 1
}
