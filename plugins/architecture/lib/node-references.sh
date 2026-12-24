#!/usr/bin/env bash
# shellcheck shell=bash

_NODE_REFERENCES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

node_manifest_records() {
  local file="$1"
  [[ -r "$file" ]] || return 0
  awk -f "$_NODE_REFERENCES_DIR/node-manifest.awk" "$file"
}

node_pnpm_workspace_records() {
  local file="$1"
  [[ -r "$file" ]] || return 0
  awk -f "$_NODE_REFERENCES_DIR/pnpm-workspace.awk" "$file"
}

node_glob_regex() {
  awk -v g="$1" '
    BEGIN {
      sub(/^\.\//, "", g)
      sub(/\/+$/, "", g)
      if (g == "" || g ~ /[^A-Za-z0-9_.@\/*?-]/ || g ~ /^\//) exit 1
      out = "^"
      n = length(g)
      i = 1
      while (i <= n) {
        c = substr(g, i, 1)
        if (substr(g, i, 2) == "**") {
          if (substr(g, i + 2, 1) == "/") { out = out "(.*/)?"; i += 3 } else { out = out ".*"; i += 2 }
        } else if (c == "*") { out = out "[^/]*"; i++ }
        else if (c == "?") { out = out "[^/]"; i++ }
        else if (c == ".") { out = out "\\."; i++ }
        else { out = out c; i++ }
      }
      print out "$"
    }
  '
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf 'node-references.sh is sourced by collectors; it is not a command.\n' >&2
  exit 2
fi
