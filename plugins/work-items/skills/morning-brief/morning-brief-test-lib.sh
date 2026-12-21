# shellcheck shell=bash
# shellcheck disable=SC2034  # shared fixtures and helpers read by morning-brief-{a,b,c}.test.sh

set -uo pipefail
unset GITHUB_ACTIONS "${!GHX_@}"
export RUNNER_TEMP="${RUNNER_TEMP:-${TMPDIR:-/tmp}}"

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BRIEF="$SCRIPT_DIR/scripts/morning-brief.sh"

have() { command -v "$1" >/dev/null 2>&1; }
if ! have jq; then
  echo "SKIP: jq not installed" >&2
  exit 0
fi
have_gnu_date() { date -u -d "2026-01-01T00:00Z" +%s >/dev/null 2>&1; } # portability-ok: dialect probe, BSD probe below (#1510)
have_bsd_date() { date -u -j -f "%Y-%m-%dT%H:%MZ" "2026-01-01T00:00Z" +%s >/dev/null 2>&1; }
if ! have_gnu_date && ! have_bsd_date; then
  # portability-ok: names both dialects inside a skip message; neither is invoked (#1510)
  echo "SKIP: no supported date dialect (need GNU 'date -d' or BSD 'date -j -f')" >&2
  exit 0
fi

TMP="$(mktemp -d)"
mkdir -p "$TMP/no-network"
printf '#!/usr/bin/env bash\necho "gh: Not Found (HTTP 404)" >&2\nexit 1\n' >"$TMP/no-network/gh"
chmod +x "$TMP/no-network/gh"
export PATH="$TMP/no-network:$PATH"
trap 'rm -rf "$TMP"' EXIT
cd "$TMP" || exit 1

FAILED=0
CASE_NUM=0
pass() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'PASS: [%d] %s\n' "$CASE_NUM" "$1"
}
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'FAIL: [%d] %s\n  expected: %q\n  got: %q\n' "$CASE_NUM" "$1" "$2" "$3" >&2
  FAILED=$((FAILED + 1))
}
assert_contains() { if [[ "$2" == *"$3"* ]]; then pass "$1"; else fail "$1" "contains: $3" "$2"; fi; }
assert_not_contains() { if [[ "$2" != *"$3"* ]]; then pass "$1"; else fail "$1" "absent: $3" "$2"; fi; }
assert_exit() { if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "exit $2" "exit $3"; fi; }
assert_eq() { if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "$2" "$3"; fi; }
section() {
  printf '%s\n' "$1" | awk -v h="$2" 'index($0, h) == 1 {p = 1; print; next} /^== / {p = 0} p'
}

NOW="2026-07-20T08:00Z"
FIXTURE_REPO="example/test-repo"

printf '{}\n' >"$TMP/lanes-empty.json"
printf '{"laneIdentity": "lanes-app[bot]", "pages": [{"data": {"search": {"issueCount": 0, "pageInfo": {"hasNextPage": false}, "nodes": []}}}]}\n' \
  >"$TMP/agent-decided-empty.json"

cat >"$TMP/counts.json" <<'EOF'
{"needs-triage": 28, "status: ready": 44, "needs-owner-decision": 3, "needs-human": 7}
EOF

cat >"$TMP/pr.json" <<'EOF'
[
  {"number": 12, "title": "blocked pr", "url": "http://x/12", "isDraft": false, "mergeStateStatus": "BLOCKED", "reviewDecision": ""},
  {"number": 11, "title": "draft pr", "url": "http://x/11", "isDraft": true, "mergeStateStatus": "CLEAN", "reviewDecision": ""},
  {"number": 13, "title": "approved clean pr", "url": "http://x/13", "isDraft": false, "mergeStateStatus": "CLEAN", "reviewDecision": "APPROVED",
   "baseRefName": "main", "headRefOid": "1313131313131313131313131313131313131313"},
  {"number": 10, "title": "clean pr", "url": "http://x/10", "isDraft": false, "mergeStateStatus": "CLEAN", "reviewDecision": "",
   "baseRefName": "main", "headRefOid": "1010101010101010101010101010101010101010"}
]
EOF

cat >"$TMP/behind.json" <<'EOF'
{"10": 0, "13": 4}
EOF

cat >"$TMP/decisions.json" <<'EOF'
[
  {"number": 100, "title": "storage decision", "url": "http://x/i/100",
   "body": "Bare-clone hub is not recommended for this profile.\n1. **RECOMMENDED — Store the root in a userConfig key.**\nOther text.",
   "comments": []},
  {"number": 101, "title": "lowercase decision", "url": "http://x/i/101",
   "body": "Options weighed.\nrecommended: keep the interim surface for now.",
   "comments": []},
  {"number": 102, "title": "undecided", "url": "http://x/i/102",
   "body": "Still weighing options, no lean yet.",
   "comments": []},
  {"number": 103, "title": "comment-only rec", "url": "http://x/i/103",
   "body": "Original ask.",
   "comments": [{"body": "No lean.\nStill reading.", "author": {"login": "first-reader"}}, {"body": "", "author": {"login": "quiet"}},
                {"body": "After review, RECOMMENDED: adopt option B."}, {"body": "RECOMMENDED: C", "author": {"login": "late"}}]},
  {"number": 104, "title": "long rec", "url": "http://x/i/104",
   "body": "RECOMMENDED: alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu nu xi omicron pi.",
   "comments": []},
  {"number": 105, "title": "lowercase after rejection", "url": "http://x/i/105",
   "body": "The bare-clone hub is not recommended here.\nrecommended: keep the sibling worktree layout.",
   "comments": []},
  {"number": 106, "title": "uppercase after rejection", "url": "http://x/i/106",
   "body": "Option A is NOT RECOMMENDED because of drift.\nRECOMMENDED: choose the managed sync path.",
   "comments": []}
]
EOF

jq --slurpfile c "$SCRIPT_DIR/fixtures/gh-issue-view-comments.json" \
  'map(if .number == 103 then .comments[2] |= $c[0][0] + . else . end)' "$TMP/decisions.json" >"$TMP/decisions.view"
mv "$TMP/decisions.view" "$TMP/decisions.json"

