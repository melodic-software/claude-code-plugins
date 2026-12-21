#!/usr/bin/env bash
# test-scope: plugins/work-items/skills/morning-brief/scripts/lib/billing-endpoint.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="$SCRIPT_DIR/billing-endpoint.sh"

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

assert_contains() {
  local name="$1" haystack="$2" needle="$3"
  if [[ "$haystack" == *"$needle"* ]]; then
    echo "PASS: $name"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $name (expected '$needle' in '$haystack')" >&2
    FAIL=$((FAIL + 1))
  fi
}

assert_not_contains() {
  local name="$1" haystack="$2" needle="$3"
  if [[ "$haystack" != *"$needle"* ]]; then
    echo "PASS: $name"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $name (did not expect '$needle' in '$haystack')" >&2
    FAIL=$((FAIL + 1))
  fi
}

if [[ ! -f "$LIB" ]]; then
  echo "FAIL: missing library $LIB" >&2
  exit 1
fi

direct_rc=0
direct_err="$(bash "$LIB" 2>&1)" || direct_rc=$?
assert_eq "direct execution exits 2" "2" "$direct_rc"
assert_contains "direct execution reports sourced-only" "$direct_err" "sourced-only"

# shellcheck source=plugins/work-items/skills/morning-brief/scripts/lib/billing-endpoint.sh
source "$LIB"

reset_scope() {
  COST_ENTERPRISE=""
  COST_ORG=""
  COST_USER=""
}

reset_scope
COST_ENTERPRISE="acme-corp"
COST_ORG="acme-org"
COST_USER="octocat"
assert_eq "resolved scope prefers enterprise over org and user" "enterprise" "$(billing_resolved_scope)"
assert_eq "enterprise usage path resolves to usage/summary to include cost centers" \
  "enterprises/acme-corp/settings/billing/usage/summary?year=2026&month=7" \
  "$(billing_api_path usage "year=2026&month=7")"
assert_eq "enterprise usage-detail path resolves to itemized usage" \
  "enterprises/acme-corp/settings/billing/usage?year=2026&month=7" \
  "$(billing_api_path usage-detail "year=2026&month=7")"
assert_eq "enterprise budgets path with query" \
  "enterprises/acme-corp/settings/billing/budgets?per_page=100" \
  "$(billing_api_path budgets "per_page=100")"
assert_eq "enterprise usage path without query" \
  "enterprises/acme-corp/settings/billing/usage/summary" \
  "$(billing_api_path usage)"

reset_scope
COST_ORG="acme-org"
COST_USER="octocat"
assert_eq "resolved scope falls back to org when enterprise unset" "org" "$(billing_resolved_scope)"
assert_eq "org usage path" \
  "orgs/acme-org/settings/billing/usage?year=2026&month=7" \
  "$(billing_api_path usage "year=2026&month=7")"
assert_eq "org usage-summary path" \
  "orgs/acme-org/settings/billing/usage/summary?year=2026&month=7" \
  "$(billing_api_path usage-summary "year=2026&month=7")"
assert_eq "org budgets path" \
  "orgs/acme-org/settings/billing/budgets?per_page=100" \
  "$(billing_api_path budgets "per_page=100")"

reset_scope
COST_USER="octocat"
assert_eq "resolved scope falls back to user when enterprise and org unset" "user" "$(billing_resolved_scope)"
assert_eq "user usage path" \
  "users/octocat/settings/billing/usage?year=2026&month=7" \
  "$(billing_api_path usage "year=2026&month=7")"
assert_eq "user budgets path" \
  "users/octocat/settings/billing/budgets?per_page=100" \
  "$(billing_api_path budgets "per_page=100")"

reset_scope
assert_eq "explicit enterprise override" \
  "enterprises/my-ent/settings/billing/usage/summary?year=2026&month=12" \
  "$(billing_api_path usage "year=2026&month=12" enterprise my-ent)"
assert_eq "explicit org override" \
  "orgs/my-org/settings/billing/budgets?per_page=100" \
  "$(billing_api_path budgets "per_page=100" org my-org)"
assert_eq "explicit user override" \
  "users/my-user/settings/billing/usage" \
  "$(billing_api_path usage "" user my-user)"

reset_scope
rc=0
out="$(billing_resolved_scope 2>/dev/null)" || rc=$?
assert_eq "empty scope returns non-zero" "1" "$rc"
assert_eq "empty scope prints nothing" "" "$out"

rc=0
out="$(billing_api_path usage "year=2026&month=7" 2>/dev/null)" || rc=$?
assert_eq "no resolved target returns non-zero" "1" "$rc"
assert_eq "no resolved target prints nothing" "" "$out"

