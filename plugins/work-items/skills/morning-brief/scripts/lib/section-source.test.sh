#!/usr/bin/env bash
# Unit tests for plugins/work-items/skills/morning-brief/scripts/lib/section-source.sh.
# Exercises override precedence, GQL->REST fallback, non-blocked errors, GraphQL-only
# gates, JSON validation, and table-driven live-need derivation without running the full brief.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/work-items/skills/morning-brief/scripts/lib/section-source.sh
source "$SCRIPT_DIR/section-source.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

PASS=0
FAIL=0

assert_eq() {
  local name="$1" want="$2" got="$3"
  if [[ "$want" == "$got" ]]; then
    echo "PASS: $name"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $name (want='$want', got='$got')" >&2
    FAIL=$((FAIL + 1))
  fi
}

# Minimal stubs matching morning-brief.sh's contract with lib/section-source.sh
UNREADABLE=0
UNREADABLE_NAMES=()
UNREADABLE_MSG=""
TRANSPORT="gh"
LAST_ERR=""
REPO="owner/repo"

unreadable() {
  UNREADABLE=$((UNREADABLE + 1))
  UNREADABLE_NAMES+=("$1")
  UNREADABLE_MSG="$1: ${2:-data source failed}"
  echo "  UNREADABLE: ${2:-data source failed}"
}

body_error() {
  jq -r -s '
    [ .. | objects
      | select(has("errors") or (has("message") and has("documentation_url")))
      | (.errors[]?.message // .message) ]
    | first // empty
  ' "$1" 2>/dev/null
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

reset_state() {
  UNREADABLE=0
  UNREADABLE_NAMES=()
  UNREADABLE_MSG=""
  TRANSPORT="gh"
  LAST_ERR=""
  REPO="owner/repo"
  RESOLVED_SOURCE=""
  SECTION_ORDER=()
  SECTION_OVERRIDE=()
  SECTION_GQL_FN=()
  SECTION_REST_FN=()
  SECTION_TYPE=()
  SECTION_REPO_ONLY=()
  SECTION_NO_REPO_FLAG=()
  SECTION_PARSE_ERR=()
  SECTION_REST_MSG=()
  SECTION_DISABLED=()
}

# Test 1: override bypasses live fetchers and validates JSON array
reset_state
printf '[{"id": 1}]\n' >"$TMP/good.json"
CALLED_LIVE=0
# shellcheck disable=SC2329
fetch_should_not_run() {
  CALLED_LIVE=1
  return 1
}
register_section_source demo "$TMP/good.json" fetch_should_not_run fetch_should_not_run array
configure_section_live demo 0 --demo-json "bad demo array" ""
rc=0
resolve_section demo "$TMP/out.json" || rc=$?
assert_eq "override returns 0" "0" "$rc"
assert_eq "override selects fixture path" "$TMP/good.json" "$RESOLVED_SOURCE"
assert_eq "override skips live fetcher" "0" "$CALLED_LIVE"
assert_eq "override does not need live gh" "1" "$(section_needs_live demo && echo 0 || echo 1)"

# Test 2: malformed override reports UNREADABLE with section parse message
reset_state
printf '{"not": "an array"}\n' >"$TMP/bad.json"
register_section_source demo "$TMP/bad.json" fetch_should_not_run fetch_should_not_run array
configure_section_live demo 0 --demo-json "could not parse demo" ""
rc=0
resolve_section demo "$TMP/out.json" >/dev/null || rc=$?
assert_eq "malformed override returns 1" "1" "$rc"
assert_eq "malformed override records unreadable message" "demo: could not parse demo" "$UNREADABLE_MSG"

# Test 3: live GQL blocked falls back to REST and latches TRANSPORT=rest
reset_state
# shellcheck disable=SC2329
fetch_gql_blocked() {
  LAST_ERR="GraphQL is not available from Claude Code sessions"
  return 1
}
# shellcheck disable=SC2329
fetch_rest_ok() {
  printf '[1, 2, 3]\n' >"$1"
  return 0
}
register_section_source demo "" fetch_gql_blocked fetch_rest_ok array
configure_section_live demo 0 --demo-json "bad demo" ""
rc=0
resolve_section demo "$TMP/rest-out.json" || rc=$?
assert_eq "GQL blocked falls back to REST" "0" "$rc"
assert_eq "GQL blocked latches TRANSPORT=rest" "rest" "$TRANSPORT"
assert_eq "fallback returns output path" "$TMP/rest-out.json" "$RESOLVED_SOURCE"

# Test 4: non-blocked GQL failure does NOT fall back to REST
reset_state
REST_RAN=0
# shellcheck disable=SC2329
fetch_gql_500() {
  LAST_ERR="HTTP 500 internal error"
  return 1
}
# shellcheck disable=SC2329
fetch_rest_trap() {
  REST_RAN=1
  printf '[]\n' >"$1"
}
register_section_source demo "" fetch_gql_500 fetch_rest_trap array
configure_section_live demo 0 --demo-json "bad demo" ""
rc=0
resolve_section demo "$TMP/out.json" >/dev/null || rc=$?
assert_eq "non-blocked GQL error returns 1" "1" "$rc"
assert_eq "non-blocked GQL error skips REST" "0" "$REST_RAN"
assert_eq "non-blocked GQL error stays on gh transport" "gh" "$TRANSPORT"
assert_eq "non-blocked GQL error reports LAST_ERR" "demo: HTTP 500 internal error" "$UNREADABLE_MSG"

# Test 5: GraphQL-only section under TRANSPORT=rest reports section rest_msg
reset_state
TRANSPORT="rest"
register_section_source gqlonly "" fetch_gql_500 "" merged-pages
configure_section_live gqlonly 1 --gqlonly-json "bad pages" "gqlonly needs GraphQL"
rc=0
resolve_section gqlonly "$TMP/out.json" >/dev/null || rc=$?
assert_eq "GraphQL-only under rest returns 1" "1" "$rc"
assert_eq "GraphQL-only under rest reports custom msg" "gqlonly: gqlonly needs GraphQL" "$UNREADABLE_MSG"

# Test 6: repo-only section with empty REPO returns 2 (nothing to report, not unreadable)
reset_state
REPO=""
register_section_source gqlonly "" fetch_gql_500 "" merged-pages
configure_section_live gqlonly 1 --gqlonly-json "bad pages" "gqlonly needs GraphQL"
rc=0
out="$(resolve_section gqlonly "$TMP/out.json")" || rc=$?
assert_eq "no repo returns 2" "2" "$rc"
assert_eq "no repo is not unreadable" "0" "$UNREADABLE"
assert_eq "no repo prints flag hint" "  (no repo resolved — pass --repo or --gqlonly-json)" "$out"
assert_eq "repo-only with empty REPO does not need live gh" "1" "$(any_section_needs_live && echo 0 || echo 1)"

# Test 7: adding a new section needs only registry + renderer (any_section_needs_live derives live need)
reset_state
register_section_source a "$TMP/good.json" fetch_gql_blocked fetch_rest_ok array
register_section_source b "" fetch_gql_blocked fetch_rest_ok array
assert_eq "any_section_needs_live true when b has no override" "0" "$(any_section_needs_live && echo 0 || echo 1)"
disable_section_live b
assert_eq "any_section_needs_live false after disabling b" "1" "$(any_section_needs_live && echo 0 || echo 1)"

echo
echo "section-source.test.sh: $PASS passed, $FAIL failed"
((FAIL == 0))