cat >"$TMP/telemetry.json" <<'EOF'
[
  {"body": "<!-- harness-ops:lane-telemetry marker=lane:babysit -->\n- lane: babysit\n- last-cycle: 2026-07-20T06:30Z\n- flags: none"},
  {"body": "<!-- harness-ops:lane-telemetry marker=lane:triage -->\n- lane: triage\n- last-cycle: 2026-07-19T06:00Z\n- flags: queue-depth climbing"},
  {"body": "<!-- harness-ops:lane-telemetry marker=lane:work -->\n- lane: work\n- last-cycle: 2026-07-20T07:XX\n- flags: -"},
  {"body": "<!-- harness-ops:lane-telemetry marker=lane:work-2 -->\n- lane: work-2\n- last-cycle: 2026-07-20T07:40Z\n- flags: gh-identity drift detected"},
  {"body": "- lane: unmarked\n- last-cycle: 2026-07-18T06:00Z\n- flags: none"},
  {"body": "Scope note: this issue is the interim telemetry surface."}
]
EOF

printf '[]\n' >"$TMP/empty.json"

printf '{}\n' >"$TMP/stuck-empty.json"
printf '{"owner": "op-user", "pages": []}\n' >"$TMP/touch-empty.json"

cat >"$TMP/stuck.json" <<'EOF'
{
  "status: ready": [{"data": {"search": {"issueCount": 3, "pageInfo": {"hasNextPage": false, "endCursor": null}, "nodes": [
    {"__typename": "Issue", "number": 201, "title": "old ready item", "timelineItems": {"nodes": [
      {"createdAt": "2026-06-01T08:00:00Z", "label": {"name": "status: ready"}},
      {"createdAt": "2026-07-01T08:00:00Z", "label": {"name": "status: ready"}},
      {"createdAt": "2026-07-18T08:00:00Z", "label": {"name": "needs-human"}}]}},
    {"__typename": "PullRequest", "number": 202, "title": "fresh ready pr", "timelineItems": {"nodes": [
      {"createdAt": "2026-07-18T08:00:00Z", "label": {"name": "status: ready"}}]}},
    {"__typename": "Issue", "number": 203, "title": "unknown age", "timelineItems": {"nodes": []}}
  ]}}}],
  "needs-human": [{"data": {"search": {"issueCount": 2, "pageInfo": {"hasNextPage": false, "endCursor": null}, "nodes": [
    {"__typename": "PullRequest", "number": 204, "title": "boundary item", "timelineItems": {"nodes": [
      {"createdAt": "2026-07-12T08:00:00Z", "label": {"name": "needs-human"}}]}},
    {"__typename": "PullRequest", "number": 205, "title": "relabeled item", "timelineItems": {"nodes": [
      {"createdAt": "2026-06-01T08:00:00Z", "label": {"name": "needs-human"}},
      {"createdAt": "2026-07-19T08:00:00Z", "label": {"name": "needs-human"}}]}}
  ]}}}],
  "needs-triage": [{"data": {"search": {"issueCount": 1, "pageInfo": {"hasNextPage": false, "endCursor": null}, "nodes": [
    {"__typename": "Issue", "number": 206, "title": "triage stuck", "timelineItems": {"nodes": [
      {"createdAt": "2026-07-10T08:00:00Z", "label": {"name": "needs-triage"}}]}}
  ]}}}]
}
EOF

cat >"$TMP/merged.json" <<'EOF'
[
  {"data": {"repository": {"pullRequests": {"pageInfo": {"hasNextPage": false, "endCursor": null}, "nodes": [
    {"number": 1720, "title": "feat(harness-ops): consume lane restart-requests",
     "url": "https://github.com/o/r/pull/1720", "mergedAt": "2026-07-19T19:23:17Z",
     "reviewThreads": {"nodes": [
       {"isResolved": false, "comments": {"nodes": [
         {"createdAt": "2026-07-19T19:24:03Z", "author": {"login": "chatgpt-codex-connector"},
          "body": "![P1 Badge](x) Distinguish lock-storage errors from held locks"}]}},
       {"isResolved": false, "comments": {"nodes": [
         {"createdAt": "2026-07-19T19:24:03Z", "author": {"login": "chatgpt-codex-connector"},
          "body": "![P2 Badge](x) Preserve scheduler options"}]}}]}},
    {"number": 1707, "title": "feat(planning): draft non-quantifiable goals",
     "url": "https://github.com/o/r/pull/1707", "mergedAt": "2026-07-19T16:23:23Z",
     "reviewThreads": {"nodes": [
       {"isResolved": false, "comments": {"nodes": [
         {"createdAt": "2026-07-19T15:00:00Z", "author": {"login": "a-human"},
          "body": "P1 this predates the merge"}]}}]}},
    {"number": 1712, "title": "docs(loop-lane): pin the prompt-fresh distinction",
     "url": "https://github.com/o/r/pull/1712", "mergedAt": "2026-07-19T16:24:00Z",
     "reviewThreads": {"nodes": [
       {"isResolved": true, "comments": {"nodes": [
         {"createdAt": "2026-07-19T16:30:00Z", "author": {"login": "chatgpt-codex-connector"},
          "body": "P1 already dealt with"}]}}]}},
    {"number": 1690, "title": "feat(loop-lane): out-of-band escalation",
     "url": "https://github.com/o/r/pull/1690", "mergedAt": "2026-07-01T10:00:00Z",
     "reviewThreads": {"nodes": [
       {"isResolved": false, "comments": {"nodes": [
         {"createdAt": "2026-07-01T10:05:00Z", "author": {"login": "chatgpt-codex-connector"},
          "body": "P1 but long outside the window"}]}}]}}
  ]}}}}
]
EOF

cat >"$TMP/merged-severity.json" <<'EOF'
[
  {"data": {"repository": {"pullRequests": {"pageInfo": {"hasNextPage": false, "endCursor": null}, "nodes": [
    {"number": 300, "title": "prose mentions a higher severity",
     "url": "https://github.com/o/r/pull/300", "mergedAt": "2026-07-19T16:00:00Z",
     "reviewThreads": {"nodes": [
       {"isResolved": false, "comments": {"nodes": [
         {"createdAt": "2026-07-19T17:00:00Z", "author": {"login": "bot"},
          "body": "![P2 Badge](x) Preserve P1 labels when CRITICAL SECURITY findings appear"}]}}]}},
    {"number": 301, "title": "unclassified thread beside a real P0",
     "url": "https://github.com/o/r/pull/301", "mergedAt": "2026-07-19T16:00:00Z",
     "reviewThreads": {"nodes": [
       {"isResolved": false, "comments": {"nodes": [
         {"createdAt": "2026-07-19T17:00:00Z", "author": {"login": "bot"},
          "body": "a plain comment carrying no severity marker at all"}]}},
       {"isResolved": false, "comments": {"nodes": [
         {"createdAt": "2026-07-19T17:01:00Z", "author": {"login": "bot"},
          "body": "![P0 Badge](x) the real problem"}]}}]}},
    {"number": 302, "title": "shields url badge form only",
     "url": "https://github.com/o/r/pull/302", "mergedAt": "2026-07-19T16:00:00Z",
     "reviewThreads": {"nodes": [
       {"isResolved": false, "comments": {"nodes": [
         {"createdAt": "2026-07-19T17:00:00Z", "author": {"login": "bot"},
          "body": "see https://img.shields.io/badge/P0-red?style=flat for the rating"}]}}]}}
  ]}}}}
]
EOF

