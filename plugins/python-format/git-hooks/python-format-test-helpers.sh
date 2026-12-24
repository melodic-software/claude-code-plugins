# shellcheck shell=bash
: "${CHECK:?set by the sourcing suite}" "${WORK:?set by the sourcing suite}"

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
  if [[ "${1:-}" != NONE ]]; then
    printf '%s\n' "${1:-line-length = 88}" >"$REPO/ruff.toml"
  fi
  printf 'seed = 1\n' >"$REPO/seed.py"
  git -C "$REPO" add -A
  git -C "$REPO" commit -q -m seed --no-verify
}
record() {
  mkdir -p "$REPO/.claude/ecosystems"
  printf '%s\n' "$1" >"$REPO/.claude/ecosystems/python.yaml"
  git -C "$REPO" add .claude/ecosystems/python.yaml
  git -C "$REPO" commit -q -m record --no-verify
}

check() {
  local repo="$1" out rc
  shift
  out="$(cd "$repo" && PATH="${BIN:?set by the sourcing suite}:$PATH" bash "$CHECK" "$@" 2>"$WORK/stderr")"
  rc=$?
  printf '%s|%s|%s' "$rc" "$out" "$(cat "$WORK/stderr")"
}
