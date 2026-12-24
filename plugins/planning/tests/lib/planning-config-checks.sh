# shellcheck shell=bash

: "${SETUP:?}" "${WORKROOT:?}" "${FAKE_HOME:?}"

check_file() {
  local label="$1" expected="$2" text="$3" repo out code
  repo="$(mktemp -d "$WORKROOT/repo.XXXXXX")" || exit 2
  git -C "$repo" init -q
  mkdir -p "$repo/docs/conventions"
  printf '%s\n' "$text" >"$repo/docs/conventions/planning.yaml"
  out="$(HOME="$FAKE_HOME" node "$SETUP" --root "$repo" --check 2>&1)"
  code=$?
  if [[ "$code" -ne "$expected" ]] || { [[ "$expected" -eq 1 ]] && ! grep -q '^WARN docs/conventions/planning.yaml: ' <<<"$out"; }; then
    fail "$label (exit $code: $out)"
  else
    ok "$label"
  fi
}

section() { awk -v start="$2" -v stop="$3" 'index($0, start) == 1 { on = 1; print; next } on && index($0, stop) == 1 { exit } on' "$1"; }
