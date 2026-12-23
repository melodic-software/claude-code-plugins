# shellcheck shell=bash

: "${SETUP:?}" "${WORKROOT:?}" "${FAKE_HOME:?}"

check_file() {
  local label="$1" expected="$2" text="$3" repo code
  repo="$(mktemp -d "$WORKROOT/repo.XXXXXX")" || exit 2
  git -C "$repo" init -q
  mkdir -p "$repo/docs/conventions"
  printf '%s\n' "$text" >"$repo/docs/conventions/planning.yaml"
  HOME="$FAKE_HOME" node "$SETUP" --root "$repo" --check >/dev/null 2>&1
  code=$?
  if [[ "$code" -eq "$expected" ]]; then ok "$label"; else fail "$label (exit $code)"; fi
}

section() { awk -v start="$2" -v stop="$3" 'index($0, start) == 1 { on = 1; print; next } on && index($0, stop) == 1 { exit } on' "$1"; }
