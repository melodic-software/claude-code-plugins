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

# shellcheck disable=SC2154  # SCRIPT_DIR and OTEL_DIR are set by the sourcing script.
otel_query() {
  CC_OTEL_STORE="$SCRIPT_DIR/.no-store" duckdb -list -noheader -separator $'\t' -nullvalue '' \
    -init "$(sql_path "$OTEL_DIR/cc-otel.sql")" -c "$1" | tr -d '\r'
}

otel_repo_root() {
  local repo_dir="${1:-}" root=""
  if [[ -n "$repo_dir" ]]; then
    root="$(git -C "$repo_dir" rev-parse --show-toplevel 2>/dev/null | tr -d '\r' || true)"
    if [[ -z "$root" ]]; then
      root="$(cd "$repo_dir" 2>/dev/null && pwd -P)"
    fi
    printf '%s\n' "${root:-$repo_dir}"
  else
    root="$(git rev-parse --show-toplevel 2>/dev/null | tr -d '\r' || true)"
    printf '%s\n' "${root:-$PWD}"
  fi
}

otel_store_to() {
  if [[ -n "${CC_OTEL_STORE:-}" ]]; then
    printf -v "$1" '%s' "$CC_OTEL_STORE"
  else
    printf -v "$1" '%s' "$(otel_repo_root "${2:-}")/.claude/observability/otel"
  fi
}
