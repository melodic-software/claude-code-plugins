#!/usr/bin/env bash
# shellcheck shell=bash

_DOTNET_REFERENCES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

dotnet_reference_records() {
  local file="$1"
  [[ -r "$file" ]] || return 0
  awk -v mode=records -f "$_DOTNET_REFERENCES_DIR/dotnet-references.awk" "$file"
}

dotnet_reference_includes() {
  dotnet_reference_records "$1" | awk -F '\t' 'NF >= 2 { print $2 }'
}

dotnet_reference_unmatched_count() {
  local file="$1"
  [[ -r "$file" ]] || {
    printf '0\n'
    return 0
  }
  awk -v mode=count -f "$_DOTNET_REFERENCES_DIR/dotnet-references.awk" "$file"
}

dotnet_project_property() {
  local file="$1"
  [[ -r "$file" ]] || return 0
  awk -v mode=prop -v prop="$2" -f "$_DOTNET_REFERENCES_DIR/dotnet-references.awk" "$file"
}

dotnet_is_test_project() {
  local file="$1" flag
  flag="$(dotnet_project_property "$file" IsTestProject)"
  [[ "${flag,,}" == "true" ]] && return 0
  dotnet_reference_records "$file" | awk -F '\t' '
    $1 == "package" {
      id = tolower($2)
      if (id == "microsoft.net.test.sdk" || id ~ /^(xunit|nunit|mstest|microsoft\.testing\.platform)/) found = 1
    }
    END { exit !found }
  '
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf 'dotnet-references.sh is sourced by collectors; it is not a command.\n' >&2
  exit 2
fi
