#!/usr/bin/env bash
# shellcheck shell=bash

CONVENTION_KEY_YAML_REL="config/source-control.yaml"
CONVENTION_KEY_YAML_LEGACY_REL="docs/conventions/source-control.yaml"
CONVENTION_KEY_LOCAL_REL="config/source-control.local.yaml"
CONVENTION_KEY_LOCAL_LEGACY_REL="docs/conventions/source-control.local.yaml"
CONVENTION_KEY_ORG_REL="docs/conventions/source-control.org.yaml"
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

_convention_key_org_inheritable() {
  case "$1" in
    pr_body_required_sections | babysit_loop_stop_mode | babysit_loop_tier | babysit_loop_grace_window_minutes)
      return 0
      ;;
    *) return 1 ;;
  esac
}

convention_key_standards_repository() {
  local root="$1" repo="" rc=1 records
  if [[ -f "$root/automation.json" && -f "$CONVENTION_KEY_DIR/automation-conventions.sh" ]]; then
    repo="$(
      export AUTOMATION_CONVENTIONS_DIR="$CONVENTION_KEY_DIR"
      # shellcheck source=automation-conventions.sh
      source "$CONVENTION_KEY_DIR/automation-conventions.sh"
      automation_conventions_get_line "$root/automation.json" conventions.standardsRepository
    )" && rc=0 || rc=$?
    if ((rc == 0)); then
      [[ "${repo,,}" != none && "${repo,,}" != false ]] || return 1
      printf '%s' "$repo"
      return 0
    fi
  fi
  records="$(convention_key_records "$root" "")" || return 3
  repo="$(PCV_KEY=standards_repository LC_ALL=C awk -F '\t' '$1 == ENVIRON["PCV_KEY"] && !seen++ { print substr($0, length($1) + 2) }' <<<"$records")"
  [[ -n "$repo" && "${repo,,}" != none && "${repo,,}" != false ]] || return 1
  printf '%s' "$repo"
}

convention_key_org_records() {
  local root="$1" repo org_file text rc=0
  repo="$(convention_key_standards_repository "$root")" || rc=$?
  ((rc == 0)) || return $((rc == 3 ? 3 : 0))
  [[ "$repo" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || return 0
  [[ -f "$CONVENTION_KEY_DIR/standards-checkout.sh" ]] || return 0
  org_file="$(
    # shellcheck source=standards-checkout.sh
    source "$CONVENTION_KEY_DIR/standards-checkout.sh"
    if find_standards_checkout "$root" "$repo" "$CONVENTION_KEY_ORG_REL"; then
      printf '%s/%s' "$STANDARDS_CHECKOUT" "$CONVENTION_KEY_ORG_REL"
    elif [[ -n "${STANDARDS_PROBLEM:-}" ]]; then
      printf 'convention-key: %s\n' "$STANDARDS_PROBLEM" >&2
    fi
  )"
  [[ -n "$org_file" && -f "$org_file" ]] || return 0
  text="$(<"$org_file")"
  LC_ALL=C awk -v STRICT=1 -f "$CONVENTION_KEY_DIR/yaml-subset.awk" <<<"$text" 2>/dev/null || return 3
}

_convention_key_records_value() {
  PCV_KEY="$2" LC_ALL=C awk -F '\t' '$1 == ENVIRON["PCV_KEY"] && !seen++ { print substr($0, length($1) + 2) }' <<<"$1"
}

_convention_key_records_list() {
  PCV_KEY="$2" LC_ALL=C awk -F '\t' 'index($1, ENVIRON["PCV_KEY"] ".") == 1 && substr($1, length(ENVIRON["PCV_KEY"]) + 2) ~ /^[0-9]+$/ { print substr($0, length($1) + 2) }' <<<"$1"
}

_convention_key_records_has() {
  local scalar items
  scalar="$(_convention_key_records_value "$1" "$2")"
  [[ -z "$scalar" ]] || return 0
  items="$(_convention_key_records_list "$1" "$2")"
  [[ -n "$items" ]]
}

convention_key_org_value() {
  local org_records
  _convention_key_org_inheritable "$2" || return 0
  org_records="$(convention_key_org_records "$1")" || return 3
  _convention_key_records_value "$org_records" "$2"
}

convention_key_org_list() {
  local org_records
  _convention_key_org_inheritable "$2" || return 0
  org_records="$(convention_key_org_records "$1")" || return 3
  _convention_key_records_list "$org_records" "$2"
}

convention_key_yaml_value() {
  local records other_yaml_rel="${3:-}" val
  records="$(convention_key_records "$1" "$other_yaml_rel")" || return 3
  val="$(_convention_key_records_value "$records" "$2")"
  if [[ -n "$val" || -n "$other_yaml_rel" ]] || _convention_key_records_has "$records" "$2"; then
    [[ -z "$val" ]] || printf '%s\n' "$val"
    return 0
  fi
  convention_key_org_value "$1" "$2"
}

convention_key_yaml_list() {
  local records other_yaml_rel="${3:-}" items
  records="$(convention_key_records "$1" "$other_yaml_rel")" || return 3
  items="$(_convention_key_records_list "$records" "$2")"
  if [[ -n "$items" || -n "$other_yaml_rel" ]] || _convention_key_records_has "$records" "$2"; then
    [[ -z "$items" ]] || printf '%s\n' "$items"
    return 0
  fi
  convention_key_org_list "$1" "$2"
}

convention_key_yaml_has() {
  local records
  records="$(convention_key_records "$1" "")" || return 3
  _convention_key_records_has "$records" "$2"
}

convention_key_org_has() {
  local org_records
  _convention_key_org_inheritable "$2" || return 1
  org_records="$(convention_key_org_records "$1")" || return 3
  _convention_key_records_has "$org_records" "$2"
}

convention_key_layer() {
  convention_key_yaml_has "$1" "$2"
  case $? in
    0)
      echo yaml
      return 0
      ;;
    3) return 3 ;;
    *) ;;
  esac
  convention_key_org_has "$1" "$2"
  case $? in
    0) echo org ;;
    3) return 3 ;;
    *) echo none ;;
  esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  case "${1:-}" in
    layer) convention_key_layer "${2:?root}" "${3:?key}" ;;
    value) convention_key_yaml_value "${2:?root}" "${3:?key}" ;;
    list) convention_key_yaml_list "${2:?root}" "${3:?key}" ;;
    org-value) convention_key_org_value "${2:?root}" "${3:?key}" ;;
    org-list) convention_key_org_list "${2:?root}" "${3:?key}" ;;
    local-value) convention_key_yaml_value "${2:?root}" "${3:?key}" "$CONVENTION_KEY_LOCAL_REL" ;;
    local-list) convention_key_yaml_list "${2:?root}" "${3:?key}" "$CONVENTION_KEY_LOCAL_REL" ;;
    *)
      echo "usage: bash convention-key.sh layer|value|list|org-value|org-list|local-value|local-list ROOT KEY" >&2
      exit 2
      ;;
  esac
fi
