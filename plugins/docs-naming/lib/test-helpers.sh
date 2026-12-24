# shellcheck shell=bash

FAILED=0
CASES=0

pass() {
  CASES=$((CASES + 1))
  printf 'PASS: %s\n' "$1"
}

fail() {
  CASES=$((CASES + 1))
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  expected: %s\n  actual:   %s\n' "$1" "$2" "$3" >&2
}

assert_eq() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "$2" "$3"; fi
}

assert_contains() {
  case "$2" in
    *"$3"*) pass "$1" ;;
    *) fail "$1" "contains: $3" "$2" ;;
  esac
}

assert_lacks() {
  case "$2" in
    *"$3"*) fail "$1" "does not contain: $3" "$2" ;;
    *) pass "$1" ;;
  esac
}

assert_exits() {
  local label="$1" want="$2"
  shift 2
  "$@" >/dev/null 2>&1
  assert_eq "$label" "$want" "$?"
}

fixture_template() {
  local dir="${TEST_TMPDIR:?}/template/$1"
  [[ -d "$dir" ]] || bash "${BUILD:?}" "$dir" --variant "$1" >/dev/null
}

new_fixture() {
  local variant="${1:-clean}" dest="$TEST_TMPDIR/fx-$CASES-$RANDOM"
  fixture_template "$variant"
  cp -R "$TEST_TMPDIR/template/$variant" "$dest"
  printf '%s' "$dest"
}

crlf_jq_dir() {
  local dir
  dir="$(mktemp -d "$1/crlf-jq.XXXXXX")" || exit 2
  printf '#!/usr/bin/env bash\nREAL=%q\n' "$(command -v jq)" >"$dir/jq"
  cat >>"$dir/jq" <<'EOF'
set -o pipefail
"$REAL" "$@" | sed $'s/$/\r/'
EOF
  chmod +x "$dir/jq"
  printf '%s' "$dir"
}