for bad_slug in "../evil" "org/sub" "-leading" "trailing-" "has space" $'ctrl\nchar' ""; do
  rc=0
  out="$(billing_api_path usage "" enterprise "$bad_slug" 2>/dev/null)" || rc=$?
  assert_eq "invalid slug rejected ($bad_slug)" "1" "$rc"
  assert_eq "invalid slug prints nothing ($bad_slug)" "" "$out"
done

for bad_resource in "" "../etc" "usage/extra" "unknown"; do
  rc=0
  out="$(billing_api_path "$bad_resource" "" org acme-org 2>/dev/null)" || rc=$?
  assert_eq "invalid resource rejected ($bad_resource)" "1" "$rc"
  assert_eq "invalid resource prints nothing ($bad_resource)" "" "$out"
done

rc=0
out="$(billing_api_path usage "" team acme-org 2>/dev/null)" || rc=$?
assert_eq "unknown scope rejected" "1" "$rc"
assert_eq "unknown scope prints nothing" "" "$out"

rc=0
billing_classify_error org "Not Found (HTTP 404)" "" || rc=$?
assert_eq "org HTTP 404 classifies as org-not-found (5)" "5" "$rc"
msg="$(billing_error_message "$rc" org "Not Found (HTTP 404)")"
assert_contains "org 404 diagnostic preserves original error" "$msg" "Not Found (HTTP 404)"
assert_contains "org 404 diagnostic notes org/personal/enterprise possibilities" "$msg" "org may not exist, may be a personal account, or billing may be enterprise-managed"
assert_contains "org 404 diagnostic mentions --enterprise" "$msg" "--enterprise"
assert_contains "org 404 diagnostic mentions COST_ENTERPRISE" "$msg" "COST_ENTERPRISE"

rc=0
billing_classify_error org "Not Found" "404" || rc=$?
assert_eq "org JSON status 404 classifies as org-not-found (5)" "5" "$rc"

rc=0
billing_classify_error org "Billing for this organization is managed by an enterprise. (HTTP 403)" "403" || rc=$?
assert_eq "org 403 mentioning enterprise classifies as enterprise-moved (4)" "4" "$rc"
msg="$(billing_error_message "$rc" org "Billing for this organization is managed by an enterprise.")"
assert_contains "org 403 enterprise diagnostic mentions --enterprise" "$msg" "--enterprise"
assert_contains "org 403 enterprise diagnostic mentions COST_ENTERPRISE" "$msg" "COST_ENTERPRISE"

rc=0
billing_classify_error org "Must have admin rights to the organization." "403" || rc=$?
assert_eq "org 403 admin classifies as admin fix (2)" "2" "$rc"
assert_eq "org 403 admin message matches existing ADMIN_FIX" \
  "org admin needed: run gh auth login with an org admin account" \
  "$(billing_error_message "$rc" org "Must have admin rights to the organization.")"

rc=0
billing_classify_error org "Resource protected by organization SAML enforcement." "403" || rc=$?
assert_eq "org 403 SAML stays generic error (1)" "1" "$rc"
msg="$(billing_error_message "$rc" org "Resource protected by organization SAML enforcement.")"
assert_eq "org 403 SAML preserves raw message" "Resource protected by organization SAML enforcement." "$msg"
assert_not_contains "org 403 SAML does not mention enterprise" "$msg" "--enterprise"

rc=0
billing_classify_error org "API rate limit exceeded for user ID 1." "403" || rc=$?
assert_eq "org 403 rate limit stays generic error (1)" "1" "$rc"

rc=0
billing_classify_error enterprise "Must be an enterprise owner or billing manager. (HTTP 403)" "403" || rc=$?
assert_eq "enterprise 403 admin classifies as admin fix (2)" "2" "$rc"
msg="$(billing_error_message "$rc" enterprise "Must be an enterprise owner or billing manager.")"
assert_contains "enterprise 403 diagnostic names enterprise admin" "$msg" "enterprise admin or billing manager needed"

rc=0
billing_classify_error enterprise "Not Found (HTTP 404)" "404" || rc=$?
assert_eq "enterprise 404 stays generic error (1)" "1" "$rc"
msg="$(billing_error_message "$rc" enterprise "Not Found (HTTP 404)")"
assert_eq "enterprise 404 preserves raw error" "Not Found (HTTP 404)" "$msg"

rc=0
billing_classify_error user "Must have billing scope for user." "403" || rc=$?
assert_eq "user 403 billing classifies as scope fix (2)" "2" "$rc"
msg="$(billing_error_message "$rc" user "Must have billing scope for user.")"
assert_contains "user 403 diagnostic names user billing access" "$msg" "user billing access needed"

rc=0
billing_classify_error org "GraphQL is not available from Claude Code sessions (HTTP 403)" "403" || rc=$?
assert_eq "GraphQL blocked stays generic error (1)" "1" "$rc"

echo
echo "billing-endpoint.test.sh: $PASS passed, $FAIL failed"
((FAIL == 0))