cat >"$TMP/merged-truncated.json" <<'EOF'
[
  {"data": {"repository": {"pullRequests": {"pageInfo": {"hasNextPage": false, "endCursor": null}, "nodes": [
    {"number": 400, "title": "more than one page of review threads",
     "url": "https://github.com/o/r/pull/400", "mergedAt": "2026-07-19T16:00:00Z",
     "reviewThreads": {"pageInfo": {"hasNextPage": true}, "nodes": [
       {"isResolved": true, "comments": {"nodes": [
         {"createdAt": "2026-07-19T17:00:00Z", "author": {"login": "bot"},
          "body": "![P2 Badge](x) resolved, so nothing is reported for this PR"}]}}]}}
  ]}}}}
]
EOF

cat >"$TMP/merged-apierror.json" <<'EOF'
[
  {"errors": [{"type": "RATE_LIMIT", "code": "graphql_rate_limit",
               "message": "API rate limit already exceeded for user ID 1."}]}
]
EOF

cat >"$TMP/merged-clean.json" <<'EOF'
[
  {"data": {"repository": {"pullRequests": {"pageInfo": {"hasNextPage": false, "endCursor": null}, "nodes": [
    {"number": 1707, "title": "all clear", "url": "https://github.com/o/r/pull/1707",
     "mergedAt": "2026-07-19T16:23:23Z", "reviewThreads": {"nodes": []}}
  ]}}}}
]
EOF

cat >"$TMP/telemetry-no-lanes.json" <<'EOF'
[
  {"body": "Scope note: this issue is the interim telemetry surface."},
  {"body": "Another housekeeping comment with no lane field."}
]
EOF

cat >"$TMP/repo-labels-alternate.json" <<'EOF'
["bug", "enhancement", "status: blocked"]
EOF

cat >"$TMP/repo-labels-partial.json" <<'EOF'
["status: ready", "needs-human", "documentation"]
EOF

printf '[]\n' >"$TMP/repo-labels-empty.json"

cat >"$TMP/billing-usage-clear.json" <<'EOF'
{"usageItems": [
  {"date": "2026-06-01T00:00:00Z", "product": "actions", "sku": "Actions Linux", "unitType": "Minutes", "quantity": 2000, "repositoryName": "app-private", "grossAmount": 15, "discountAmount": 2.66, "netAmount": 12.34},
  {"date": "2026-07-01T00:00:00Z", "product": "actions", "sku": "Actions Linux", "unitType": "Minutes", "quantity": 300, "repositoryName": "app-private", "grossAmount": 3.5, "discountAmount": 3.5, "netAmount": 0},
  {"date": "2026-07-01T00:00:00Z", "product": "actions", "sku": "Actions Windows", "unitType": "Minutes", "quantity": 100, "repositoryName": "app-private", "grossAmount": 1.2, "discountAmount": 1.2, "netAmount": 0},
  {"date": "2026-07-01T00:00:00Z", "product": "actions", "sku": "Actions Linux", "unitType": "Minutes", "quantity": 9000, "repositoryName": "lib-public", "grossAmount": 54, "discountAmount": 54, "netAmount": 0},
  {"date": "2026-07-01T00:00:00Z", "product": "actions", "sku": "Actions storage", "unitType": "GigabyteHours", "quantity": 100, "repositoryName": "app-private", "grossAmount": 0.5, "discountAmount": 0.5, "netAmount": 0},
  {"date": "2026-07-01T00:00:00Z", "product": "git_lfs", "sku": "Git LFS Storage", "unitType": "GigabyteHours", "quantity": 4, "repositoryName": "app-private", "grossAmount": 0.2, "discountAmount": 0.2, "netAmount": 0}
]}
EOF
cat >"$TMP/org-scan-clear.json" <<'EOF'
{"admins": ["owner-example"], "partial": 0, "repos": [
  {"name": "app-private", "visibility": "private", "archived": false, "collaborators": ["owner-example"],
   "workflows": [{"path": ".github/workflows/ci.yml", "text": "on:\n  pull_request:\njobs:\n  t:\n    steps:\n      - env:\n          K: ${{ secrets.EXAMPLE_CLAUDE_KEY }}\n"},
                 {"path": ".github/workflows/after.yml", "text": "on:\n  workflow_run:\n    workflows: [ci]\njobs:\n  t:\n    steps:\n      - run: echo ${{ secrets.OTHER_TOKEN }}\n"}]},
  {"name": "lib-public", "visibility": "public", "archived": false, "collaborators": [], "workflows": []},
  {"name": "old-archived", "visibility": "private", "archived": true, "collaborators": ["someone-else"],
   "workflows": [{"path": ".github/workflows/x.yml", "text": "on: pull_request_target\njobs: {t: {steps: [{run: \"${{ secrets.OLD_CLAUDE_KEY }}\"}]}}\n"}]}
]}
EOF
cat >"$TMP/billing-budgets-clear.json" <<'EOF'
{"budgets": [
  {"id": "b1", "budget_type": "ProductPricing", "budget_product_sku": "actions", "budget_amount": 0, "prevent_further_usage": true},
  {"id": "b2", "budget_type": "BundlePricing", "budget_product_sku": "ai_credits", "budget_amount": 0, "prevent_further_usage": true}
], "has_next_page": false, "total_count": 2}
EOF
LA_CAPTURE="$SCRIPT_DIR/fixtures/az-rest-la-usage-query.json"
la_usage() { jq -c --argjson rows "$1" '.tables[0].rows = $rows' "$LA_CAPTURE"; }
jq --argjson u "$(la_usage '[["2026-07-10T00:00:00Z", 0.2]]')" '.laUsage = {"11111111-1111-1111-1111-111111111111": $u}' \
  >"$TMP/azure-clear.json" <<'EOF'
{
  "account": {"id": "00000000-0000-0000-0000-000000000001", "name": "sub-example", "state": "Enabled"},
  "budgets": {"value": [
    {"name": "budget-example", "properties": {"amount": 100.0, "category": "Cost", "timeGrain": "Monthly",
     "currentSpend": {"amount": 1.5, "unit": "USD"}, "forecastSpend": {"amount": 3.25, "unit": "USD"},
     "timePeriod": {"startDate": "2026-07-01T00:00:00Z", "endDate": "2030-01-01T00:00:00Z"}}}]},
  "scheduledActions": {"value": [{"name": "anomaly-example", "kind": "InsightAlert",
    "properties": {"status": "Enabled", "schedule": {"frequency": "Daily", "endDate": "2030-01-01T00:00:00Z"}}}]},
  "workspaces": [{"name": "log-example", "customerId": "11111111-1111-1111-1111-111111111111", "workspaceCapping": {"dailyQuotaGb": 1.0}}],
  "pricings": {"value": [{"name": "VirtualMachines", "pricingTier": "Free"}, {"name": "StorageAccounts", "pricingTier": "Free"}, {"name": "Arm", "pricingTier": "Free"}]},
  "defenderCost": {"properties": {"nextLink": null,
    "columns": [{"name": "Cost", "type": "Number"}, {"name": "ServiceName", "type": "String"}, {"name": "MeterCategory", "type": "String"}, {"name": "Currency", "type": "String"}, {"name": "UsageDate", "type": "Number"}],
    "rows": [[2.5, "Storage", "Storage", "USD", 20260719], [0, "Microsoft Defender for Cloud", "Microsoft Defender for Cloud", "USD", 20260718]]}},
  "activity": [{"operationName": {"value": "Microsoft.Storage/storageAccounts/write"}, "status": {"value": "Succeeded"}, "caller": "someone@example.invalid", "eventTimestamp": "2000-01-01T00:00:00Z"}],
  "secureScores": [{"name": "ascScore", "displayName": "ASC score", "current": 30.0, "max": 60, "percentage": 0.5}],
  "advisorSecurity": [],
  "advisorCost": []
}
EOF
CLEAR_COST_ARGS=(--billing-usage-json "$TMP/billing-usage-clear.json" --billing-budgets-json "$TMP/billing-budgets-clear.json"
  --org-scan-json "$TMP/org-scan-clear.json" --azure-json "$TMP/azure-clear.json"
  --actions-included-minutes 3000 --actions-included-storage-gb 2 --required-budgets budget-example --anomaly-alert anomaly-example)

