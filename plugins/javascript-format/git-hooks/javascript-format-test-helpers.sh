# shellcheck shell=bash
: "${CHECK:?set by the sourcing suite}"
: "${WORK:?set by the sourcing suite}"
: "${REAL_HOME:?set by the sourcing suite}"
# Empty is allowed: lint.test.sh skips only its real-Biome cases when Biome is absent.
: "${REAL_BIOME?set by the sourcing suite}"

PASS=0
FAIL=0
expect() {
  if [[ "$2" == "$3" ]]; then
    echo "ok: $1"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $1: want [$2] got [$3]" >&2
    FAIL=$((FAIL + 1))
  fi
}

n=0
new_repo() {
  n=$((n + 1))
  REPO="$WORK/r$n"
  git init -q -b main "$REPO"
  git -C "$REPO" config user.name t
  git -C "$REPO" config user.email t@example.invalid
  local cfg='{}'
  [[ -z "${1:-}" ]] || cfg="$1"
  if [[ "$cfg" != NONE ]]; then
    printf '%s\n' "$cfg" >"$REPO/biome.json"
  fi
  printf 'export const seed = 1;\n' >"$REPO/seed.ts"
  git -C "$REPO" add -A
  git -C "$REPO" commit -q -m seed --no-verify
}
record() {
  mkdir -p "$REPO/.claude/ecosystems"
  printf '%s\n' "$1" >"$REPO/.claude/ecosystems/typescript.yaml"
  git -C "$REPO" add .claude/ecosystems/typescript.yaml
  git -C "$REPO" commit -q -m record --no-verify
}
stage() {
  mkdir -p "$(dirname "$REPO/$1")"
  printf '%b' "$2" >"$REPO/$1"
  git -C "$REPO" add -- "$1"
}

check() {
  local repo="$1" out rc
  shift
  out="$(cd "$repo" && PATH="${BIN:?set by the sourcing suite}:$PATH" bash "$CHECK" "$@" 2>"$WORK/stderr")"
  rc=$?
  printf '%s|%s|%s' "$rc" "$out" "$(cat "$WORK/stderr")"
}

write_biome_wrapper() {
  printf '#!/bin/sh\nHOME="%s" PATH="%s" exec "%s" "$@"\n' "$REAL_HOME" "$PATH" "$REAL_BIOME" >"$BIN/biome"
  chmod +x "$BIN/biome"
}
