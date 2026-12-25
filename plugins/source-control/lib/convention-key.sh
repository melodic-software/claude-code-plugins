#!/usr/bin/env bash
# shellcheck shell=bash

CONVENTION_KEY_YAML_REL="config/source-control.yaml"
CONVENTION_KEY_YAML_LEGACY_REL="docs/conventions/source-control.yaml"
CONVENTION_KEY_LOCAL_REL="config/source-control.local.yaml"
CONVENTION_KEY_LOCAL_LEGACY_REL="docs/conventions/source-control.local.yaml"
CONVENTION_KEY_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

convention_key_tracked() {
  git -C "$1" ls-files --error-unmatch -- "$2" >/dev/null 2>&1
}

convention_key_resolve_rel() {
  local root="$1" rel="${2:-}"
  if [[ -z "$rel" ]]; then
    if [[ -f "$root/$CONVENTION_KEY_YAML_REL" ]]; then
      printf '%s' "$CONVENTION_KEY_YAML_REL"
    elif [[ -f "$root/$CONVENTION_KEY_YAML_LEGACY_REL" ]]; then
      printf '%s' "$CONVENTION_KEY_YAML_LEGACY_REL"
    else
      printf '%s' "$CONVENTION_KEY_YAML_REL"
    fi
  elif [[ "$rel" == "$CONVENTION_KEY_LOCAL_REL" || "$rel" == "$CONVENTION_KEY_LOCAL_LEGACY_REL" ]]; then
    if [[ -f "$root/$CONVENTION_KEY_LOCAL_REL" ]]; then
      printf '%s' "$CONVENTION_KEY_LOCAL_REL"
    elif [[ -f "$root/$CONVENTION_KEY_LOCAL_LEGACY_REL" ]]; then
      printf '%s' "$CONVENTION_KEY_LOCAL_LEGACY_REL"
    else
      printf '%s' "$rel"
    fi
  else
    printf '%s' "$rel"
  fi
}

convention_key_records() {
  local rel file text
  rel="$(convention_key_resolve_rel "$1" "${2:-}")"
  file="$1/$rel"
  [[ -f "$file" ]] || return 0
  text="$(<"$file")"
  LC_ALL=C awk -v STRICT=1 -f "$CONVENTION_KEY_DIR/yaml-subset.awk" <<<"$text" 2>/dev/null || return 3
}

convention_key_yaml_value() {
  local records other_yaml_rel="${3:-}"
  records="$(convention_key_records "$1" "$other_yaml_rel")" || return 3
  PCV_KEY="$2" LC_ALL=C awk -F '\t' '$1 == ENVIRON["PCV_KEY"] && !seen++ { print substr($0, length($1) + 2) }' <<<"$records"
}

convention_key_yaml_list() {
  local records
  records="$(convention_key_records "$1" "${3:-}")" || return 3
  PCV_KEY="$2" LC_ALL=C awk -F '\t' 'index($1, ENVIRON["PCV_KEY"] ".") == 1 && substr($1, length(ENVIRON["PCV_KEY"]) + 2) ~ /^[0-9]+$/ { print substr($0, length($1) + 2) }' <<<"$records"
}

convention_key_yaml_has() {
  local root="$1" key="$2" scalar items
  scalar="$(convention_key_yaml_value "$root" "$key")" || return 3
  [[ -z "$scalar" ]] || return 0
  items="$(convention_key_yaml_list "$root" "$key")" || return 3
  [[ -n "$items" ]]
}

convention_key_layer() {
  convention_key_yaml_has "$1" "$2"
  case $? in
    0) echo yaml ;;
    3) return 3 ;;
    *) echo none ;;
  esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  case "${1:-}" in
    layer) convention_key_layer "${2:?root}" "${3:?key}" ;;
    value) convention_key_yaml_value "${2:?root}" "${3:?key}" ;;
    list) convention_key_yaml_list "${2:?root}" "${3:?key}" ;;
    local-value) convention_key_yaml_value "${2:?root}" "${3:?key}" "$CONVENTION_KEY_LOCAL_REL" ;;
    local-list) convention_key_yaml_list "${2:?root}" "${3:?key}" "$CONVENTION_KEY_LOCAL_REL" ;;
    *)
      echo "usage: bash convention-key.sh layer|value|list|local-value|local-list ROOT KEY" >&2
      exit 2
      ;;
  esac
fi
