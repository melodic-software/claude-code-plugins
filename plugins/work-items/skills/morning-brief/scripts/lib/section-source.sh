# shellcheck shell=bash
# Table-driven section-source registry and resolver for morning-brief.sh.
# Owns fixture override selection, live GraphQL/REST transport fallback,
# JSON shape validation, and unreadable reporting for every report section.

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf 'section-source.sh is sourced-only\n' >&2
  exit 2
fi

SECTION_ORDER=()
declare -A SECTION_OVERRIDE=()
declare -A SECTION_GQL_FN=()
declare -A SECTION_REST_FN=()
declare -A SECTION_TYPE=()
declare -A SECTION_REPO_ONLY=()
declare -A SECTION_NO_REPO_FLAG=()
declare -A SECTION_PARSE_ERR=()
declare -A SECTION_REST_MSG=()
declare -A SECTION_DISABLED=()

# shellcheck disable=SC2034  # output variable read by callers of resolve_source/resolve_section
RESOLVED_SOURCE=""

register_section_source() {
  local section="$1" override="$2" gql_fn="$3" rest_fn="$4" expected_type="${5:-array}"
  if [[ -z "${SECTION_TYPE[$section]+x}" ]]; then
    SECTION_ORDER+=("$section")
  fi
  SECTION_OVERRIDE["$section"]="$override"
  SECTION_GQL_FN["$section"]="$gql_fn"
  SECTION_REST_FN["$section"]="$rest_fn"
  SECTION_TYPE["$section"]="$expected_type"
  SECTION_DISABLED["$section"]=0
}

configure_section_live() {
  local section="$1" repo_only="$2" no_repo_flag="$3" parse_err="$4" rest_msg="$5"
  SECTION_REPO_ONLY["$section"]="$repo_only"
  SECTION_NO_REPO_FLAG["$section"]="$no_repo_flag"
  SECTION_PARSE_ERR["$section"]="$parse_err"
  SECTION_REST_MSG["$section"]="$rest_msg"
}

disable_section_live() {
  SECTION_DISABLED["$1"]=1
}

section_needs_live() {
  local section="$1" mode="${SECTION_REPO_ONLY[$1]:-0}"
  [[ "${SECTION_DISABLED[$section]:-0}" == "1" ]] && return 1
  [[ -n "${SECTION_OVERRIDE[$section]:-}" ]] && return 1
  [[ "$mode" == "2" ]] && return 1
  if [[ "$mode" == "1" && -z "${REPO:-}" ]]; then
    return 1
  fi
  return 0
}

any_section_needs_live() {
  local section
  for section in "${SECTION_ORDER[@]}"; do
    section_needs_live "$section" && return 0
  done
  return 1
}

_validate_source_json() {
  local section="$1" src="$2" expected_type="$3" parse_err="$4"
  case "$expected_type" in
    array)
      jq -e 'type == "array"' "$src" >/dev/null 2>&1 || {
        unreadable "$section" "$parse_err"
        return 1
      }
      ;;
    array-or-null)
      local raw
      raw="$(cat "$src")"
      if [[ -z "$raw" || "$raw" == "null" ]]; then
        return 2
      fi
      jq -e 'type == "array"' <<<"$raw" >/dev/null 2>&1 || {
        unreadable "$section" "$parse_err"
        return 1
      }
      ;;
    object)
      jq -e 'type == "object"' "$src" >/dev/null 2>&1 || {
        unreadable "$section" "$parse_err"
        return 1
      }
      ;;
    merged-pages)
      jq -s -e '[ .. | objects | select(has("data")) | .data.repository.pullRequests | objects ] | length > 0' \
        "$src" >/dev/null 2>&1 || {
        unreadable "$section" "$parse_err"
        return 1
      }
      ;;
    any) ;;
    *)
      unreadable "$section" "unknown source type: $expected_type"
      return 1
      ;;
  esac
  return 0
}

# Resolve a section's data source: fixture override or live GQL/REST fetch,
# then validate its expected JSON shape.
# Exit codes:
#   0  resolved; RESOLVED_SOURCE holds the readable file path (or "" for gate-only)
#   1  unreadable; `unreadable <section> <reason>` has already been reported
#   2  nothing to report (no repo resolved, empty/null payload, or live fetcher signaled empty)
resolve_source() {
  local section="$1" override="$2" gql_fn="$3" rest_fn="$4" out="$5"
  local expected_type="${SECTION_TYPE[$section]:-array}"
  local parse_err="${SECTION_PARSE_ERR[$section]:-could not parse the $section data}"
  local rest_msg="${SECTION_REST_MSG[$section]:-$section needs GraphQL, which this session does not serve}"
  local no_repo_flag="${SECTION_NO_REPO_FLAG[$section]:-}"
  local repo_only="${SECTION_REPO_ONLY[$section]:-0}"
  local src="" err="" rc=0
  # shellcheck disable=SC2034  # output variable read by callers of resolve_source/resolve_section
  RESOLVED_SOURCE=""

  if [[ -n "$override" ]]; then
    src="$override"
    if [[ "$expected_type" == "object" || "$expected_type" == "merged-pages" ]]; then
      err="$(body_error "$src")"
      if [[ -n "$err" ]]; then
        unreadable "$section" "$err"
        return 1
      fi
    fi
  else
    if [[ ("$repo_only" == "1" || "$repo_only" == "2") && -z "${REPO:-}" ]]; then
      echo "  (no repo resolved — pass --repo or $no_repo_flag)"
      echo
      return 2
    fi
    if [[ -n "$gql_fn" && -n "$rest_fn" ]]; then
      gql_or_rest "$out" "$gql_fn" "$rest_fn" || {
        unreadable "$section" "${LAST_ERR:-}"
        return 1
      }
      src="$out"
    elif [[ -n "$gql_fn" ]]; then
      if [[ "${TRANSPORT:-gh}" == "rest" ]]; then
        unreadable "$section" "$rest_msg"
        return 1
      fi
      "$gql_fn" "$out"
      rc=$?
      if ((rc == 2)); then
        return 2
      elif ((rc != 0)); then
        graphql_blocked "${LAST_ERR:-}" && TRANSPORT="rest"
        unreadable "$section" "${LAST_ERR:-}"
        return 1
      fi
      src="$out"
    elif [[ -n "$rest_fn" ]]; then
      "$rest_fn" "$out"
      rc=$?
      if ((rc == 2)); then
        return 2
      elif ((rc != 0)); then
        unreadable "$section" "${LAST_ERR:-}"
        return 1
      fi
      src="$out"
    else
      if [[ "${TRANSPORT:-gh}" == "rest" && -n "$rest_msg" ]]; then
        unreadable "$section" "$rest_msg"
        return 1
      fi
      return 0
    fi
  fi

  if [[ -n "$src" && ("$expected_type" != "object" || -n "$override") ]]; then
    _validate_source_json "$section" "$src" "$expected_type" "$parse_err"
    rc=$?
    ((rc == 0)) || return "$rc"
  fi
  # shellcheck disable=SC2034  # output variable read by callers of resolve_source/resolve_section
  RESOLVED_SOURCE="$src"
  return 0
}

resolve_section() {
  local section="$1" out="$2"
  resolve_source "$section" \
    "${SECTION_OVERRIDE[$section]:-}" \
    "${SECTION_GQL_FN[$section]:-}" \
    "${SECTION_REST_FN[$section]:-}" \
    "$out"
}
