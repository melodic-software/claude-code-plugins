# shellcheck shell=bash
# shellcheck disable=SC2154 # false-positive: CHECK and WORK come from the sourcing suite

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

check() {
  local repo="$1" out rc
  shift
  out="$(cd "$repo" && bash "$CHECK" "$@" 2>"$WORK/stderr")"
  rc=$?
  printf '%s|%s|%s' "$rc" "$out" "$(cat "$WORK/stderr")"
}

expect_file() {
  expect "$1" "${2}x" "$(
    cat "$3"
    printf x
  )"
}

expect_blob() {
  expect "$1" "${2}x" "$(
    git -C "$REPO" show "$3"
    printf x
  )"
}

n=0
new_repo() {
  local default_cfg='{ "config": { "default": true, "MD013": false } }'
  n=$((n + 1))
  REPO="$WORK/r$n"
  git init -q -b main "$REPO"
  git -C "$REPO" config user.name t
  git -C "$REPO" config user.email t@example.invalid
  if [[ "${1:-}" != NONE ]]; then
    printf '%s\n' "${1:-$default_cfg}" >"$REPO/.markdownlint-cli2.jsonc"
  fi
  printf '# Seed\n' >"$REPO/seed.md"
  git -C "$REPO" add -A
  git -C "$REPO" commit -q -m seed --no-verify
}

approval_marker() { sed -n "s/.*mkdir -p '\([^']*\)'.*/\1/p"; }

approve_config() {
  mkdir -p "$(cd "$REPO" && bash "$1" 2>&1 >/dev/null | approval_marker)"
}

exec_shim() {
  printf '#!/bin/sh\nexec "%s" "$@"\n' "$1" >"$2"
  chmod +x "$2"
}

tool_path_dir() {
  local dir="$1" tool
  shift
  mkdir -p "$dir"
  for tool in "$@"; do
    exec_shim "$(real_tool::path "$tool")" "$dir/$tool"
  done
}
