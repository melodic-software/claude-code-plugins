# shellcheck shell=bash

REPO=""
DATA_DIR_OVERRIDE=""

err() { printf 'ERROR: %s\n' "$*" >&2; }

check_optarg() {
  [[ -n "${2:-}" && "$2" != -* ]] && return 0
  err "option '$1' requires a non-option argument"
  return 1
}

require_jq() {
  type -P jq >/dev/null 2>&1 || {
    err "jq not found (required)"
    exit 4
  }
}

resolve_data_dir() {
  local base="$DATA_DIR_OVERRIDE"
  if [[ -z "$base" ]]; then
    base="$(own_plugin_data_dir)" || base="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins/data/harness-ops"
  fi
  printf '%s/lanes' "${base%/}"
}

REPO_MARKER_KEY=""
repo_marker_key() {
  if [[ -z "$REPO_MARKER_KEY" ]]; then
    local top
    top="$(git -C "$REPO" rev-parse --show-toplevel 2>/dev/null)" || top=""
    [[ -n "$top" ]] || top="$REPO"
    REPO_MARKER_KEY="$(printf '%s' "$top" | git -C "$REPO" hash-object --stdin 2>/dev/null)"
    [[ -n "$REPO_MARKER_KEY" ]] || REPO_MARKER_KEY="unkeyed"
  fi
  printf '%s' "$REPO_MARKER_KEY"
}