FIX_ARGS=(--counts-json "$TMP/counts.json" --pr-json "$TMP/empty.json" --decisions-json "$TMP/empty.json" --telemetry-json "$TMP/empty.json" --lane-runs-json "$TMP/lanes-empty.json")

stuck_order() { printf '%s\n' "$1" | grep -oE '^  #[0-9]+' | tr -d ' \n'; }

cat >"$TMP/touch.json" <<'EOF'
{"owner": "Op-User", "laneIdentity": "lanes-app[bot]", "pages": [{"data": {"search": {"issueCount": 3, "pageInfo": {"hasNextPage": false}, "nodes": [
  {"__typename": "PullRequest", "number": 301,
   "acts": {"pageInfo": {"hasNextPage": false}, "nodes": [
     {"__typename": "PullRequestReview", "createdAt": "2026-07-19T10:00:00Z", "author": {"login": "op-user"}, "state": "APPROVED"},
     {"__typename": "PullRequestReview", "createdAt": "2026-07-19T10:05:00Z", "author": {"login": "someone"}, "state": "APPROVED"},
     {"__typename": "PullRequestReview", "createdAt": "2026-07-19T10:06:00Z", "author": {"login": "op-user"}, "state": "COMMENTED"},
     {"__typename": "MergedEvent", "createdAt": "2026-07-20T07:00:00Z", "actor": {"login": "op-user"}},
     {"__typename": "IssueComment", "createdAt": "2026-07-19T09:00:00Z", "author": {"login": "lanes-app"},
      "body": "<!-- work-items:escalation lane=pr-unblock kind=escalated -->\n<!-- pr-unblock resume-key=abc -->\n<!-- stop-reason lane=pr-unblock reason=design -->\n### pr-unblock / report-escalation\nHeld for a person: why.\nReason: `design`\n\n- Lane code: `ci-fix-round-cap`"}]},
   "labels": {"nodes": [
     {"__typename": "LabeledEvent", "createdAt": "2026-07-19T09:00:00Z", "actor": {"login": "lanes-app"}, "label": {"name": "needs-human"}},
     {"__typename": "UnlabeledEvent", "createdAt": "2026-07-19T12:30:00Z", "actor": {"login": "op-user"}, "label": {"name": "needs-human"}},
     {"__typename": "UnlabeledEvent", "createdAt": "2026-07-20T06:00:00Z", "actor": {"login": "op-user"}, "label": {"name": "do-not-merge"}}]}},
  {"__typename": "PullRequest", "number": 302,
   "acts": {"pageInfo": {"hasNextPage": false}, "nodes": [
     {"__typename": "IssueComment", "createdAt": "2026-07-19T11:00:00Z", "author": {"login": "mallory"},
      "body": "<!-- work-items:escalation lane=pr-merge kind=escalated -->\nspoof"},
     {"__typename": "IssueComment", "createdAt": "2026-07-18T23:00:00Z", "author": {"login": "lanes-app"},
      "body": "<!-- work-items:escalation lane=pr-merge kind=escalated -->\n<!-- babysit-merge-risk -->\nold"},
     {"__typename": "IssueComment", "createdAt": "2026-07-20T01:00:00Z", "author": {"login": "lanes-app"},
      "body": "<!-- work-items:escalation lane=pr-merge kind=escalated -->\n<!-- babysit-merge-risk -->\nUnattended merge risk."}]},
   "labels": {"nodes": [
     {"__typename": "LabeledEvent", "createdAt": "2026-07-17T08:00:00Z", "actor": {"login": "lanes-app"}, "label": {"name": "needs-human"}},
     {"__typename": "UnlabeledEvent", "createdAt": "2026-07-20T02:00:00Z", "actor": {"login": "other-person"}, "label": {"name": "needs-human"}},
     {"__typename": "UnlabeledEvent", "createdAt": "2026-07-20T03:00:00Z", "actor": {"login": "other-person"}, "label": {"name": "do-not-merge"}}]}},
  {"__typename": "Issue", "number": 303,
   "acts": {"pageInfo": {"hasNextPage": true}, "nodes": [
     {"__typename": "IssueComment", "createdAt": "2026-07-20T03:00:00Z", "author": {"login": "lanes-app"},
      "body": "<!-- work-items:escalation lane=work-resolve-issue kind=escalated -->\n<!-- work-resolve-issue outcome=pushback run=5 -->\nPushed back."},
     {"__typename": "IssueComment", "createdAt": "2026-07-19T05:00:00Z", "author": {"login": "lanes-app"},
      "body": "<!-- work-items:escalation lane=work-loop kind=ratify-c3 -->\nRatify?"}]},
   "labels": {"nodes": [
     {"__typename": "UnlabeledEvent", "createdAt": "2026-07-19T20:00:00Z", "actor": {"login": "op-user"}, "label": {"name": "needs-human"}}]}}
]}}}]}
EOF

