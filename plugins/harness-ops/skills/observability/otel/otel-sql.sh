# shellcheck shell=bash

# shellcheck disable=SC2154  # OTEL_PROG is set by the sourcing script.
die() {
  printf '%s: %s\n' "$OTEL_PROG" "$1" >&2
  exit 2
}

sql_path() {
  local p="$1"
  if command -v cygpath >/dev/null 2>&1; then p="$(cygpath -m "$p")"; fi
  printf '%s\n' "${p//\'/\'\'}"
}

otel_store_to() {
  local repo_dir="${2:-}" root=""
  if [[ -n "${CC_OTEL_STORE:-}" ]]; then
    printf -v "$1" '%s' "$CC_OTEL_STORE"
    return 0
  fi
  if [[ -n "$repo_dir" ]]; then
    root="$(git -C "$repo_dir" rev-parse --show-toplevel 2>/dev/null | tr -d '\r' || true)"
    if [[ -z "$root" ]]; then
      root="$(cd "$repo_dir" 2>/dev/null && pwd -P)"
    fi
    printf -v "$1" '%s' "${root:-$repo_dir}/.claude/observability/otel"
  else
    root="$(git rev-parse --show-toplevel 2>/dev/null | tr -d '\r' || true)"
    printf -v "$1" '%s' "${root:-$PWD}/.claude/observability/otel"
  fi
}
