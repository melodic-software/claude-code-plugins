#!/usr/bin/env bash
# shellcheck shell=bash

resolve_root() {
  if [[ -z "$ROOT" ]]; then
    ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || ROOT=""
    [[ -n "$ROOT" ]] || die "not inside a git repository and no --root given"
  fi
  [[ -d "$ROOT" ]] || die "--root '$ROOT' is not a directory"
}

# shellcheck disable=SC2154 # outside-limit: the sourcing script sets CONFIG and ROOT_SCOPES
root_scopes() {
  printf '%s' "$CONFIG" | jq -c -f "$ROOT_SCOPES" 2>/dev/null | tr -d '\r'
}

# shellcheck disable=SC2154 # outside-limit: the sourcing script sets SCOPES
unsafe_scope() {
  printf '%s' "$SCOPES" | jq -r '[.[].unsafe | values][0] // empty' | tr -d '\r'
}