rest_key() { printf '%s' "$1" | sed -E 's/[^A-Za-z0-9._-]/_/g'; }
rest_comment() { jq --arg body "$1" 'map(.body = $body)' "$SCRIPT_DIR/fixtures/rest-issue-comments.json"; }

cost_brief() {
  bash "$BRIEF" --now "$NOW" --counts-json "$TMP/counts.json" --pr-json "$TMP/pr.json" --behind-json "$TMP/behind.json" \
    --decisions-json "$TMP/decisions.json" --telemetry-json "$TMP/telemetry.json" --merged-json "$TMP/merged-clean.json" \
    --lane-runs-json "$TMP/lanes-empty.json" "$@" 2>&1
}

run_stub() {
  local mode="$1" stuck=() data=(--data-dir "${MB_DATA_DIR:-$TMP/data}")
  shift
  [[ -n "${MB_NO_DATA_DIR:-}" ]] && data=()
  [[ "$mode" == gql && -z "${MB_STUCK_LIVE:-}" ]] && stuck=(--stuck-json "$TMP/stuck-empty.json")
  [[ "$mode" == gql && -z "${MB_TOUCH_LIVE:-}" ]] && stuck+=(--touch-json "$TMP/touch-empty.json")
  [[ "$mode" == gql && -z "${MB_AGENT_DECIDED_LIVE:-}" ]] && stuck+=(--agent-decided-json "$TMP/agent-decided-empty.json")
  PATH="$GH_STUB_DIR:$PATH" MB_GH_MODE="$mode" MB_GH_FIXTURES="${MB_GH_FIXTURES:-$TMP/rest}" \
    bash "$BRIEF" --now "$NOW" --stale-hours 6 --repo "$FIXTURE_REPO" ${data[@]+"${data[@]}"} \
    "${COST_ARGS[@]}" ${stuck[@]+"${stuck[@]}"} "$@" 2>&1
}

mb_init_stubs() {
  GH_STUB_DIR="$TMP/gh-stub"
  mkdir -p "$GH_STUB_DIR"
  cat >"$GH_STUB_DIR/gh" <<'STUB'
#!/usr/bin/env bash
mode="${MB_GH_MODE:?MB_GH_MODE not set}"
blocked() {
  printf '{"message":"GitHub GraphQL is not available from Claude Code sessions. Use REST via `gh api repos/{owner}/{repo}/...` instead.","documentation_url":"https://example.invalid/docs"}\n'
  printf 'gh: GitHub GraphQL is not available from Claude Code sessions. (HTTP 403)\n' >&2
  exit 1
}
case "$mode" in
  blocked) blocked ;;
  fail)
    printf 'gh: boom, the upstream fell over (HTTP 500)\n' >&2
    exit 1
    ;;
  forbidden)
    printf '{"message":"Must have admin rights to the organization.","documentation_url":"https://example.invalid/docs","status":"403"}\n'
    printf 'gh: Must have admin rights to the organization. (HTTP 403)\n' >&2
    exit 1
    ;;
  rest)
    [[ "${1:-}" == "api" ]] || blocked
    shift
    [[ -n "${MB_GH_LOG:-}" ]] && printf '%s\n' "$*" >>"$MB_GH_LOG"
    path=""
    for a in "$@"; do
      [[ "$a" == repos/* || "$a" == orgs/* || "$a" == enterprises/* || "$a" == users/* ]] && path="$a"
    done
    [[ -n "$path" ]] || blocked
    key="$(printf '%s' "$path" | sed -E 's/[^A-Za-z0-9._-]/_/g')"
    f="${MB_GH_FIXTURES:?MB_GH_FIXTURES not set}/$key.json"
    if [[ -f "$f" ]]; then
      cat "$f"
      exit 0
    fi
    if [[ -f "${f%.json}.err" ]]; then
      cat "${f%.json}.err" >&2
      exit 1
    fi
    printf '{"message":"Not Found","documentation_url":"https://example.invalid/docs"}\n'
    printf 'gh: Not Found (HTTP 404) — no fixture %s\n' "$key" >&2
    exit 1
    ;;
  gql)
    san() { printf '%s' "$1" | sed -E 's/[^A-Za-z0-9._-]/_/g'; }
    serve() {
      local f="${MB_GH_FIXTURES:?MB_GH_FIXTURES not set}/$1.json"
      [[ -n "${MB_GH_LOG:-}" ]] && printf '%s\n' "$1" >>"$MB_GH_LOG"
      [[ -f "$f" ]] || {
        printf 'gh: no fixture %s (HTTP 404)\n' "$1" >&2
        exit 1
      }
      cat "$f"
    }
    if [[ "$1" == api && "$2" != graphql ]]; then
      for a in "$@"; do
        [[ "$a" == repos/* ]] && { serve "$(san "$a")"; exit 0; }
      done
    fi
    cmd="$1 $2"
    shift 2
    limit="" q="" label="" search=0 cursor="first" num="" paginate=0 squery=""
    while (($#)); do
      case "$1" in
        --limit) limit="$2"; shift ;;
        -q) q="$2"; shift ;;
        --label) label="$2"; shift ;;
        --search) search=1; shift ;;
        -f | -F)
          [[ "$2" == endCursor=* ]] && cursor="${2#endCursor=}"
          [[ "$2" == search=* ]] && squery="${2#search=}"
          shift
          ;;
        --json | --repo | --state) shift ;;
        --paginate) paginate=1 ;;
        *) num="$1" ;;
      esac
      shift
    done
    case "$cmd" in
      "api graphql")
        if [[ "$squery" == *" updated:"* ]]; then
          # The owner-touch section's per-day search: one page per call, keyed
          # by the day the updated: range starts on and the cursor.
          day="${squery#* updated:}"
          page="$(serve "api-graphql-touch-${day:0:10}-$(san "$cursor")")" || exit 1
          printf '%s\n' "$page"
          exit 0
        fi
        if [[ -n "$squery" ]]; then
          # The stuck section's label search: one page per call, keyed by the
          # label inside `label:"..."` and the cursor.
          lbl="${squery#*label:\"}"
          lbl="${lbl%\"}"
          page="$(serve "api-graphql-stuck-$(san "$lbl")-$(san "$cursor")")" || exit 1
          printf '%s\n' "$page"
          exit 0
        fi
        while :; do
          page="$(serve "api-graphql-$(san "$cursor")")" || exit 1
          printf '%s\n' "$page"
          ((paginate)) || exit 0
          cursor="$(jq -r 'if .data.repository.pullRequests.pageInfo.hasNextPage then .data.repository.pullRequests.pageInfo.endCursor else "" end' <<<"$page")"
          [[ -n "$cursor" ]] || exit 0
        done
        ;;
      "label list") key="label-list" ;;
      "pr list") key="pr-list" ;;
      "issue list")
        key="issue-list"
        [[ -n "$label" ]] && key="$key-label-$(san "$label")"
        ((search)) && key="$key-search"
        ;;
      "issue view") key="issue-view-$num" ;;
      *) key="$(san "$cmd")" ;;
    esac
    [[ "$cmd" == *" list" ]] && limit="${limit:-30}"
    body="$(serve "$key")" || exit 1
    [[ -n "$limit" ]] && body="$(jq --argjson n "$limit" 'if type == "array" then .[:$n] else . end' <<<"$body")"
    if [[ -n "$q" ]]; then jq -r "$q" <<<"$body"; else printf '%s\n' "$body"; fi
    ;;
  *)
    printf 'gh stub: unknown MB_GH_MODE %s\n' "$mode" >&2
    exit 2
    ;;
esac
STUB
  chmod +x "$GH_STUB_DIR/gh"

  cat >"$GH_STUB_DIR/az" <<'STUB'
#!/usr/bin/env bash
# The real az reads whatever its stdin holds; drain what is waiting, as it does.
while IFS= read -r -t 0.05 _; do :; done
[[ -n "${MB_AZ_LOG:-}" ]] && printf '%s\n' "$*" >>"$MB_AZ_LOG"
if [[ "${MB_AZ_MODE:-logged-out}" != serve ]]; then
  printf "ERROR: Please run 'az login' to setup account.\n" >&2
  exit 1
fi
case "$1 $2 $3" in
  "account show"*) key=account ;;
  "rest --method get")
    key=""
    [[ "$*" == *"/Microsoft.Consumption/budgets?"* ]] && key=budgets
    [[ "$*" == *"/Microsoft.CostManagement/scheduledActions?"* ]] && key=scheduledActions
    ;;
  "security pricing list") key=pricings ;;
  "rest --method post")
    # A next page of the cost query names its page in $skiptoken: key defenderCost_<n>.
    key=defenderCost
    if [[ "$*" == *"--url https://api.loganalytics.azure.com/v1/workspaces/"*"/query --resource https://api.loganalytics.io "* ]]; then
      key="$*"
      key="${key#*/v1/workspaces/}"
      key="laUsage/${key%%/query *}"
    elif [[ "$*" == *'$skiptoken='* ]]; then
      token="$*"
      token="${token##*\$skiptoken=}"
      key="defenderCost_${token%% *}"
    fi
    ;;
  "monitor log-analytics workspace") key=workspaces ;;
  "monitor activity-log list") key=activity ;;
  "security secure-scores list") key=secureScores ;;
  "advisor recommendation list")
    key=""
    [[ " $* " == *" --category Security "* ]] && key=advisorSecurity
    [[ " $* " == *" --category Cost "* ]] && key=advisorCost
    ;;
  *) key="" ;;
