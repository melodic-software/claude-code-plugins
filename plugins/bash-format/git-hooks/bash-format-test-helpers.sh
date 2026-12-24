# shellcheck shell=bash
# shellcheck disable=SC2154 # false-positive: CHECK, WORK, REPO and SHEBANG come from the sourcing suite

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

check_on_path() {
  local bin="$1" out
  shift
  out="$(cd "$REPO" && PATH="$bin" bash "$CHECK" "$@" 2>&1)"
  printf '%s|%s' "$?" "$out"
}

link_tools() {
  local dir="$1" t
  shift
  mkdir -p "$dir"
  for t in git bash sh sed awk cat mktemp rm dirname grep tr head "$@"; do
    ln -s "$(real_tool::path "$t")" "$dir/$t"
  done
}

big() {
  local i
  {
    printf '%s\n' "$SHEBANG"
    for ((i = 1; i <= $2; i++)); do printf 'echo %s\n' "$i"; done
    [[ -z "${3:-}" ]] || printf '%s\n' "$3"
  } >"$1"
}

n=0
init_repo() {
  n=$((n + 1))
  REPO="$WORK/r$n"
  git init -q -b main "$REPO"
  git -C "$REPO" config user.name t
  git -C "$REPO" config user.email t@example.invalid
}

seed_repo() {
  printf '#!/usr/bin/env bash\necho seed\n' >"$REPO/seed.sh"
  git -C "$REPO" add -A
  git -C "$REPO" commit -q -m seed --no-verify
}

merge_repo() {
  new_repo
  git -C "$REPO" checkout -q -b side
  printf '%s\nif true; then\n\tcd /tmp\nfi\n' "$SHEBANG" >"$REPO/x.sh"
  git -C "$REPO" add x.sh
  git -C "$REPO" commit -q -m side --no-verify
  git -C "$REPO" checkout -q main
  printf '%s\necho main\n' "$SHEBANG" >"$REPO/main.sh"
  git -C "$REPO" add main.sh
  git -C "$REPO" commit -q -m main --no-verify
  git -C "$REPO" merge -q --no-commit side >/dev/null 2>&1
}
