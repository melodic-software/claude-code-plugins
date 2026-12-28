# shellcheck shell=bash

ERR_FILE="${ERR_FILE:-}"
LAST_ERR="${LAST_ERR:-}"
TRANSPORT="${TRANSPORT:-gh}"

first_error_line() {
  local out="$1" err="$2" line=""
  line="$(grep -m1 -v '^[[:space:]]*$' "$err" 2>/dev/null)"
  [[ -n "$line" ]] || line="$(jq -r -s 'first(.[] | objects | (.errors[]?.message // .message // empty)) // empty' "$out" 2>/dev/null)"
  line="${line#gh: }"
  printf '%s' "$line"
}

body_error() {
  jq -r -s '
    [ .. | objects
      | select(has("errors") or (has("message") and has("documentation_url")))
      | (.errors[]?.message // .message) ]
    | first // empty
  ' "$1" 2>/dev/null
}

gh_read() {
  local out="$1"
  shift
  LAST_ERR=""
  : >"$ERR_FILE"
  wi_gh_run "$@" >"$out" 2>"$ERR_FILE"
  local rc=$?
  if ((rc != 0)); then
    LAST_ERR="$(first_error_line "$out" "$ERR_FILE")"
    [[ -n "$LAST_ERR" ]] || LAST_ERR="gh exited $rc"
    ((rc == 75)) && LAST_ERR="GitHub rate limit, retry after the cool-down: $LAST_ERR"
    return 1
  fi
  local body_err
  body_err="$(body_error "$out")"
  if [[ -n "$body_err" ]]; then
    LAST_ERR="$body_err"
    return 1
  fi
  return 0
}

graphql_blocked() {
  grep -qi 'GraphQL is not available from Claude Code sessions' <<<"$1"
}

gql_or_rest() {
  local out="$1" gql_fn="$2" rest_fn="$3"
  if [[ "$TRANSPORT" == "gh" ]]; then
    "$gql_fn" "$out" && return 0
    graphql_blocked "$LAST_ERR" || return 1
    TRANSPORT="rest"
  fi
  "$rest_fn" "$out"
}