esac
if [[ -z "$key" ]] || ! jq -e --arg k "$key" 'getpath($k | split("/")) != null' "${MB_AZ_FIXTURE:?MB_AZ_FIXTURE not set}" >/dev/null; then
  printf 'ERROR: (NotFound) az stub has no answer for: %s\n' "$*" >&2
  exit 1
fi
if jq -e --arg k "$key" 'getpath($k | split("/")) | objects | has("__error")' "$MB_AZ_FIXTURE" >/dev/null; then
  printf 'ERROR: %s\n' "$(jq -r --arg k "$key" 'getpath($k | split("/")).__error' "$MB_AZ_FIXTURE")" >&2
  exit 1
fi
jq --arg k "$key" 'getpath($k | split("/"))' "$MB_AZ_FIXTURE"
STUB
  chmod +x "$GH_STUB_DIR/az"

  COST_ARGS=("${CLEAR_COST_ARGS[@]}")
}

mb_init_rest_fixtures() {
  REST="$TMP/rest"
  mkdir -p "$REST"
  R="repos/$FIXTURE_REPO"
  cat >"$REST/$(rest_key "$R/labels?per_page=100").json" <<'EOF'
[{"name": "status: ready"}, {"name": "needs-human"}, {"name": "needs-owner-decision"}]
EOF
  cat >"$REST/$(rest_key "$R/issues?state=open&per_page=100&labels=status%3A%20ready").json" <<'EOF'
[{"number": 1, "title": "a"}, {"number": 2, "title": "b"}, {"number": 3, "title": "pr", "pull_request": {"url": "x"}}]
EOF
  cat >"$REST/$(rest_key "$R/issues?state=open&per_page=100&labels=needs-human").json" <<'EOF'
[{"number": 4, "title": "c"}]
EOF
  cat >"$REST/$(rest_key "$R/issues?state=open&per_page=100&labels=needs-owner-decision").json" <<'EOF'
[{"number": 42, "title": "pick a store", "html_url": "http://x/i/42", "body": "Options weighed."}]
EOF
  rest_comment "RECOMMENDED: option B." >"$REST/$(rest_key "$R/issues/42/comments?per_page=100").json"
  cat >"$REST/$(rest_key "$R/pulls?state=open&per_page=100").json" <<'EOF'
[{"number": 9, "title": "blocked one"}, {"number": 8, "title": "draft one"}, {"number": 7, "title": "clean one"}]
EOF
  cat >"$REST/$(rest_key "$R/pulls/7").json" <<'EOF'
{"number": 7, "title": "clean one", "html_url": "http://x/7", "draft": false, "mergeable": true, "mergeable_state": "clean",
 "base": {"ref": "release/1.x"}, "head": {"sha": "7777777777777777777777777777777777777777"}}
EOF
  cat >"$REST/$(rest_key "$R/compare/release%2F1.x...7777777777777777777777777777777777777777?per_page=1").json" <<'EOF'
{"status": "diverged", "ahead_by": 1, "behind_by": 2}
EOF
  cat >"$REST/$(rest_key "$R/pulls/8").json" <<'EOF'
{"number": 8, "title": "draft one", "html_url": "http://x/8", "draft": true, "mergeable": true, "mergeable_state": "clean"}
EOF
  cat >"$REST/$(rest_key "$R/pulls/9").json" <<'EOF'
{"number": 9, "title": "blocked one", "html_url": "http://x/9", "draft": false, "mergeable": true, "mergeable_state": "blocked"}
EOF
  cat >"$REST/$(rest_key "$R/issues?state=open&per_page=100").json" <<'EOF'
[{"number": 49, "title": "Track work-loop loop-lane telemetry", "body": "<!-- harness-ops:lane-telemetry marker=work-loop -->\nPer-lane tracking.", "labels": [{"name": "recurring"}]},
 {"number": 51, "title": "unrelated", "body": "", "labels": []},
 {"number": 50, "title": "Track loop-lane telemetry across running lanes", "body": "<!-- harness-ops:lane-telemetry -->\nRunning per-lane status.", "labels": [{"name": "recurring"}]},
 {"number": 52, "title": "Track loop-lane telemetry (PR)", "body": "<!-- harness-ops:lane-telemetry -->", "labels": [{"name": "recurring"}], "pull_request": {"url": "x"}}]
EOF
  rest_comment $'<!-- harness-ops:lane-telemetry marker=lane:babysit -->\n- lane: babysit\n- last-cycle: 2026-07-20T06:30Z\n- flags: none' \
    >"$REST/$(rest_key "$R/issues/50/comments?per_page=100").json"
  cat >"$REST/$(rest_key "$R/actions/workflows?per_page=100").json" <<'EOF'
{"total_count": 4, "workflows": [{"path": ".github/workflows/intake-triage.yml"}, {"path": ".github/workflows/ci.yml"}, {"path": ".github/workflows/pr-unblock.yml"}, {"path": ".github/workflows/pr-review-main.yml"}]}
EOF
  cat >"$REST/$(rest_key "$R/actions/workflows/pr-review-main.yml/runs?created=>=2026-07-13&per_page=100").json" <<'EOF'
{"total_count": 2, "workflow_runs": [{"id": 99, "html_url": "http://x/runs/99", "event": "push", "display_title": "main", "head_sha": "p1", "status": "completed", "conclusion": "success", "created_at": "2026-07-19T00:00:00Z"}]}
EOF
  printf '%s\n' '{"total_count": 1, "workflow_runs": []}' \
    >"$REST/$(rest_key "$R/actions/workflows/pr-review-main.yml/runs?created=2026-07-18&per_page=100").json"
  for d in 13 14 15 16 17 20; do
    printf '%s\n' '{"total_count": 0, "workflow_runs": []}' \
      >"$REST/$(rest_key "$R/actions/workflows/pr-review-main.yml/runs?created=2026-07-$d&per_page=100").json"
  done
  cat >"$REST/$(rest_key "$R/actions/workflows/pr-review-main.yml/runs?created=2026-07-19&per_page=100").json" <<'EOF'
{"total_count": 2, "workflow_runs": [{"id": 99, "html_url": "http://x/runs/99", "event": "push", "display_title": "main", "head_sha": "p1", "status": "completed", "conclusion": "success", "created_at": "2026-07-19T00:00:00Z"}, {"id": 98, "html_url": "http://x/runs/98", "event": "push", "display_title": "main", "head_sha": "p0", "status": "completed", "conclusion": "success", "created_at": "2026-07-19T00:00:00Z"}]}
EOF
  cat >"$REST/$(rest_key "$R/actions/runs/98/jobs?per_page=100").json" <<'EOF'
{"total_count": 0, "jobs": []}
EOF
  cat >"$REST/$(rest_key "$R/actions/runs/99/jobs?per_page=100").json" <<'EOF'
{"total_count": 1, "jobs": [{"id": 990, "name": "Review Handoffs"}]}
EOF
  cat >"$REST/$(rest_key "$R/check-runs/990/annotations?per_page=100").json" <<'EOF'
[]
EOF
  cat >"$REST/$(rest_key "$R/actions/workflows/pr-unblock.yml/runs?created=>=2026-07-13&per_page=100").json" <<'EOF'
{"total_count": 1, "workflow_runs": [{"id": 88, "html_url": "http://x/runs/88", "event": "pull_request", "display_title": "PR R", "head_sha": "r1", "status": "completed", "conclusion": "success", "created_at": "2026-07-19T00:00:00Z"}]}
EOF
  cat >"$REST/$(rest_key "$R/actions/runs/88/jobs?per_page=100").json" <<'EOF'
{"total_count": 2, "jobs": [{"id": 881, "name": "Publish Feedback / Run"}, {"id": 880, "name": "Resolve Conflicts / Run"}]}
EOF
  cat >"$REST/$(rest_key "$R/check-runs/881/annotations?per_page=100").json" <<'EOF'
[]
EOF
  cat >"$REST/$(rest_key "$R/check-runs/880/annotations?per_page=100").json" <<'EOF'
[{"message": "pr-unblock completed. lane-outcome {\"v\":1,\"lane\":\"resolve-conflicts\",\"outcome\":\"success\",\"credential\":{\"secret\":\"CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\"},\"turns\":7,\"maxTurns\":40,\"models\":[\"claude-sonnet-5\"]} Findings (if any) are in the PR comments."}]
EOF
  cat >"$REST/$(rest_key "$R/actions/workflows/intake-triage.yml/runs?created=>=2026-07-13&per_page=100").json" <<'EOF'
{"total_count": 1, "workflow_runs": [{"id": 77, "html_url": "http://x/runs/77", "event": "issues", "display_title": "Issue R", "head_sha": "m1", "status": "completed", "conclusion": "failure", "created_at": "2026-07-19T00:00:00Z"}]}
EOF
  cat >"$REST/$(rest_key "$R/actions/runs/77/jobs?per_page=100").json" <<'EOF'
{"total_count": 1, "jobs": [{"id": 770}]}
EOF
  cat >"$REST/$(rest_key "$R/check-runs/770/annotations?per_page=100").json" <<'EOF'
[{"message": "Process completed with exit code 1."}, {"message": "intake-triage exited with: failure. lane-outcome {\"v\":1,\"lane\":\"intake-triage\",\"outcome\":\"failure\",\"credential\":{\"secret\":\"CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\"},\"class\":\"rate-limit\"}"}]
EOF
  printf 'jobs:\n  t:\n    steps:\n      - uses: anthropics/claude-code-action@v1\n' \
    >"$REST/$(rest_key "$R/contents/.github/workflows/intake-triage.yml").json"
  printf 'jobs:\n  t:\n    steps:\n      - uses: "anthropics/claude-code-action@v1"\n' \
    >"$REST/$(rest_key "$R/contents/.github/workflows/pr-review-main.yml").json"
  printf 'jobs:\n  t:\n    steps:\n      - uses: anthropics/claude-code-base-action@0123abc\n' \
    >"$REST/$(rest_key "$R/contents/.github/workflows/pr-unblock.yml").json"
  printf 'jobs:\n  t:\n    steps:\n      - run: make test\n' >"$REST/$(rest_key "$R/contents/.github/workflows/ci.yml").json"
}

mb_init_cost_alert_fixtures() {
  ALERT_CONFIG=(--actions-included-minutes 3000 --actions-included-storage-gb 2 --forecast-alert 50
    --required-budgets "under-cap, missing-budget,ending-soon" --anomaly-alert anomaly-example)
  cat >"$TMP/billing-usage-alert.json" <<'EOF'
{"usageItems": [
  {"date": "2026-07-01T00:00:00Z", "product": "actions", "sku": "Actions Linux", "unitType": "Minutes", "quantity": 1600, "repositoryName": "app-private", "grossAmount": 5, "discountAmount": 1.544, "netAmount": 3.456},
  {"date": "2026-07-01T00:00:00Z", "product": "actions", "sku": "Actions storage", "unitType": "GigabyteHours", "quantity": 800, "repositoryName": "app-private", "grossAmount": 1, "discountAmount": 1, "netAmount": 0},
  {"date": "2026-07-01T00:00:00Z", "product": "git_lfs", "sku": "Git LFS Storage", "unitType": "GigabyteHours", "quantity": 4, "repositoryName": "app-private", "grossAmount": 0.2, "discountAmount": 0.2, "netAmount": 0}
]}
EOF
  cat >"$TMP/billing-budgets-alert.json" <<'EOF'
{"budgets": [
  {"id": "b1", "budget_product_sku": "actions", "budget_amount": 25, "prevent_further_usage": true},
  {"id": "b2", "budget_product_sku": "codespaces", "budget_amount": 0, "prevent_further_usage": false},
  {"id": "b3", "budget_product_sku": "packages", "budget_amount": 0, "prevent_further_usage": true}
], "has_next_page": true}
EOF
  cat >"$TMP/org-scan-alert.json" <<'EOF'
{"admins": ["owner-example"], "partial": 0, "repos": [
  {"name": "app-private", "visibility": "private", "archived": false, "collaborators": ["owner-example", "contractor-example"],
   "workflows": [{"path": ".github/workflows/merge.yml", "text": "on:\n  pull_request_target: # reviewed\njobs:\n  t:\n    steps:\n      - env:\n          K: ${{ secrets.EXAMPLE_CLAUDE_KEY }}\n"},
                 {"path": ".github/workflows/after.yml", "text": "on: [workflow_run]\njobs:\n  t:\n    steps:\n      - run: echo ${{ secrets['OTHER_CLAUDE_TOKEN'] }}\n"},
                 {"path": ".github/workflows/commented.yml", "text": "on:\n  push:\n# on: pull_request_target\njobs:\n  t:\n    steps:\n      - run: echo ${{ secrets.THIRD_CLAUDE_KEY }} ${{ github.event.workflow_run.id }}\n"}]}
]}
EOF
  jq --slurpfile la "$LA_CAPTURE" --argjson uncapped "$(la_usage '[["2026-07-13T00:00:00Z", 0.1]]')" '.budgets.value = [
      {"name": "at-cap", "properties": {"amount": 50, "currentSpend": {"amount": 50, "unit": "USD"}, "forecastSpend": {"amount": 50, "unit": "USD"},
       "timePeriod": {"endDate": "2030-01-01T00:00:00Z"}}},
      {"name": "under-cap", "properties": {"amount": 50, "currentSpend": {"amount": 49.99, "unit": "USD"}, "forecastSpend": {"amount": 49.99, "unit": "USD"},
       "timePeriod": {"endDate": "2030-01-01T00:00:00Z"}}},
      {"name": "forecast-high", "properties": {"amount": 200, "currentSpend": {"amount": 10, "unit": "USD"}, "forecastSpend": {"amount": 60, "unit": "USD"},
       "timePeriod": {"endDate": "2030-01-01T00:00:00Z"}}},
      {"name": "ending-soon", "properties": {"amount": 200, "currentSpend": {"amount": 1, "unit": "USD"}, "forecastSpend": {"amount": 2, "unit": "USD"},
       "timePeriod": {"endDate": "2026-08-01T00:00:00Z"}}}]
  | .scheduledActions.value[0].properties.status = "Disabled"
  | .workspaces = [{"name": "log-busy", "customerId": "22222222-2222-2222-2222-222222222222", "workspaceCapping": {"dailyQuotaGb": 1.0}},
                   {"name": "log-uncapped", "customerId": "33333333-3333-3333-3333-333333333333", "workspaceCapping": {"dailyQuotaGb": -1}}]
  | .laUsage = {"22222222-2222-2222-2222-222222222222": ($la[0] | .tables[0].columns |= reverse | .tables[0].rows = [[0.6, "2026-07-12T00:00:00Z"]]),
                "33333333-3333-3333-3333-333333333333": $uncapped}
  | .pricings.value[0].pricingTier = "Standard"
  | .defenderCost.properties.rows += [[4.2, "Microsoft Defender for Cloud", "Microsoft Defender for Servers", "USD"],
                                       [1.3, "Other", "Security Center", "USD"]]
  | .activity += [
      {"operationName": {"value": "Microsoft.Authorization/roleAssignments/write"}, "caller": "a@example.invalid", "eventTimestamp": "2026-07-20T01:00:00Z"},
      {"operationName": {"value": "Microsoft.Authorization/roleAssignments/write"}, "caller": "b@example.invalid", "eventTimestamp": "2026-07-20T03:05:00Z"},
      {"operationName": {"value": "microsoft.security/pricings/write"}, "caller": "c@example.invalid", "eventTimestamp": "2026-07-19T23:00:00Z"},
      {"operationName": {"value": "Microsoft.Authorization/policyAssignments/write"}, "caller": "d@example.invalid", "eventTimestamp": "2026-07-19T22:00:00Z"}]' \
    "$TMP/azure-clear.json" >"$TMP/azure-alert.json"
  cat >"$TMP/billing-403.json" <<'EOF'
{"message": "Must have admin rights to the organization.", "documentation_url": "https://example.invalid/docs", "status": "403"}
EOF
}

mb_finish() {
  local name="$1"
  echo
  if ((FAILED > 0)); then
    printf '%s: %d case(s) FAILED\n' "$name" "$FAILED" >&2
    exit 1
  fi
  printf '%s: all %d cases passed\n' "$name" "$CASE_NUM"
}
