#!/usr/bin/env bash
# test-scope: plugins/work-items/skills/morning-brief/scripts/morning-brief.sh plugins/work-items/skills/morning-brief/scripts/lib/* plugins/work-items/lib/yaml-subset.awk plugins/work-items/skills/morning-brief/morning-brief-test-lib.sh plugins/work-items/skills/morning-brief/fixtures/az-rest-la-usage-query.json plugins/work-items/skills/morning-brief/fixtures/gh-issue-view-comments.json plugins/work-items/skills/morning-brief/fixtures/rest-issue-comments.json plugins/work-items/skills/morning-brief/fixtures/rest-open-issues.json plugins/work-items/skills/morning-brief/fixtures/gh-enterprise-billing-usage-summary.json plugins/work-items/skills/morning-brief/fixtures/gh-enterprise-billing-budgets.json plugins/work-items/tools/work-item-tracker/adapters/github/fixtures/gh-planning-statuses.json plugins/work-items/tools/work-item-tracker/adapters/github/fixtures/gh-issue-native-status-rest.json
# shellcheck disable=SC2154  # shared fixtures and counters come from morning-brief-test-lib.sh
# shellcheck source=morning-brief-test-lib.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/morning-brief-test-lib.sh"
mb_init_stubs
mb_init_rest_fixtures
mb_init_cost_alert_fixtures

OUT_COST_ALERT="$(cost_brief --billing-usage-json "$TMP/billing-usage-alert.json" --billing-budgets-json "$TMP/billing-budgets-alert.json" \
  --org-scan-json "$TMP/org-scan-alert.json" --azure-json "$TMP/azure-alert.json" "${ALERT_CONFIG[@]}")"
COST_ALERT="$(section "$OUT_COST_ALERT" "== Cost")"

COST_LIVE="$TMP/rest-cost"
mkdir -p "$COST_LIVE"
cp "$REST/"*.json "$COST_LIVE/"
cp "$TMP/billing-usage-alert.json" "$COST_LIVE/$(rest_key "orgs/example/settings/billing/usage?year=2026&month=7").json"
cp "$TMP/billing-budgets-alert.json" "$COST_LIVE/$(rest_key "orgs/example/settings/billing/budgets?per_page=100").json"
jq '[.repos[] | {name, visibility, archived, default_branch: "main"}]' "$TMP/org-scan-alert.json" \
  >"$COST_LIVE/$(rest_key "orgs/example/repos?per_page=100&type=all").json"
jq '[.admins[] | {login: .}]' "$TMP/org-scan-alert.json" >"$COST_LIVE/$(rest_key "orgs/example/members?role=admin&per_page=100").json"
while IFS= read -r scan_repo; do
  jq --arg r "$scan_repo" '[.repos[] | select(.name == $r) | .collaborators[] | {login: .}]' "$TMP/org-scan-alert.json" \
    >"$COST_LIVE/$(rest_key "repos/example/$scan_repo/collaborators?affiliation=direct&per_page=100").json"
  jq --arg r "$scan_repo" '[.repos[] | select(.name == $r) | .workflows[] | {name: (.path | sub(".*/"; "")), type: "file"}]' \
    "$TMP/org-scan-alert.json" >"$COST_LIVE/$(rest_key "repos/example/$scan_repo/contents/.github/workflows?ref=main").json"
  while IFS= read -r scan_file; do
    jq -j --arg r "$scan_repo" --arg f "$scan_file" '.repos[] | select(.name == $r) | .workflows[] | select(.path | endswith("/" + $f)) | .text' \
      "$TMP/org-scan-alert.json" >"$COST_LIVE/$(rest_key "repos/example/$scan_repo/contents/.github/workflows/$scan_file?ref=main").json"
  done < <(jq -r --arg r "$scan_repo" '.repos[] | select(.name == $r) | .workflows[].path | sub(".*/"; "")' "$TMP/org-scan-alert.json")
done < <(jq -r '.repos[].name' "$TMP/org-scan-alert.json")
COST_ARGS=("${ALERT_CONFIG[@]}")
OUT_COST_LIVE="$(MB_GH_FIXTURES="$COST_LIVE" MB_AZ_MODE=serve MB_AZ_FIXTURE="$TMP/azure-alert.json" MB_AZ_LOG="$TMP/az-log" run_stub rest)"
COST_ARGS=("${CLEAR_COST_ARGS[@]}")
if [[ "$(section "$OUT_COST_LIVE" "== Cost")" == "$COST_ALERT" ]]; then
  pass "cost live: gh and az reads render the cost section as the fixtures do"
else
  fail "cost live: gh and az reads render the cost section as the fixtures do" "$COST_ALERT" "$(section "$OUT_COST_LIVE" "== Cost")"
fi
AZ_LOG="$(cat "$TMP/az-log")"
assert_eq "cost live: one account read and eleven subscription reads" "12" "$(grep -c . <<<"$AZ_LOG")"
assert_eq "cost live: the one ARM POST is the Cost Management query" \
  "rest --method post --url https://management.azure.com/subscriptions/00000000-0000-0000-0000-000000000001/providers/Microsoft.CostManagement/query?api-version=2023-11-01" \
  "$(grep -- "--method post --url https://management" <<<"$AZ_LOG" | sed 's/ --body .*//')"
assert_contains "cost live: the query sums month-to-date actual cost by service and meter category" "$AZ_LOG" \
  '--body {"type":"ActualCost","timeframe":"MonthToDate","dataset":{"granularity":"Daily","aggregation":{"cost":{"name":"Cost","function":"Sum"}},"grouping":[{"type":"Dimension","name":"ServiceName"},{"type":"Dimension","name":"MeterCategory"}]}}'
assert_eq "cost live: every read after account show names its subscription" "11" \
  "$(grep -c -- "--subscription 00000000-0000-0000-0000-000000000001 --only-show-errors -o json" <<<"$AZ_LOG")"
assert_contains "cost live: the activity log is read for the last day" "$AZ_LOG" "monitor activity-log list --offset 1d --max-events 1000"
assert_not_contains "cost live: Advisor is never refreshed" "$AZ_LOG" "--refresh"
assert_not_contains "cost live: Resource Graph is never called" "$AZ_LOG" "graph"
assert_contains "cost live: budgets with their forecast are read with a GET" "$AZ_LOG" \
  "rest --method get --url https://management.azure.com/subscriptions/00000000-0000-0000-0000-000000000001/providers/Microsoft.Consumption/budgets?api-version=2024-08-01"
assert_contains "cost live: each workspace's Usage table is queried for its peak day through the core az rest" "$AZ_LOG" \
  'rest --method post --url https://api.loganalytics.azure.com/v1/workspaces/22222222-2222-2222-2222-222222222222/query --resource https://api.loganalytics.io --body {"query":"Usage | where TimeGenerated > ago(31d)'
assert_eq "cost live: one Usage query per workspace" "2" "$(grep -c -- "--url https://api.loganalytics.azure.com/" <<<"$AZ_LOG")"
assert_not_contains "cost live: no az extension command runs" "$AZ_LOG" "log-analytics query"

jq '.pricings.value[0].pricingTier = "Standard" | .defenderCost.properties.rows = [[7, "Storage", "Storage", "USD"]]' \
  "$TMP/azure-clear.json" >"$TMP/azure-plan-no-charge.json"
OUT_PLAN="$(cost_brief --billing-usage-json "$TMP/billing-usage-clear.json" --billing-budgets-json "$TMP/billing-budgets-clear.json" \
  --azure-json "$TMP/azure-plan-no-charge.json")"
COST_PLAN="$(section "$OUT_PLAN" "== Cost")"
assert_exit "defender: a plan off Free with no charge fails nothing" 0 "$(
  cost_brief --billing-usage-json "$TMP/billing-usage-clear.json" --billing-budgets-json "$TMP/billing-budgets-clear.json" \
    --org-scan-json "$TMP/org-scan-clear.json" --azure-json "$TMP/azure-plan-no-charge.json" >/dev/null
  echo $?
)"
assert_contains "defender: the plan off Free is listed as INFO" "$COST_PLAN" "INFO       Azure Defender plans: not Free: VirtualMachines (Standard)"
assert_contains "defender: no Defender cost rows is OK" "$COST_PLAN" "OK         Azure Defender charges, month to date: no Defender cost rows"
assert_not_contains "defender: a plan off Free with no charge raises no ALERT" "$COST_PLAN" "ALERT"
assert_contains "data date: rows with no usage date never read as no usage rows" "$COST_PLAN" \
  "of 100 USD; usage data date unread; read 2026-07-20T08:00Z UTC"
jq '.defenderCost.properties.rows = []' "$TMP/azure-clear.json" >"$TMP/azure-no-rows.json"
assert_contains "data date: a query with no rows says so" "$(section "$(cost_brief --azure-json "$TMP/azure-no-rows.json")" "== Cost")" \
  "of 100 USD; no usage rows this month; read 2026-07-20T08:00Z UTC"

jq '.defenderCost = {"__error": "Too Many Requests(Too many requests. Please retry.)"}' "$TMP/azure-clear.json" >"$TMP/azure-429.json"
COST_ARGS=(--billing-usage-json "$TMP/billing-usage-clear.json" --billing-budgets-json "$TMP/billing-budgets-clear.json")
OUT_429="$(MB_GH_FIXTURES="$COST_LIVE" MB_AZ_MODE=serve MB_AZ_FIXTURE="$TMP/azure-429.json" run_stub rest)"
COST_ARGS=("${CLEAR_COST_ARGS[@]}")
assert_contains "defender: a throttled cost query is UNREADABLE with the error" "$(section "$OUT_429" "== Cost")" \
  "UNREADABLE Azure Defender charges, month to date: Too Many Requests(Too many requests. Please retry.)"
assert_contains "defender: a throttled query counts the cost section as lost" "$OUT_429" "6 of 11 sections unreadable: stuck stranded landed agent-decided touches cost"
jq '.defenderCost = {"properties": {"columns": [{"name": "ServiceName"}], "rows": []}}' "$TMP/azure-clear.json" >"$TMP/azure-cost-bad.json"
assert_contains "defender: a cost response without its columns is UNREADABLE" "$(section "$(cost_brief --billing-usage-json "$TMP/billing-usage-clear.json" \
  --billing-budgets-json "$TMP/billing-budgets-clear.json" --azure-json "$TMP/azure-cost-bad.json")" "== Cost")" \
  "UNREADABLE Azure Defender charges, month to date: could not parse the defenderCost response"

jq '.usageItems[1] |= del(.netAmount)' "$TMP/billing-usage-clear.json" >"$TMP/billing-usage-no-net.json"
jq '.budgets.value[0].properties |= del(.currentSpend)' "$TMP/azure-clear.json" >"$TMP/azure-no-spend.json"
COST_MISSING="$(section "$(cost_brief --billing-usage-json "$TMP/billing-usage-no-net.json" --billing-budgets-json "$TMP/billing-budgets-clear.json" \
  --azure-json "$TMP/azure-no-spend.json")" "== Cost")"
assert_contains "fail closed: a usage item with no netAmount is UNREADABLE" "$COST_MISSING" \
  "UNREADABLE GitHub usage 2026-07: could not parse the billing usage"
assert_contains "fail closed: an Azure budget with no currentSpend is UNREADABLE" "$COST_MISSING" \
  "UNREADABLE Azure budgets: could not parse the budgets response"

printf '{"message": "Resource protected by organization SAML enforcement. You must grant your Personal Access token access to this organization.", "documentation_url": "https://example.invalid/docs", "status": "403"}\n' >"$TMP/billing-403-sso.json"
printf '{"message": "API rate limit exceeded for user ID 1.", "documentation_url": "https://example.invalid/docs", "status": "403"}\n' >"$TMP/billing-403-rate.json"
COST_403_OTHER="$(section "$(cost_brief --billing-usage-json "$TMP/billing-403-sso.json" --billing-budgets-json "$TMP/billing-403-rate.json" \
  --azure-json "$TMP/azure-clear.json")" "== Cost")"
assert_contains "403: SAML enforcement is UNREADABLE" "$COST_403_OTHER" \
  "UNREADABLE GitHub usage 2026-07: Resource protected by organization SAML enforcement."
assert_contains "403: a rate limit is UNREADABLE" "$COST_403_OTHER" "UNREADABLE GitHub budgets: API rate limit exceeded for user ID 1."
assert_not_contains "403: neither reads as a missing org admin" "$COST_403_OTHER" "org admin needed"

COST_SUB_FAIL="$(section "$(PATH="$GH_STUB_DIR:$PATH" cost_brief --subscription 00000000-0000-0000-0000-000000000009 \
  --billing-usage-json "$TMP/billing-usage-clear.json" --billing-budgets-json "$TMP/billing-budgets-clear.json")" "== Cost")"
assert_contains "subscription: a named subscription az cannot read is UNREADABLE" "$COST_SUB_FAIL" \
  "UNREADABLE Azure subscription 00000000-0000-0000-0000-000000000009: Please run 'az login' to setup account."
assert_not_contains "subscription: a named subscription is never skipped" "$COST_SUB_FAIL" "SKIPPED    Azure"

jq 'del(.account)' "$TMP/azure-clear.json" >"$TMP/azure-skip.json"
COST_ARGS=(--billing-usage-json "$TMP/billing-403.json" --billing-budgets-json "$TMP/billing-403.json" --azure-json "$TMP/azure-skip.json")
OUT_ALL_SKIP="$(run_stub blocked)"
RC_ALL_SKIP=$?
COST_ARGS=("${CLEAR_COST_ARGS[@]}")
assert_exit "no data: seven lost sections beside a cost section of UNREADABLE lines exit 5" 5 "$RC_ALL_SKIP"
assert_contains "no data: the refused billing lines carry no data" "$(section "$OUT_ALL_SKIP" "== Cost")" \
  "UNREADABLE GitHub usage 2026-07: org admin needed"

jq '.budgets[1] |= del(.prevent_further_usage)' "$TMP/billing-budgets-clear.json" >"$TMP/billing-budgets-no-stop.json"
jq '.activity += [{"caller": "x@example.invalid", "eventTimestamp": "2000-01-01T00:00:00Z"}]
  | .defenderCost.properties.rows += [[9, null, null, "USD"]]' "$TMP/azure-clear.json" >"$TMP/azure-unclassified.json"
COST_UNCLASSIFIED="$(section "$(cost_brief --billing-usage-json "$TMP/billing-usage-clear.json" \
  --billing-budgets-json "$TMP/billing-budgets-no-stop.json" --azure-json "$TMP/azure-unclassified.json")" "== Cost")"
assert_contains "fail closed: a budget with no prevent_further_usage is UNREADABLE" "$COST_UNCLASSIFIED" \
  "UNREADABLE GitHub budgets: could not parse the billing budgets"
assert_not_contains "fail closed: a missing stop flag never reads as off" "$COST_UNCLASSIFIED" "stop at limit off"
assert_contains "fail closed: an activity event with no operation is UNREADABLE" "$COST_UNCLASSIFIED" \
  "UNREADABLE Azure activity, last 24h: could not parse the activity response"
assert_contains "fail closed: a cost row naming no service or meter category is UNREADABLE" "$COST_UNCLASSIFIED" \
  "UNREADABLE Azure Defender charges, month to date: could not parse the defenderCost response"

jq --slurpfile la "$LA_CAPTURE" '.activity += [{"operationName": {"value": ""}, "caller": "x@example.invalid", "eventTimestamp": "2000-01-01T00:00:00Z"}]
  | .defenderCost.properties.rows += [[9, [3, 5, 7], 4, "USD"]]
  | .workspaces += [{"name": "log-path", "customerId": "../../other", "workspaceCapping": {"dailyQuotaGb": 1.0}},
                    {"name": "log-partial", "customerId": "44444444-4444-4444-4444-444444444444", "workspaceCapping": {"dailyQuotaGb": 1.0}}]
  | .laUsage["11111111-1111-1111-1111-111111111111"] = ($la[0] | .tables = [])
  | .laUsage["44444444-4444-4444-4444-444444444444"] = ($la[0] | .error = {"code": "PartialError", "details": []})' \
  "$TMP/azure-clear.json" >"$TMP/azure-wrong-types.json"
COST_WRONG_TYPES="$(section "$(cost_brief --billing-usage-json "$TMP/billing-usage-clear.json" \
  --billing-budgets-json "$TMP/billing-budgets-clear.json" --azure-json "$TMP/azure-wrong-types.json")" "== Cost")"
assert_contains "fail closed: a cost row whose names are not strings is UNREADABLE" "$COST_WRONG_TYPES" \
  "UNREADABLE Azure Defender charges, month to date: could not parse the defenderCost response"
assert_not_contains "fail closed: such a row never reads as no Defender cost rows" "$COST_WRONG_TYPES" "no Defender cost rows"
assert_contains "fail closed: an activity event with an empty operation is UNREADABLE" "$COST_WRONG_TYPES" \
  "UNREADABLE Azure activity, last 24h: could not parse the activity response"
assert_contains "fail closed: a Log Analytics response with no result table is UNREADABLE" "$COST_WRONG_TYPES" \
  "UNREADABLE Azure Log Analytics log-example: could not parse the Log Analytics response"
assert_contains "fail closed: a workspace id that is not a GUID is never put in the query URL" "$COST_WRONG_TYPES" \
  "UNREADABLE Azure Log Analytics log-path: workspace customerId is not a GUID"
assert_contains "fail closed: a partial Log Analytics result is UNREADABLE, never a peak" "$COST_WRONG_TYPES" \
  "UNREADABLE Azure Log Analytics log-partial: the Log Analytics query returned PartialError"

NO_AZ_PATH="$TMP/no-az-bin"
mkdir -p "$NO_AZ_PATH"
IFS=: read -ra _path_dirs <<<"$PATH"
for _d in "${_path_dirs[@]}"; do
  for _f in "$_d"/*; do
    [[ "${_f##*/}" != az && -x "$_f" && ! -e "$NO_AZ_PATH/${_f##*/}" ]] && ln -s "$_f" "$NO_AZ_PATH/${_f##*/}"
  done
done
if PATH="$NO_AZ_PATH" command -v az >/dev/null 2>&1; then
  fail "no az: a PATH without az could be built" "az absent" "$(PATH="$NO_AZ_PATH" command -v az)"
else
  COST_NO_AZ_BIN="$(section "$(PATH="$NO_AZ_PATH" cost_brief --org example --org-scan-json "$TMP/org-scan-clear.json" \
    --billing-usage-json "$TMP/billing-usage-clear.json" --billing-budgets-json "$TMP/billing-budgets-clear.json")" "== Cost")"
  assert_eq "no az: without --subscription every Azure line is UNREADABLE" "10" \
    "$(grep -c "^  UNREADABLE Azure .*: az not installed; install az$" <<<"$COST_NO_AZ_BIN")"
  assert_eq "no az: no Azure line is SKIPPED" "0" "$(grep -c SKIPPED <<<"$COST_NO_AZ_BIN")"
  COST_NO_AZ_SUB="$(section "$(PATH="$NO_AZ_PATH" cost_brief --subscription 00000000-0000-0000-0000-000000000009 \
    --billing-usage-json "$TMP/billing-usage-clear.json" --billing-budgets-json "$TMP/billing-budgets-clear.json")" "== Cost")"
  assert_contains "no az: with --subscription Azure is UNREADABLE" "$COST_NO_AZ_SUB" \
    "UNREADABLE Azure subscription 00000000-0000-0000-0000-000000000009: az not installed; install az"
  assert_eq "no az: with --subscription every Azure line is UNREADABLE" "10" "$(grep -c "^  UNREADABLE Azure " <<<"$COST_NO_AZ_SUB")"
fi

jq '.account.name = "sub\u001b]0;title\u0007-example\u001b[31m" | .pricings = {"__error": "boom\u001b[2Jcleared"}' \
  "$TMP/azure-clear.json" >"$TMP/azure-escapes.json"
COST_ARGS=(--billing-usage-json "$TMP/billing-usage-clear.json" --billing-budgets-json "$TMP/billing-budgets-clear.json")
COST_ESC="$(section "$(MB_GH_FIXTURES="$COST_LIVE" MB_AZ_MODE=serve MB_AZ_FIXTURE="$TMP/azure-escapes.json" run_stub rest)" "== Cost")"
COST_ARGS=("${CLEAR_COST_ARGS[@]}")
assert_contains "escapes: the subscription name prints without its control characters" "$COST_ESC" \
  "INFO       Azure subscription: sub ]0;title -example [31m (Enabled)"
assert_contains "escapes: an error message prints without its control characters" "$COST_ESC" \
  "UNREADABLE Azure Defender plans: boom [2Jcleared"
assert_eq "escapes: no ESC or BEL reaches the cost section" "0" "$(grep -c $'[\x1b\x07]' <<<"$COST_ESC")"

jq '.usageItems[1] |= del(.unitType)' "$TMP/billing-usage-clear.json" >"$TMP/billing-usage-no-unit.json"
jq '.budgets.value[0].properties |= del(.forecastSpend) | del(.scheduledActions)
  | .laUsage = {}' "$TMP/azure-clear.json" >"$TMP/azure-new-reads-fail.json"
COST_NEW_FAIL="$(section "$(cost_brief --billing-usage-json "$TMP/billing-usage-no-unit.json" \
  --billing-budgets-json "$TMP/billing-budgets-clear.json" --org-scan-json "$TMP/org-scan-clear.json" \
  --azure-json "$TMP/azure-new-reads-fail.json" --actions-included-minutes 3000)" "== Cost")"
assert_contains "unreadable: an Actions item with no unit makes the minutes line UNREADABLE" "$COST_NEW_FAIL" \
  "UNREADABLE GitHub Actions minutes 2026-07, private repos: could not parse the billing usage"
assert_contains "unreadable: and the storage line" "$COST_NEW_FAIL" \
  "UNREADABLE GitHub Actions storage 2026-07, private repos: could not parse the billing usage"
assert_contains "unreadable: a budget with no forecast is UNREADABLE" "$COST_NEW_FAIL" \
  "UNREADABLE Azure budgets: could not parse the budgets response"
assert_contains "unreadable: no scheduled actions read is UNREADABLE" "$COST_NEW_FAIL" \
  "UNREADABLE Azure budget and anomaly alerts: no scheduledActions in --azure-json"
assert_contains "unreadable: a workspace whose query failed is UNREADABLE by name" "$COST_NEW_FAIL" \
  "UNREADABLE Azure Log Analytics log-example: no laUsage/11111111-1111-1111-1111-111111111111 in --azure-json"
jq 'del(.workspaces)' "$TMP/azure-clear.json" >"$TMP/azure-no-workspaces.json"
assert_contains "unreadable: no workspace list is UNREADABLE" "$(section "$(cost_brief --azure-json "$TMP/azure-no-workspaces.json")" "== Cost")" \
  "UNREADABLE Azure Log Analytics: no workspaces in --azure-json"
printf '{"admins": "owner-example", "repos": []}\n' >"$TMP/org-scan-bad.json"
COST_SCAN_BAD="$(section "$(cost_brief --org-scan-json "$TMP/org-scan-bad.json")" "== Cost")"
assert_contains "unreadable: an org scan of the wrong shape makes both scan lines UNREADABLE" "$COST_SCAN_BAD" \
  "UNREADABLE GitHub collaborators: could not parse the org scan"
assert_contains "unreadable: the workflow line too" "$COST_SCAN_BAD" \
  "UNREADABLE GitHub fork-triggered workflows: could not parse the org scan"
SCAN_FAIL="$TMP/rest-scan-fail"
mkdir -p "$SCAN_FAIL"
cp "$COST_LIVE/"*.json "$SCAN_FAIL/"
rm "$SCAN_FAIL/$(rest_key "repos/example/app-private/collaborators?affiliation=direct&per_page=100").json"
COST_ARGS=(--azure-json "$TMP/azure-clear.json")
COST_SCAN_FAIL="$(section "$(MB_GH_FIXTURES="$SCAN_FAIL" run_stub rest)" "== Cost")"
COST_ARGS=("${CLEAR_COST_ARGS[@]}")
assert_contains "unreadable: a failed collaborator read names the repo" "$COST_SCAN_FAIL" \
  "UNREADABLE GitHub collaborators: app-private collaborators: Not Found (HTTP 404)"
assert_contains "unreadable: the live usage lines still print beside it" "$COST_SCAN_FAIL" \
  "ALERT      GitHub usage 2026-07 actions: net 3.46"

jq -n '{admins: ["owner-example"], partial: 0, repos: [{name: "app-forms", visibility: "private", archived: false, collaborators: [],
  workflows: [
    {path: ".github/workflows/flow-seq.yml", text: "on: [\"pull_request_target\"]\njobs:\n  t:\n    steps:\n      - run: echo ${{ secrets.SEQ_CLAUDE_KEY }}\n"},
    {path: ".github/workflows/flow-map.yml", text: "on: {pull_request_target: {}}\njobs:\n  t:\n    steps:\n      - run: echo ${{ secrets.MAP_CLAUDE_KEY }}\n"},
    {path: ".github/workflows/quoted-key.yml", text: "on:\n  \"pull_request_target\":\n    types: [opened]\njobs:\n  t:\n    steps:\n      - run: echo ${{ secrets.QUOTED_CLAUDE_KEY }}\n"},
    {path: ".github/workflows/inherit.yml", text: "on: pull_request_target\njobs:\n  call:\n    uses: example/shared/.github/workflows/review.yml@main\n    secrets: inherit\n"},
    {path: ".github/workflows/tojson.yml", text: "on:\n  workflow_run:\n    workflows: [ci]\njobs:\n  t:\n    steps:\n      - run: echo \u0027${{ toJSON(secrets) }}\u0027\n"},
    {path: ".github/workflows/computed.yml", text: "on: pull_request_target\njobs:\n  t:\n    steps:\n      - run: echo ${{ secrets[format(\u0027{0}_KEY\u0027, matrix.p)] }}\n"},
    {path: ".github/workflows/inherit-dq.yml", text: "on: pull_request_target\njobs:\n  call:\n    uses: example/shared/.github/workflows/review.yml@main\n    secrets: \"inherit\"\n"},
    {path: ".github/workflows/inherit-sq.yml", text: "on: pull_request_target\njobs:\n  call:\n    uses: example/shared/.github/workflows/review.yml@main\n    secrets: \u0027inherit\u0027 # all of them\n"},
    {path: ".github/workflows/comment-scalar.yml", text: "on: pull_request_target # forks\njobs:\n  call:\n    uses: example/shared/.github/workflows/review.yml@main\n    secrets: inherit # all of them\n"},
    {path: ".github/workflows/comment-list.yml", text: "on:\n  - pull_request_target   # forks\njobs:\n  t:\n    steps:\n      - run: echo ${{ secrets.LIST_CLAUDE_KEY }} # note\n"},
    {path: ".github/workflows/inherit-pr.yml", text: "on: pull_request\njobs:\n  call:\n    uses: example/shared/.github/workflows/review.yml@main\n    secrets: inherit\n"},
    {path: ".github/workflows/plain-index.yml", text: "on: pull_request_target\njobs:\n  t:\n    steps:\n      - run: echo ${{ secrets[\u0027PLAIN_TOKEN\u0027] }}\n"}]}]}' >"$TMP/org-scan-forms.json"
COST_FORMS="$(section "$(cost_brief --org-scan-json "$TMP/org-scan-forms.json" --azure-json "$TMP/azure-clear.json")" "== Cost")"
assert_contains "fork forms: a quoted event in a flow sequence is a fork trigger" "$COST_FORMS" \
  "ALERT      GitHub fork-triggered workflows: app-forms .github/workflows/flow-seq.yml: pull_request_target reads SEQ_CLAUDE_KEY"
assert_contains "fork forms: an event key in a flow mapping is a fork trigger" "$COST_FORMS" \
  "ALERT      GitHub fork-triggered workflows: app-forms .github/workflows/flow-map.yml: pull_request_target reads MAP_CLAUDE_KEY"
assert_contains "fork forms: a quoted block key is a fork trigger" "$COST_FORMS" \
  "ALERT      GitHub fork-triggered workflows: app-forms .github/workflows/quoted-key.yml: pull_request_target reads QUOTED_CLAUDE_KEY"
assert_contains "fork forms: a reusable-workflow call with secrets: inherit passes every secret" "$COST_FORMS" \
  "ALERT      GitHub fork-triggered workflows: app-forms .github/workflows/inherit.yml: pull_request_target reads every secret (secrets: inherit)"
assert_contains "fork forms: a double-quoted inherit passes every secret" "$COST_FORMS" \
  "ALERT      GitHub fork-triggered workflows: app-forms .github/workflows/inherit-dq.yml: pull_request_target reads every secret (secrets: inherit)"
assert_contains "fork forms: a single-quoted inherit with a comment passes every secret" "$COST_FORMS" \
  "ALERT      GitHub fork-triggered workflows: app-forms .github/workflows/inherit-sq.yml: pull_request_target reads every secret (secrets: inherit)"
assert_contains "fork forms: a scalar event with a trailing comment is a fork trigger" "$COST_FORMS" \
  "ALERT      GitHub fork-triggered workflows: app-forms .github/workflows/comment-scalar.yml: pull_request_target reads every secret (secrets: inherit)"
assert_contains "fork forms: a list event with a trailing comment is a fork trigger" "$COST_FORMS" \
  "ALERT      GitHub fork-triggered workflows: app-forms .github/workflows/comment-list.yml: pull_request_target reads LIST_CLAUDE_KEY"
assert_contains "fork forms: toJSON(secrets) passes every secret" "$COST_FORMS" \
  "ALERT      GitHub fork-triggered workflows: app-forms .github/workflows/tojson.yml: workflow_run reads every secret (toJSON(secrets))"
assert_contains "fork forms: a computed secrets index can read any secret" "$COST_FORMS" \
  "ALERT      GitHub fork-triggered workflows: app-forms .github/workflows/computed.yml: pull_request_target reads a secret by computed name (secrets[...])"
assert_not_contains "fork forms: secrets: inherit on pull_request is not a fork trigger" "$COST_FORMS" "inherit-pr.yml"
assert_not_contains "fork forms: a literal index without _CLAUDE_ keeps the name filter" "$COST_FORMS" "plain-index.yml"
assert_not_contains "fork forms: no OK line beside the alerts" "$COST_FORMS" "OK         GitHub fork-triggered workflows"

printf '{"admins": ["owner-example"], "partial": 0, "repos": []}\n' >"$TMP/org-scan-empty.json"
COST_SCAN_EMPTY="$(section "$(cost_brief --org-scan-json "$TMP/org-scan-empty.json" --azure-json "$TMP/azure-clear.json")" "== Cost")"
assert_contains "scan counts: no repo listed makes the collaborators line UNREADABLE" "$COST_SCAN_EMPTY" \
  "UNREADABLE GitHub collaborators: the org scan listed 0 repos; check that gh auth status can read the org's repos"
assert_contains "scan counts: and the workflows line" "$COST_SCAN_EMPTY" \
  "UNREADABLE GitHub fork-triggered workflows: the org scan listed 0 repos; check that gh auth status can read the org's repos"
assert_not_contains "scan counts: no repo listed is never OK" "$COST_SCAN_EMPTY" "OK         GitHub collaborators"
jq '.partial = 4' "$TMP/org-scan-clear.json" >"$TMP/org-scan-capped.json"
COST_SCAN_CAPPED="$(section "$(cost_brief --org-scan-json "$TMP/org-scan-capped.json" --azure-json "$TMP/azure-clear.json")" "== Cost")"
assert_contains "scan counts: a capped workflow read is UNREADABLE with its counts" "$COST_SCAN_CAPPED" \
  "UNREADABLE GitHub fork-triggered workflows: read 2 workflow files on 2 repos; 4 more not read (raise --workflow-read-limit)"
assert_not_contains "scan counts: a capped workflow read is never OK" "$COST_SCAN_CAPPED" "OK         GitHub fork-triggered workflows"

jq '.defenderCost.properties.nextLink = "https://management.azure.com/subscriptions/00000000-0000-0000-0000-000000000001/providers/Microsoft.CostManagement/Query?api-version=2023-11-01&$skiptoken=2"
  | .defenderCost_2 = {properties: {nextLink: null, columns: .defenderCost.properties.columns,
      rows: [[3, "Microsoft Defender for Cloud", "Microsoft Defender for Servers", "USD", 20260720]]}}' \
  "$TMP/azure-clear.json" >"$TMP/azure-paged.json"
COST_PAGED="$(section "$(cost_brief --azure-json "$TMP/azure-paged.json")" "== Cost")"
assert_contains "pages: a charge on the cost query's second page is read" "$COST_PAGED" \
  "ALERT      Azure Defender charges, month to date: 3 USD"
assert_contains "pages: the data date comes from every page" "$COST_PAGED" "; usage data through 2026-07-20; read 2026-07-20T08:00Z UTC"
COST_ARGS=(--billing-usage-json "$TMP/billing-usage-clear.json" --billing-budgets-json "$TMP/billing-budgets-clear.json" --org-scan-json "$TMP/org-scan-clear.json")
: >"$TMP/az-log-paged"
COST_PAGED_LIVE="$(section "$(MB_GH_FIXTURES="$COST_LIVE" MB_AZ_MODE=serve MB_AZ_FIXTURE="$TMP/azure-paged.json" MB_AZ_LOG="$TMP/az-log-paged" run_stub rest)" "== Cost")"
COST_ARGS=("${CLEAR_COST_ARGS[@]}")
assert_contains "pages live: the next page is read with az" "$COST_PAGED_LIVE" "ALERT      Azure Defender charges, month to date: 3 USD"
assert_eq "pages live: one POST per page" "2" "$(grep -c -- "rest --method post --url https://management" "$TMP/az-log-paged")"
Q_URL="https://management.azure.com/subscriptions/00000000-0000-0000-0000-000000000001/providers/Microsoft.CostManagement/query?api-version=2023-11-01"
BAD_NEXT=(
  "vm-start=https://management.azure.com/subscriptions/00000000-0000-0000-0000-000000000001/providers/Microsoft.Compute/virtualMachines/vm/start?api-version=2024-07-01&\$skiptoken=2"
  "traversal=${Q_URL/query\?/query/../../Microsoft.Compute/virtualMachines/vm/start?}&\$skiptoken=2"
  "double-slash=${Q_URL/providers\//providers//}&\$skiptoken=2"
  "backslash=$Q_URL&x=\\evil&\$skiptoken=2"
  "encoded-dot=${Q_URL/query\?/query%2F%2E%2E%2fstart?}&\$skiptoken=2"
  "newline=$Q_URL&x=1"$'\n'"https://management.azure.com/start&\$skiptoken=2"
  "other-host=https://attacker.example.invalid/query?\$skiptoken=2"
)
for _bad in "${BAD_NEXT[@]}"; do
  jq --arg n "${_bad#*=}" '.defenderCost.properties.nextLink = $n' "$TMP/azure-paged.json" >"$TMP/azure-paged-bad.json"
  COST_BAD_NEXT="$(section "$(cost_brief --azure-json "$TMP/azure-paged-bad.json")" "== Cost")"
  assert_contains "pages: a next page that is not the query endpoint is never read (${_bad%%=*})" "$COST_BAD_NEXT" \
    "UNREADABLE Azure Defender charges, month to date: the cost query's next page is not the query endpoint; it was not read"
done
assert_contains "pages: the budget line still prints, its data date unread" "$COST_BAD_NEXT" \
  "of 100 USD; usage data date unread; read 2026-07-20T08:00Z UTC"
jq --arg n "$Q_URL&\$skiptoken=AB%2FC%2BD%3D" \
  '.defenderCost.properties.nextLink = $n | .["defenderCost_AB%2FC%2BD%3D"] = .defenderCost_2' \
  "$TMP/azure-paged.json" >"$TMP/azure-paged-token.json"
COST_ARGS=(--billing-usage-json "$TMP/billing-usage-clear.json" --billing-budgets-json "$TMP/billing-budgets-clear.json" --org-scan-json "$TMP/org-scan-clear.json")
: >"$TMP/az-log-token"
COST_TOKEN_LIVE="$(section "$(MB_GH_FIXTURES="$COST_LIVE" MB_AZ_MODE=serve MB_AZ_FIXTURE="$TMP/azure-paged-token.json" MB_AZ_LOG="$TMP/az-log-token" run_stub rest)" "== Cost")"
COST_ARGS=("${CLEAR_COST_ARGS[@]}")
assert_contains "pages live: a skiptoken with encoded / + = is followed" "$COST_TOKEN_LIVE" "ALERT      Azure Defender charges, month to date: 3 USD"
assert_eq "pages live: a skiptoken with encoded / + = gets one POST per page" "2" "$(grep -c -- "rest --method post --url https://management" "$TMP/az-log-token")"
jq --arg n "${Q_URL/subscriptions/subscr$'\xc4\xb0'ptions}&\$skiptoken=2" '.defenderCost.properties.nextLink = $n' \
  "$TMP/azure-paged.json" >"$TMP/azure-paged-nonascii.json"
COST_NONASCII="$(section "$(LC_ALL=C.UTF-8 cost_brief --azure-json "$TMP/azure-paged-nonascii.json")" "== Cost")"
assert_contains "pages: a next page with a non-ASCII byte is never read" "$COST_NONASCII" \
  "UNREADABLE Azure Defender charges, month to date: the cost query's next page is not the query endpoint; it was not read"

cost_brief --org 'bad/org' >/dev/null
assert_exit "validation: an --org that is not a GitHub owner name exits 3" 3 "$?"
cost_brief --usage-alert-percent 150 >/dev/null
assert_exit "validation: a --usage-alert-percent above 100 exits 3" 3 "$?"
cost_brief --log-cap-alert-percent 101 >/dev/null
assert_exit "validation: a --log-cap-alert-percent above 100 exits 3" 3 "$?"
cost_brief --usage-alert-percent 100 "${CLEAR_COST_ARGS[@]}" >/dev/null
assert_exit "validation: a percent of 100 is accepted" 0 "$?"

if have git; then
  CFG="$TMP/cfg-repo"
  mkdir -p "$CFG/docs/conventions"
  git -C "$CFG" init -q 2>/dev/null
  cat >"$CFG/docs/conventions/work-items.yaml" <<'EOF'
ai_disclaimer: false
work_priority_order:
  - "priority: high"
  - "priority: low"
tracker:
  schema_version: "1.0"
  provider: github
  config:
    lease_ttl_hours: 4
morning_brief:
  org: team-org
  actions_included_minutes: 3000
  actions_included_storage_gb: 2
  usage_alert_percent: 10
  forecast_alert: 50
  required_budgets:
    - budget-example
  anomaly_alert: anomaly-example
  expiry_days: 30
EOF
  CFG_BRIEF=(--now "$NOW" --counts-json "$TMP/counts.json" --pr-json "$TMP/pr.json" --behind-json "$TMP/behind.json"
    --decisions-json "$TMP/decisions.json" --telemetry-json "$TMP/telemetry.json" --merged-json "$TMP/merged-clean.json"
    --lane-runs-json "$TMP/lanes-empty.json" --billing-usage-json "$TMP/billing-usage-clear.json"
    --billing-budgets-json "$TMP/billing-budgets-clear.json" --org-scan-json "$TMP/org-scan-clear.json" --azure-json "$TMP/azure-clear.json")
  COST_TEAM="$(section "$(cd "$CFG" && bash "$BRIEF" "${CFG_BRIEF[@]}" 2>&1)" "== Cost")"
  assert_contains "settings: the team file's values apply" "$COST_TEAM" \
    "ALERT      GitHub Actions minutes 2026-07, private repos: 400 of 3000 minutes included (13%)"
  assert_contains "settings: a team list applies" "$COST_TEAM" \
    "OK         Azure budget and anomaly alerts: budget budget-example ends 2030-01-01"
  assert_contains "settings: the layer of each value is reported" "$COST_TEAM" \
    "settings: org=team-org (work-items.yaml) actions_included_minutes=3000 (work-items.yaml)"
  cat >"$CFG/docs/conventions/work-items.local.yaml" <<'EOF'
morning_brief:
  usage_alert_percent: 90
  actions_included_minutes: lots
EOF
  OUT_LOCAL="$(cd "$CFG" && bash "$BRIEF" "${CFG_BRIEF[@]}" 2>&1)"
  COST_LOCAL="$(section "$OUT_LOCAL" "== Cost")"
  assert_contains "settings: the personal file beats the team file" "$COST_LOCAL" \
    "OK         GitHub Actions storage 2026-07, private repos: 100 of 1488 GB-hours included (7%)"
  assert_contains "settings: an invalid personal value is named" "$OUT_LOCAL" \
    "morning-brief: work-items.local.yaml: morning_brief.actions_included_minutes has an invalid value (lots); the default is used"
  assert_contains "settings: an invalid value takes the default, never the team file's" "$COST_LOCAL" \
    "INFO       GitHub Actions minutes 2026-07, private repos: 400 minutes used; included amount not configured"
  COST_FLAG="$(section "$(cd "$CFG" && bash "$BRIEF" "${CFG_BRIEF[@]}" --usage-alert-percent 5 --actions-included-minutes 4000 2>&1)" "== Cost")"
  assert_contains "settings: a flag beats both files" "$COST_FLAG" \
    "ALERT      GitHub Actions minutes 2026-07, private repos: 400 of 4000 minutes included (10%)"
  assert_contains "settings: a flag is reported with its value as the flag" "$COST_FLAG" "usage_alert_percent=5 (flag)"
  printf 'morning_brief:\n  org: [unclosed\n' >"$CFG/docs/conventions/work-items.local.yaml"
  OUT_BROKEN="$(cd "$CFG" && bash "$BRIEF" "${CFG_BRIEF[@]}" 2>&1)"
  assert_contains "settings: a file that cannot be parsed is named and skipped" "$OUT_BROKEN" \
    "work-items.local.yaml could not be parsed"
  assert_contains "settings: the team file still applies beside it" "$(section "$OUT_BROKEN" "== Cost")" \
    "of 3000 minutes included"
  rm "$CFG/docs/conventions/work-items.local.yaml"
  printf 'morning_brief:\n  actions_included_minutes: 9999\n' >"$TMP/cfg-outside.yaml"
  ln -s "$TMP/cfg-outside.yaml" "$CFG/docs/conventions/work-items.local.yaml"
  OUT_LINK="$(cd "$CFG" && bash "$BRIEF" "${CFG_BRIEF[@]}" 2>&1)"
  assert_contains "settings: a symlinked layer is named and skipped" "$OUT_LINK" "work-items.local.yaml is a symlink; that layer is skipped"
  assert_not_contains "settings: a symlinked layer's target is never read" "$(section "$OUT_LINK" "== Cost")" "of 9999 minutes included"
  rm "$CFG/docs/conventions/work-items.local.yaml"
  printf 'morning_brief:\n  required_budgets: budget-example\n' >"$TMP/cfg-scalar.yaml"
  mkdir -p "$TMP/cfg-home"
  cp "$TMP/cfg-scalar.yaml" "$TMP/cfg-home/work-items.yaml"
  OUT_SCALAR="$(bash "$BRIEF" "${CFG_BRIEF[@]}" --config-home "$TMP/cfg-home" 2>&1)"
  assert_contains "settings: a list key given a scalar is invalid" "$OUT_SCALAR" \
    "morning_brief.required_budgets has an invalid value"
  assert_contains "settings: --config-home names the home" "$(section "$(bash "$BRIEF" "${CFG_BRIEF[@]}" --config-home "$CFG/docs/conventions" 2>&1)" "== Cost")" \
    "settings: org=team-org (work-items.yaml)"
  OUT_BARE="$(cd "${BRIEF%/*}" && bash "${BRIEF##*/}" "${CFG_BRIEF[@]}" --config-home "$CFG/docs/conventions" 2>&1)"
  assert_contains "settings: a bare-filename run reads the team file" "$(section "$OUT_BARE" "== Cost")" \
    "settings: org=team-org (work-items.yaml)"
  assert_not_contains "settings: a bare-filename run parses the team file" "$OUT_BARE" "could not be parsed"
  assert_contains "settings: outside a checkout no file is read" "$(section "$(bash "$BRIEF" "${CFG_BRIEF[@]}" 2>&1)" "== Cost")" \
    "settings: defaults (no morning_brief cost key in work-items.yaml or work-items.local.yaml)"
  NET_BIN="$TMP/net-bin"
  mkdir -p "$NET_BIN"
  for _tool in gh az; do
    printf '#!/usr/bin/env bash\nprintf "%%s %%s\\n" "%s" "$*" >>"%s"\nexit 1\n' "$_tool" "$TMP/net-log" >"$NET_BIN/$_tool"
    chmod +x "$NET_BIN/$_tool"
  done
  printf 'morning_brief:\n  org: team-org\n  subscription: 00000000-0000-0000-0000-000000000009\n' >"$TMP/cfg-net.yaml"
  mkdir -p "$TMP/cfg-net"
  cp "$TMP/cfg-net.yaml" "$TMP/cfg-net/work-items.yaml"
  : >"$TMP/net-log"
  OUT_NET="$(PATH="$NET_BIN:$PATH" bash "$BRIEF" --now "$NOW" --counts-json "$TMP/counts.json" --pr-json "$TMP/pr.json" --behind-json "$TMP/behind.json" \
    --decisions-json "$TMP/decisions.json" --telemetry-json "$TMP/telemetry.json" --merged-json "$TMP/merged-clean.json" \
    --lane-runs-json "$TMP/lanes-empty.json" --config-home "$TMP/cfg-net" 2>&1)"
  assert_eq "settings: a team-file org and subscription make no gh or az call in a fixture run" "" "$(cat "$TMP/net-log")"
  assert_contains "settings: the GitHub lines say the run was not live" "$(section "$OUT_NET" "== Cost")" \
    "UNREADABLE GitHub usage 2026-07: not read live in a fixture run; pass --org or the billing and org-scan fixtures"
  printf 'morning_brief:\n  org: "bad org;x"\n  log_cap_alert_percent: 101\n' >"$TMP/cfg-net/work-items.yaml"
  OUT_BAD_VALUES="$(bash "$BRIEF" "${CFG_BRIEF[@]}" --config-home "$TMP/cfg-net" 2>&1)"
  assert_contains "settings: an org that is not a GitHub owner name is invalid" "$OUT_BAD_VALUES" \
    "morning_brief.org has an invalid value"
  assert_contains "settings: a percent above 100 is invalid" "$OUT_BAD_VALUES" \
    "morning_brief.log_cap_alert_percent has an invalid value"
  printf 'morning_brief:\n  "org\033[2J":1\n' >"$TMP/cfg-net/work-items.yaml"
  OUT_ESC_KEY="$(bash "$BRIEF" "${CFG_BRIEF[@]}" --config-home "$TMP/cfg-net" 2>&1)"
  assert_contains "settings: a parse error quoting a key is reported" "$OUT_ESC_KEY" "work-items.yaml could not be parsed"
  assert_eq "settings: no ESC from a key reaches the terminal" "0" "$(grep -c $'\x1b' <<<"$OUT_ESC_KEY")"
  mkdir -p "$TMP/cfg-decision"
  printf 'tracker:\n  config:\n    role_labels:\n      owner-decision: awaiting-owner\n' >"$TMP/cfg-decision/work-items.yaml"
  assert_contains "decision label: the binding's owner-decision role label names it" \
    "$(bash "$BRIEF" "${CFG_BRIEF[@]}" --config-home "$TMP/cfg-decision" 2>&1)" \
    "== Parked decisions (awaiting-owner) with RECOMMENDED lines =="
  printf 'tracker:\n  config:\n    role_labels:\n      owner-decision: " awaiting-owner "\n' >"$TMP/cfg-decision/work-items.yaml"
  assert_contains "decision label: a padded role label is trimmed" \
    "$(bash "$BRIEF" "${CFG_BRIEF[@]}" --config-home "$TMP/cfg-decision" 2>&1)" \
    "== Parked decisions (awaiting-owner) with RECOMMENDED lines =="
  for unset in null '~' 'NULL # unset' $'null\r'; do
    printf 'tracker:\n  config:\n    role_labels:\n      owner-decision: %s\n' "$unset" >"$TMP/cfg-decision/work-items.yaml"
    assert_contains "decision label: a null role label takes the default ($(printf '%q' "$unset"))" \
      "$(bash "$BRIEF" "${CFG_BRIEF[@]}" --config-home "$TMP/cfg-decision" 2>&1)" \
      "== Parked decisions (needs-owner-decision) with RECOMMENDED lines =="
  done
  for quoted in "'null'" '"~"'; do
    printf 'tracker:\n  config:\n    role_labels:\n      owner-decision: %s\n' "$quoted" >"$TMP/cfg-decision/work-items.yaml"
    assert_contains "decision label: a quoted null is a label ($quoted)" \
      "$(bash "$BRIEF" "${CFG_BRIEF[@]}" --config-home "$TMP/cfg-decision" 2>&1)" \
      "== Parked decisions (${quoted:1:-1}) with RECOMMENDED lines =="
  done
  printf 'tracker:\n  config:\n    role_labels:\n      owner-decision: awaiting-owner\n' >"$TMP/cfg-decision/work-items.yaml"
  assert_contains "decision label: the flag beats the binding" \
    "$(bash "$BRIEF" "${CFG_BRIEF[@]}" --config-home "$TMP/cfg-decision" --decision-label decide 2>&1)" \
    "== Parked decisions (decide) with RECOMMENDED lines =="
fi

MODEL_JSON='{"field-id": "48484079",
  "options": {"1": "needs-triage", "2": "needs-owner-decision", "3": "ready", "4": "agent-ready", "5": "needs-human", "6": "confirmed"},
  "labels": {"needs-triage": ["needs-triage"], "needs-owner-decision": ["needs-owner-decision"],
             "ready": ["status: ready"], "agent-ready": ["agent-ready"], "needs-human": ["needs-human"], "confirmed": ["status: confirmed"]}}'
cat >"$TMP/status-pages.json" <<'EOF'
[{"data": {"repository": {"issues": {"pageInfo": {"hasNextPage": false, "endCursor": null}, "nodes": [
  {"number": 401, "title": "ready over triage", "url": "http://x/i/401", "labels": {"nodes": [{"name": "needs-triage"}]},
   "issueFieldValues": {"pageInfo": {"hasNextPage": false}, "nodes": [{"name": "ready", "field": {"fullDatabaseId": "48484079"}}, {"name": "High", "field": {"fullDatabaseId": "999"}}]},
   "labelEvents": {"nodes": [{"__typename": "LabeledEvent", "createdAt": "2026-06-30T00:00:00Z", "label": {"name": "needs-triage"}}]},
   "fieldEvents": {"nodes": [
     {"__typename": "IssueFieldAddedEvent", "createdAt": "2026-06-30T00:00:00Z", "value": "High", "actor": {"__typename": "User", "login": "op-user"}, "issueField": {"fullDatabaseId": "999"}},
     {"__typename": "IssueFieldChangedEvent", "createdAt": "2026-07-01T00:00:00Z", "previousValue": "needs-triage", "newValue": "ready", "actor": {"__typename": "Bot", "login": "lanes-app"}, "issueField": {"fullDatabaseId": "48484079"}}]}},
  {"number": 402, "title": "held on the field", "url": "http://x/i/402", "labels": {"nodes": []},
   "issueFieldValues": {"pageInfo": {"hasNextPage": false}, "nodes": [{"name": "needs-human", "field": {"fullDatabaseId": "48484079"}}]},
   "labelEvents": {"nodes": []},
   "fieldEvents": {"nodes": [{"__typename": "IssueFieldAddedEvent", "createdAt": "2026-07-10T08:00:00Z", "value": "needs-human", "actor": {"__typename": "User", "login": "op-user"}, "issueField": {"fullDatabaseId": "48484079"}}]}},
  {"number": 403, "title": "held on the label", "url": "http://x/i/403", "labels": {"nodes": [{"name": "needs-human"}]},
   "issueFieldValues": {"pageInfo": {"hasNextPage": false}, "nodes": [{"name": "confirmed", "field": {"fullDatabaseId": "48484079"}}]},
   "labelEvents": {"nodes": [{"__typename": "LabeledEvent", "createdAt": "2026-07-05T08:00:00Z", "label": {"name": "needs-human"}}]},
   "fieldEvents": {"nodes": []}},
  {"number": 404, "title": "agent-ready", "url": "http://x/i/404", "labels": {"nodes": [{"name": "agent-ready"}, {"name": "status: ready"}]},
   "issueFieldValues": {"pageInfo": {"hasNextPage": false}, "nodes": [{"name": "agent-ready", "field": {"fullDatabaseId": "48484079"}}]},
   "labelEvents": {"nodes": []}, "fieldEvents": {"nodes": []}},
  {"number": 405, "title": "label only", "url": "http://x/i/405", "labels": {"nodes": [{"name": "needs-triage"}]},
   "issueFieldValues": {"pageInfo": {"hasNextPage": false}, "nodes": []},
   "labelEvents": {"nodes": []}, "fieldEvents": {"nodes": []}},
  {"number": 406, "title": "parked on the field", "url": "http://x/i/406", "labels": {"nodes": []},
   "body": "Which store?\nRECOMMENDED: the field-only option.", "comments": [],
   "issueFieldValues": {"pageInfo": {"hasNextPage": false}, "nodes": [{"name": "needs-owner-decision", "field": {"fullDatabaseId": "48484079"}}]},
   "labelEvents": {"nodes": []},
   "fieldEvents": {"nodes": [{"__typename": "IssueFieldAddedEvent", "createdAt": "2026-07-18T08:00:00Z", "value": "needs-owner-decision", "actor": {"__typename": "User", "login": "op-user"}, "issueField": {"fullDatabaseId": "48484079"}}]}},
  {"number": 407, "title": "parked on the label", "url": "http://x/i/407", "labels": {"nodes": [{"name": "needs-owner-decision"}]},
   "issueFieldValues": {"pageInfo": {"hasNextPage": false}, "nodes": [{"name": "confirmed", "field": {"fullDatabaseId": "48484079"}}]},
   "labelEvents": {"nodes": [{"__typename": "LabeledEvent", "createdAt": "2026-07-12T08:00:00Z", "label": {"name": "needs-owner-decision"}}]},
   "fieldEvents": {"nodes": []}}
]}}}}]
EOF
jq -n --argjson m "$MODEL_JSON" --slurpfile p "$TMP/status-pages.json" '
  ($m.options | to_entries | map({id: "IFSSO_\(.key)", fullDatabaseId: .key})) as $opts
  | {model: $m, pages: ($p[0] | (.. | objects | select(.field.fullDatabaseId? == $m["field-id"]))
      |= (.name as $n | .optionId = ([$opts[] | select($m.options[.fullDatabaseId] == $n) | .id][0]) | .field.options = $opts))}' \
  >"$TMP/status.json"
cat >"$TMP/decisions-407.json" <<'EOF'
[{"number": 407, "title": "parked on the label", "url": "http://x/i/407", "body": "RECOMMENDED: the labeled option.", "comments": []}]
EOF

run_status() {
  bash "$BRIEF" --now "$NOW" --counts-json "$TMP/counts.json" --pr-json "$TMP/empty.json" \
    --decisions-json "$TMP/decisions-407.json" --telemetry-json "$TMP/empty.json" --merged-json "$TMP/merged-clean.json" \
    --lane-runs-json "$TMP/lanes-empty.json" "${CLEAR_COST_ARGS[@]}" --stuck-json "$TMP/stuck.json" \
    --touch-json "$TMP/touch-empty.json" --status-json "$TMP/status.json" "$@" 2>&1
}
OUT_STATUS="$(run_status)"
assert_exit "status: a fully fixtured brief with a model exits 0" 0 "$?"
STATUS_Q="$(section "$OUT_STATUS" "== Queues")"
assert_contains "status: a field value moves an issue off its queue label, and an unset field reads as needs-triage" "$STATUS_Q" "  needs-triage             1"
assert_contains "status: ready over a needs-triage label; agent-ready leaves status: ready" "$STATUS_Q" "  status: ready            1"
assert_contains "status: a decision on the field counts, and a decision label alone does not" "$STATUS_Q" "  needs-owner-decision     1"
assert_contains "status: a hold on the field counts, and a hold label alone does not" "$STATUS_Q" "  needs-human              1"
assert_not_contains "status: the model replaces --counts-json" "$STATUS_Q" "44"

STATUS_S="$(section "$OUT_STATUS" "== Stuck")"
assert_contains "status stuck: days in stage from the field event that set the state" "$STATUS_S" \
  "  #401 issue  ready over triage  (status: ready, 19d in stage)"
assert_contains "status stuck: a field-only hold is stuck under its label" "$STATUS_S" "  #402 issue  held on the field  (needs-human, 10d in stage)"
assert_not_contains "status stuck: a hold label alone puts no issue in the stage" "$STATUS_S" "#403 issue  held on the label  (needs-human"
assert_contains "status stuck: an issue with no event is days unknown" "$STATUS_S" "  #405 issue  label only  (needs-triage, days unknown)"
assert_contains "status stuck: the label search keeps its pull requests" "$STATUS_S" "  #204 PR  boundary item  (needs-human, 8d in stage)"
assert_eq "status stuck: oldest first; the search's issues give way to the status read" "#401#402#204#405" "$(stuck_order "$STATUS_S")"

STATUS_P="$(section "$OUT_STATUS" "== Parked")"
assert_not_contains "status parked: a decision label alone parks nothing" "$STATUS_P" "#407 parked on the label"
assert_contains "status parked: a decision only on the field joins" "$STATUS_P" "#406 parked on the field"
assert_contains "status parked: the field-only decision carries its RECOMMENDED line" "$STATUS_P" "RECOMMENDED: the field-only option."

jq '{model, pages: [.pages[0] | .data.repository.issues.nodes |= [.[] | select(.number == 402)]]}' "$TMP/status.json" >"$TMP/status-held.json"
assert_contains "status: an issue held only on the field is a needs-human row of 1" \
  "$(section "$(run_status --status-json "$TMP/status-held.json")" "== Queues")" "  needs-human              1"

jq '{model, pages: [.pages[0] | .data.repository.issues.nodes |= ([.[] | select(.number == 405)][0] as $n
     | [$n + {subIssuesSummary: {total: 2, completed: 0}}, $n + {number: 408}, $n + {number: 409}] + [.[] | select(.number == 402)])]}' \
  "$TMP/status.json" >"$TMP/status-parents.json"
STATUS_PARENTS_Q="$(section "$(run_status --status-json "$TMP/status-parents.json")" "== Queues")"
assert_contains "status parents: one parent and two open children count 2, the parent listed beside them" "$STATUS_PARENTS_Q" \
  "$(printf '  %-24s %s' needs-triage '2 (+1 with open sub-issues)')"
assert_not_contains "status parents: the parent is not in the count" "$STATUS_PARENTS_Q" "$(printf '  %-24s %s' needs-triage 3)"
jq '.pages[0].data.repository.issues.nodes[0].subIssuesSummary.completed = 2' "$TMP/status-parents.json" >"$TMP/status-parents-done.json"
assert_contains "status parents: a parent whose sub-issues are all completed counts as an open item" \
  "$(section "$(run_status --status-json "$TMP/status-parents-done.json")" "== Queues")" "$(printf '  %-24s %s' needs-triage 3)"

printf '{"model": null, "pages": []}\n' >"$TMP/status-none.json"
assert_eq "status: no model renders exactly as no --status-json" \
  "$(run_status --status-json "$TMP/status-none.json")" \
  "$(bash "$BRIEF" --now "$NOW" --counts-json "$TMP/counts.json" --pr-json "$TMP/empty.json" \
    --decisions-json "$TMP/decisions-407.json" --telemetry-json "$TMP/empty.json" --merged-json "$TMP/merged-clean.json" \
    --lane-runs-json "$TMP/lanes-empty.json" "${CLEAR_COST_ARGS[@]}" --stuck-json "$TMP/stuck.json" \
    --touch-json "$TMP/touch-empty.json" 2>&1)"

jq '.model.options |= with_entries(if .key == "3" then .key = "30" else . end)' "$TMP/status.json" >"$TMP/status-unmapped.json"
OUT_UNMAPPED="$(run_status --status-json "$TMP/status-unmapped.json")"
assert_exit "status: an unmapped value exits 6" 6 "$?"
assert_contains "status: an option id the model lacks is refused, never matched by name" "$(section "$OUT_UNMAPPED" "== Queues")" \
  "UNREADABLE: Work status: #401: Work status option 3 (\`ready\`) is no option of the model"
jq '.model["field-id"] = "48484080"' "$TMP/status.json" >"$TMP/status-field.json"
assert_contains "status: a field id no issue carries is named, never read as unset" \
  "$(section "$(run_status --status-json "$TMP/status-field.json")" "== Queues")" \
  "UNREADABLE: Work status: no open issue carries a value of Work status field 48484080"
jq '.pages[0].data.repository.issues.nodes[1].fieldEvents.nodes[0].value = "bogus"' "$TMP/status.json" >"$TMP/status-unmapped-event.json"
assert_contains "status: a field event the model has no option for is UNREADABLE" \
  "$(section "$(run_status --status-json "$TMP/status-unmapped-event.json")" "== Stuck")" "UNREADABLE: Work status: #402:"
jq '.pages = [{errors: [{message: "boom status"}]}]' "$TMP/status.json" >"$TMP/status-error.json"
OUT_STATUS_ERR="$(run_status --status-json "$TMP/status-error.json")"
assert_contains "status: a failed field read makes Queues UNREADABLE" "$(section "$OUT_STATUS_ERR" "== Queues")" "UNREADABLE: Work status: boom status"
assert_contains "status: a failed field read makes Parked UNREADABLE" "$(section "$OUT_STATUS_ERR" "== Parked")" "UNREADABLE: Work status: boom status"
printf '{"errors": [{"message": "boom model"}]}\n' >"$TMP/status-doc-error.json"
assert_contains "status: an error document for the fixture is UNREADABLE" \
  "$(section "$(run_status --status-json "$TMP/status-doc-error.json")" "== Queues")" "UNREADABLE: boom model"
assert_not_contains "status: a failed field read never falls back to label counts" "$(section "$OUT_STATUS_ERR" "== Queues")" "needs-human"
jq '.pages[0].data.repository.issues.pageInfo = {hasNextPage: true, endCursor: "c"}' "$TMP/status.json" >"$TMP/status-capped.json"
assert_contains "status: a read that stops at its cap is PARTIAL" "$(section "$(run_status --status-json "$TMP/status-capped.json")" "== Queues")" \
  "PARTIAL: the open-issue read reached its 1000-issue cap; counts may be low"
assert_contains "status: a capped read makes Stuck PARTIAL too" "$(section "$(run_status --status-json "$TMP/status-capped.json")" "== Stuck")" \
  "PARTIAL: the open-issue read reached its 1000-issue cap; a stuck issue past it is not shown"

cat >"$TMP/touch-field.json" <<'EOF'
{"owner": "op-user", "pages": [{"data": {"search": {"issueCount": 1, "pageInfo": {"hasNextPage": false}, "nodes": [
  {"__typename": "Issue", "number": 309, "acts": {"pageInfo": {"hasNextPage": false}, "nodes": []},
   "labels": {"pageInfo": {"hasPreviousPage": false}, "nodes": []},
   "fields": {"nodes": [
     {"__typename": "IssueFieldAddedEvent", "createdAt": "2026-07-19T09:00:00Z", "value": "needs-human", "actor": {"__typename": "User", "login": "someone"}, "issueField": {"fullDatabaseId": "48484079"}},
     {"__typename": "IssueFieldChangedEvent", "createdAt": "2026-07-19T11:00:00Z", "previousValue": "needs-human", "newValue": "ready", "actor": {"__typename": "User", "login": "op-user"}, "issueField": {"fullDatabaseId": "48484079"}}]}}
]}}}]}
EOF
TOUCH_FIELD_SEC="$(section "$(run_status --touch-json "$TMP/touch-field.json")" "== Owner touches")"
assert_contains "status touches: a hold set and lifted on the field counts" "$TOUCH_FIELD_SEC" \
  "$(printf '  2026-07-19  %9s%9s%9s%9s%9s%9s%22s' 0 0 0 1 1 0 1)"
assert_contains "status touches: the field hold's wait is measured" "$TOUCH_FIELD_SEC" "n=1, median 2h 0m, max 2h 0m"
TOUCH_NOFIELD_SEC="$(section "$(run_status --touch-json "$TMP/touch-field.json" --status-json "$TMP/status-none.json")" "== Owner touches")"
assert_contains "status touches: with no model the field events are not read" "$TOUCH_NOFIELD_SEC" "hold waits: no hold lifted in the window"
jq '.model["field-events-since"] = "2026-07-19T10:00:00Z"' "$TMP/status.json" >"$TMP/status-since.json"
jq '.pages[0].data.search.nodes[0].fields.nodes[0].actor = {"__typename": "Bot", "login": "lanes-app"}' "$TMP/touch-field.json" >"$TMP/touch-field-bot.json"
TOUCH_SINCE_SEC="$(section "$(run_status --touch-json "$TMP/touch-field-bot.json" --status-json "$TMP/status-since.json")" "== Owner touches")"
assert_contains "status touches: a bot field event before field-events-since is dropped" "$TOUCH_SINCE_SEC" \
  "$(printf '  2026-07-19  %9s%9s%9s%9s%9s%9s%22s' 0 0 0 0 1 0 1)"
assert_contains "status touches: a lift whose bot apply was dropped has no wait" "$TOUCH_SINCE_SEC" "n=0, 1 with no apply event read"

jq '(.pages[0].data.repository.issues.nodes[] | select(.number == 402) | .labelEvents.nodes)
      = [{"__typename": "LabeledEvent", "createdAt": "2026-07-18T08:00:00Z", "label": {"name": "needs-human"}}]
    | (.pages[0].data.repository.issues.nodes[] | select(.number == 404) | .fieldEvents.nodes)
      = [{"__typename": "IssueFieldAddedEvent", "createdAt": "2026-07-05T08:00:00Z", "value": "agent-ready", "actor": {"__typename": "User", "login": "op-user"}, "issueField": {"fullDatabaseId": "48484079"}}]
    | (.pages[0].data.repository.issues.nodes[] | select(.number == 405) | .createdAt) = "2026-07-01T08:00:00Z"' \
  "$TMP/status.json" >"$TMP/status-ages.json"
STATUS_AGES_S="$(section "$(run_status --status-json "$TMP/status-ages.json" --queue-labels "needs-triage,needs-human,agent-ready")" "== Stuck")"
assert_contains "status stuck: a newer status-label event does not reset the field's age" "$STATUS_AGES_S" \
  "  #402 issue  held on the field  (needs-human, 10d in stage)"
assert_contains "status stuck: the ready state is dated by its field event" "$STATUS_AGES_S" "  #404 issue  agent-ready  (agent-ready, 15d in stage)"
assert_contains "status stuck: a never-set field is dated from the issue's creation" "$STATUS_AGES_S" "  #405 issue  label only  (needs-triage, 19d in stage)"
jq '(.pages[0].data.repository.issues.nodes[] | select(.number == 405)) |= (.createdAt = "2026-07-01T08:00:00Z" | .fieldEvents.nodes = [
      {"__typename": "IssueFieldAddedEvent", "createdAt": "2026-07-03T08:00:00Z", "value": "needs-human", "actor": {"__typename": "User", "login": "op-user"}, "issueField": {"fullDatabaseId": "48484079"}},
      {"__typename": "IssueFieldRemovedEvent", "createdAt": "2026-07-08T08:00:00Z", "actor": {"__typename": "User", "login": "op-user"}, "issueField": {"fullDatabaseId": "48484079"}}])' \
  "$TMP/status.json" >"$TMP/status-unset.json"
assert_contains "status stuck: a field unset by its removal is dated from the removal" \
  "$(section "$(run_status --status-json "$TMP/status-unset.json" --queue-labels "needs-triage,needs-human,agent-ready")" "== Stuck")" \
  "  #405 issue  label only  (needs-triage, 12d in stage)"

cp -R "$REST" "$TMP/rest-model"
cat >"$TMP/rest-model/$(rest_key "$R/contents/docs/conventions/pr-pipeline.yaml").json" <<'EOF'
models:
  issue-status:
    field-id: 48484079
    options:
      "86380003": ready
      "84879218": needs-owner-decision
      "86380005": needs-human
    labels:
      ready:
        - "status: ready"
      needs-owner-decision:
        - needs-owner-decision
      needs-human:
        - needs-human
EOF
REST_LISTING="$TMP/rest-model/$(rest_key "$R/issues?state=open&per_page=100").json"
jq '.[0] as $pr | .[1] as $i
  | def ws($o; $n): .issue_field_values |= map(if .issue_field_id == 48484079
      then .value = $o | .single_select_option |= (.id = $o | .name = $n) else . end);
    def issue($n; $t; $l): $i | .number = $n | .title = $t | .html_url = "http://x/i/\($n)"
      | .labels = [$l[] as $name | $i.labels[0] | .name = $name];
  [ (issue(50; "Track loop-lane telemetry across running lanes"; ["recurring"]) | .body = "<!-- harness-ops:lane-telemetry -->\nRunning per-lane status." | .issue_field_values = []),
    ($pr | .number = 52 | .issue_field_values = $i.issue_field_values | ws(86380003; "ready")),
    (issue(61; "ready on the field"; []) | ws(86380003; "ready")),
    (issue(62; "parked on the field"; ["status: ready"]) | ws(84879218; "needs-owner-decision")
      | .body = "Which store?"),
    (issue(42; "pick a store"; ["needs-owner-decision"]) | ws(86380003; "ready")),
    (issue(4; "c"; ["needs-human"]) | ws(86380003; "ready")) ]' \
  "$SCRIPT_DIR/fixtures/rest-open-issues.json" >"$REST_LISTING"
rest_comment "RECOMMENDED: the field-only option." >"$TMP/rest-model/$(rest_key "$R/issues/62/comments?per_page=100").json"
OUT_REST_MODEL="$(MB_GH_FIXTURES="$TMP/rest-model" MB_GH_LOG="$TMP/log-rest-model" run_stub rest)"
assert_contains "status rest: the listing pins the API version that serves issue fields" "$(cat "$TMP/log-rest-model")" \
  "-H X-GitHub-Api-Version: 2026-03-10 $R/issues?state=open&per_page=100"
REST_MODEL_Q="$(section "$OUT_REST_MODEL" "== Queues")"
assert_contains "status rest: queue counts come from the field, not the label filter" "$REST_MODEL_Q" "status: ready            3"
assert_contains "status rest: a decision on the field counts" "$REST_MODEL_Q" "needs-owner-decision     1"
assert_contains "status rest: a hold label with another field state counts nothing" "$REST_MODEL_Q" "needs-human              0"
assert_not_contains "status rest: no PARTIAL for an unread field" "$REST_MODEL_Q" "PARTIAL"
REST_MODEL_P="$(section "$OUT_REST_MODEL" "== Parked")"
assert_contains "status rest: a decision only on the field is parked" "$REST_MODEL_P" "#62 parked on the field"
assert_contains "status rest: the field-only decision carries its RECOMMENDED line" "$REST_MODEL_P" \
  "RECOMMENDED: the field-only option.  (comment by github-actions[bot])"
assert_not_contains "status rest: a decision label alone parks nothing" "$REST_MODEL_P" "#42 pick a store"
assert_contains "status rest: Stuck names the field events it cannot read" "$(section "$OUT_REST_MODEL" "== Stuck")" \
  "UNREADABLE: Work status field events need GraphQL, which this session does not serve"
rest_model_queues() { section "$(MB_GH_FIXTURES="$TMP/rest-model-$1" run_stub rest)" "== Queues"; }
cp -R "$TMP/rest-model" "$TMP/rest-model-bare"
jq 'map(del(.issue_field_values))' "$REST_LISTING" >"$TMP/rest-model-bare/${REST_LISTING##*/}"
assert_contains "status rest: a listing without field values is unreadable, never all unset" "$(rest_model_queues bare)" \
  "UNREADABLE: Work status: #50: the open-issue listing carries no issue_field_values"
REST_PIPELINE="$(rest_key "$R/contents/docs/conventions/pr-pipeline.yaml").json"
cp -R "$TMP/rest-model" "$TMP/rest-model-field"
sed 's/field-id: 48484079/field-id: 48484080/' "$TMP/rest-model/$REST_PIPELINE" >"$TMP/rest-model-field/$REST_PIPELINE"
assert_contains "status rest: a field id no issue carries is named, never read as unset" "$(rest_model_queues field)" \
  "UNREADABLE: Work status: no open issue carries a value of Work status field 48484080"
cp -R "$TMP/rest-model" "$TMP/rest-model-option"
sed 's/"86380003": ready/"1": ready/' "$TMP/rest-model/$REST_PIPELINE" >"$TMP/rest-model-option/$REST_PIPELINE"
assert_contains "status rest: an option id the model lacks is refused, never matched by name" "$(rest_model_queues option)" \
  "UNREADABLE: Work status: #61: Work status option 86380003 (\`ready\`) is no option of the model"
cp -R "$TMP/rest-model" "$TMP/rest-model-nolabels"
cat >"$TMP/rest-model-nolabels/$REST_PIPELINE" <<'EOF'
models:
  issue-status:
    field-id: 48484079
    options:
      "84879216": needs-triage
      "86380003": ready
      "84879218": needs-owner-decision
      "86380005": needs-human
    order:
      - needs-human
      - needs-owner-decision
      - ready
      - needs-triage
EOF
OUT_REST_NOLABELS="$(MB_GH_FIXTURES="$TMP/rest-model-nolabels" run_stub rest --queue-labels "ready,needs-owner-decision,needs-human")"
assert_contains "status rest: models.issue-status without labels defaults each state to itself" \
  "$(section "$OUT_REST_NOLABELS" "== Queues")" "ready                    3"
assert_contains "status rest: models.issue-status without labels still counts decision holds" \
  "$(section "$OUT_REST_NOLABELS" "== Queues")" "needs-owner-decision     1"
assert_not_contains "status rest: models.issue-status without labels is not UNREADABLE" \
  "$(section "$OUT_REST_NOLABELS" "== Queues")" "UNREADABLE"
OUT_REST="$(run_stub rest)"
assert_not_contains "status rest: with no model there is no Work status line" "$(section "$OUT_REST" "== Queues")" "Work status"

LIVE_ST="$TMP/gql-status-live"
mkdir -p "$LIVE_ST"
cat >"$LIVE_ST/$(rest_key "$R/contents/docs/conventions/pr-pipeline.yaml").json" <<'EOF'
models:
  issue-status:
    field-id: 48484079
    field-events-since: "2026-07-07T09:45:00Z"
    options:
      "84879216": needs-triage
      "86380003": ready
      "86380005": needs-human
    labels:
      needs-triage:
        - needs-triage
      ready:
        - "status: ready"
      needs-human:
        - needs-human
    order:
      - needs-human
      - ready
      - needs-triage
EOF
cat >"$LIVE_ST/api-graphql-first.json" <<'EOF'
{"data": {"repository": {"issues": {"pageInfo": {"hasNextPage": false, "endCursor": null}, "nodes": [
  {"number": 501, "title": "no Work status, another field set", "url": "http://x/i/501", "subIssuesSummary": {"total": 0, "completed": 0},
   "labels": {"nodes": []},
   "issueFieldValues": {"pageInfo": {"hasNextPage": false}, "nodes": [{"name": "medium", "field": {"fullDatabaseId": "49622037"}}]},
   "labelEvents": {"nodes": [{"__typename": "LabeledEvent", "createdAt": "2026-07-19T05:21:55Z", "label": {"name": "needs-triage"}}]},
   "fieldEvents": {"nodes": [{"__typename": "IssueFieldAddedEvent", "createdAt": "2026-07-19T06:21:07Z", "value": "medium", "actor": {"__typename": "Bot", "login": "github-actions"}, "issueField": {"fullDatabaseId": "49622037"}}]}},
  {"number": 502, "title": "Work status set", "url": "http://x/i/502", "subIssuesSummary": {"total": 0, "completed": 0},
   "labels": {"nodes": [{"name": "session-owned"}]},
   "issueFieldValues": {"pageInfo": {"hasNextPage": false}, "nodes": [{"name": "needs-human", "optionId": "IFSSO_86380005",
     "field": {"fullDatabaseId": "48484079", "options": [{"id": "IFSSO_84879216", "fullDatabaseId": "84879216"},
       {"id": "IFSSO_86380003", "fullDatabaseId": "86380003"}, {"id": "IFSSO_86380005", "fullDatabaseId": "86380005"}]}}]},
   "labelEvents": {"nodes": [{"__typename": "LabeledEvent", "createdAt": "2026-07-18T17:03:59Z", "label": {"name": "session-owned"}}]},
   "fieldEvents": {"nodes": [{"__typename": "IssueFieldAddedEvent", "createdAt": "2026-07-19T05:17:07Z", "value": "needs-human", "actor": {"__typename": "User", "login": "op-user"}, "issueField": {"fullDatabaseId": "48484079"}}]}}
]}}}}
EOF
LIVE_ST_Q="$(section "$(MB_GH_FIXTURES="$LIVE_ST" run_stub gql "${FIX_ARGS[@]:2}" --merged-json "$TMP/merged-clean.json")" "== Queues")"
assert_not_contains "status live: a pr-pipeline.yaml model with an order: list reads an unset field" "$LIVE_ST_Q" "UNREADABLE"
assert_contains "status live: an unset field reads as the order's last state" "$LIVE_ST_Q" "  needs-triage             1"
assert_contains "status live: a set field counts under its state" "$LIVE_ST_Q" "  needs-human              1"
mkdir -p "$TMP/gql-status-nocursor"
cp "$LIVE_ST/"*.json "$TMP/gql-status-nocursor/"
jq '.data.repository.issues.pageInfo.hasNextPage = true' "$LIVE_ST/api-graphql-first.json" >"$TMP/gql-status-nocursor/api-graphql-first.json"
assert_contains "status live: a next page without a cursor is UNREADABLE" \
  "$(section "$(MB_GH_FIXTURES="$TMP/gql-status-nocursor" run_stub gql "${FIX_ARGS[@]:2}" --merged-json "$TMP/merged-clean.json")" "== Queues")" \
  "UNREADABLE: Work status: a Work status page reported more issues but no cursor to them"

NATIVE_FIXTURES="$SCRIPT_DIR/../../tools/work-item-tracker/adapters/github/fixtures"
jq -n --slurpfile defs "$NATIVE_FIXTURES/gh-planning-statuses.json" '{
  statuses: $defs[0],
  issues: [
    {number: 1, status: {id: 2, name: "Backlog", category: "backlog"}},
    {number: 2, status: {id: 2, name: "Backlog", category: "backlog"}, sub_issues_summary: {total: 2, completed: 0}},
    {number: 3, status: {id: 3, name: "Todo", category: "planned"}},
    {number: 4, status: {id: 4, name: "In progress", category: "started"}},
    {number: 5, status: {id: 8, name: "In review", category: "started"}},
    {number: 6, status: null},
    {number: 7, pull_request: {url: "u"}, status: {id: 8, name: "In review", category: "started"}}
  ]
}' >"$TMP/native-status.json"
OUT_NATIVE="$(run_status --native-status-json "$TMP/native-status.json")"
assert_exit "native status: fixtured brief exits 0" 0 "$?"
NATIVE_Q="$(section "$OUT_NATIVE" "== Queues")"
assert_contains "native status: prints heading under Queues" "$NATIVE_Q" "  Native statuses (open):"
assert_contains "native status: Backlog rolls up parent with open sub-issues" "$NATIVE_Q" "    Backlog                1 (+1 with open sub-issues)"
assert_contains "native status: Todo count" "$NATIVE_Q" "    Todo                   1"
assert_contains "native status: In progress count" "$NATIVE_Q" "    In progress            1"
assert_contains "native status: In review excludes pull requests" "$NATIVE_Q" "    In review              1"
assert_contains "native status: pre-preview null issues count under unset" "$NATIVE_Q" "    unset                  1"
assert_eq "native status: preserves planning-statuses lifecycle order" $'Backlog\nTodo\nIn progress\nIn review\nunset' \
  "$(awk '/^  Native statuses \(open\):/{f=1;next} f && /^    /{sub(/^    /,""); sub(/  +.*/,""); print; next} f{f=0}' <<<"$NATIVE_Q")"
assert_contains "native status: keeps Work status counts intact alongside native statuses" "$NATIVE_Q" "  needs-human              1"

jq '{statuses, issues: [{number: 136, status: null}]}' "$TMP/native-status.json" >"$TMP/native-status-all-null.json"
OUT_NATIVE_NULL="$(run_status --native-status-json "$TMP/native-status-all-null.json")"
assert_not_contains "native status: all-null pre-preview issues omit Native statuses block" \
  "$(section "$OUT_NATIVE_NULL" "== Queues")" "Native statuses (open):"

cp -R "$REST" "$TMP/rest-native"
cp "$NATIVE_FIXTURES/gh-planning-statuses.json" "$TMP/rest-native/$(rest_key "$R/planning-statuses").json"
cp "$NATIVE_FIXTURES/gh-issue-native-status-rest.json" "$TMP/rest-native/$(rest_key "$R/issues?state=open&per_page=100").json"
OUT_REST_NATIVE="$(MB_GH_FIXTURES="$TMP/rest-native" run_stub rest)"
assert_contains "native status rest: live REST path surfaces Backlog from enrolled repo" \
  "$(section "$OUT_REST_NATIVE" "== Queues")" "    Backlog                1"
assert_contains "native status rest: live REST path surfaces In review" \
  "$(section "$OUT_REST_NATIVE" "== Queues")" "    In review              1"
assert_contains "native status rest: live REST path surfaces unset for pre-preview null" \
  "$(section "$OUT_REST_NATIVE" "== Queues")" "    unset                  1"
assert_not_contains "native status rest: un-enrolled repo (no planning-statuses fixture) omits block" \
  "$(section "$OUT_REST" "== Queues")" "Native statuses (open):"
assert_not_contains "native status rest: a 404 planning-statuses read is not UNREADABLE" \
  "$(section "$OUT_REST" "== Queues")" "UNREADABLE"

native_fail_stub() {
  local dir="$TMP/rest-native-$1"
  cp -R "$TMP/rest-native" "$dir"
  rm -f "$dir/$(rest_key "$2").json"
  printf '%s\n' "$3" >"$dir/$(rest_key "$2").err"
  section "$(MB_GH_FIXTURES="$dir" run_stub rest)" "== Queues"
}
NATIVE_403_Q="$(native_fail_stub 403 "$R/planning-statuses" "gh: Resource not accessible by integration (HTTP 403)")"
assert_not_contains "native status rest: a 403 planning-statuses read omits the block" "$NATIVE_403_Q" "Native statuses"
assert_not_contains "native status rest: a 403 planning-statuses read is not UNREADABLE" "$NATIVE_403_Q" "UNREADABLE"
NATIVE_500_Q="$(native_fail_stub 500 "$R/planning-statuses" "gh: Server Error (HTTP 500)")"
assert_contains "native status rest: a 500 planning-statuses read is UNREADABLE" "$NATIVE_500_Q" \
  "  UNREADABLE: native statuses: Server Error (HTTP 500)"
NATIVE_RL_Q="$(native_fail_stub ratelimit "$R/planning-statuses" "gh: API rate limit exceeded for installation (HTTP 403)")"
assert_contains "native status rest: a rate-limited 403 planning-statuses read is UNREADABLE" "$NATIVE_RL_Q" \
  "  UNREADABLE: native statuses: API rate limit exceeded"
NATIVE_PAGE_Q="$(native_fail_stub page "$R/issues?state=open&per_page=100" "gh: Bad Gateway (HTTP 502)")"
assert_contains "native status rest: a failed open-issue page read is UNREADABLE" "$NATIVE_PAGE_Q" \
  "  UNREADABLE: native statuses: Bad Gateway (HTTP 502)"
cp -R "$TMP/rest-native" "$TMP/rest-native-page2"
jq -n '[range(1; 101) | {number: ., status: {id: 2, name: "Backlog", category: "backlog"}}]' \
  >"$TMP/rest-native-page2/$(rest_key "$R/issues?state=open&per_page=100").json"
NATIVE_PAGE2_Q="$(section "$(MB_GH_FIXTURES="$TMP/rest-native-page2" run_stub rest)" "== Queues")"
assert_contains "native status rest: a failed later page keeps the rows read so far" "$NATIVE_PAGE2_Q" "    Backlog                100"
assert_contains "native status rest: a failed later page is PARTIAL" "$NATIVE_PAGE2_Q" \
  "  PARTIAL: the native-status open-issue read failed at page 2 ("
printf 'not json\n' >"$TMP/native-garbage.json"
assert_contains "native status: a malformed --native-status-json is UNREADABLE" \
  "$(section "$(run_status --native-status-json "$TMP/native-garbage.json")" "== Queues")" \
  "  UNREADABLE: native statuses: --native-status-json is neither an object {statuses, issues} nor an array"

SEAM_LOG="$TMP/seam-gh.log"
SEAM_STATE="$TMP/seam-state"
: >"$SEAM_LOG"
MB_GH_LOG="$SEAM_LOG" RUNNER_TEMP='' XDG_STATE_HOME="$SEAM_STATE" run_stub rest >/dev/null
assert_contains "outside CI: each read goes through gh-reads, which adds -i" "$(cat "$SEAM_LOG")" "-i repos/$FIXTURE_REPO"
assert_contains "outside CI: the call log names morning-brief" \
  "$(cut -f2 "$SEAM_STATE/source-control/gh-calls.v1.log" 2>/dev/null)" "morning-brief.sh"
for p in core graphql search code_search; do printf '%s test\n' "$(($(date -u +%s) + 600))" >"$SEAM_STATE/source-control/cooldown-$p"; done
: >"$SEAM_LOG"
OUT_SEAM_COOL="$(MB_GH_LOG="$SEAM_LOG" RUNNER_TEMP='' XDG_STATE_HOME="$SEAM_STATE" run_stub rest)"
assert_contains "a live cool-down: a section reads as a rate limit to retry later" "$OUT_SEAM_COOL" \
  "UNREADABLE: GitHub rate limit, retry after the cool-down"
assert_eq "a live cool-down: gh is not called" "" "$(cat "$SEAM_LOG")"

cost_brief --enterprise 'bad/slug' >/dev/null
assert_exit "enterprise validation: invalid --enterprise slug exits 3" 3 "$?"

ENT_USAGE_CAPTURE="$SCRIPT_DIR/fixtures/gh-enterprise-billing-usage-summary.json"
ENT_BUDGETS_CAPTURE="$SCRIPT_DIR/fixtures/gh-enterprise-billing-budgets.json"
COST_ENT_LIVE="$TMP/rest-cost-enterprise"
mkdir -p "$COST_ENT_LIVE"
cp "$COST_LIVE/"*.json "$COST_ENT_LIVE/"
rm -f "$COST_ENT_LIVE/$(rest_key "orgs/example/settings/billing/usage?year=2026&month=7").json" \
  "$COST_ENT_LIVE/$(rest_key "orgs/example/settings/billing/budgets?per_page=100").json"
jq '.timePeriod = {year: 2026, month: 7}' "$ENT_USAGE_CAPTURE" \
  >"$COST_ENT_LIVE/$(rest_key "enterprises/acme-ent/settings/billing/usage/summary?year=2026&month=7").json"
cp "$ENT_BUDGETS_CAPTURE" \
  "$COST_ENT_LIVE/$(rest_key "enterprises/acme-ent/settings/billing/budgets?per_page=100").json"

ENT_POOL_CONFIG=(--actions-included-minutes 50000 --actions-included-storage-gb 50 --forecast-alert 50
  --required-budgets "under-cap, missing-budget,ending-soon" --anomaly-alert anomaly-example)
COST_ARGS=(--enterprise acme-ent "${ENT_POOL_CONFIG[@]}")
OUT_ENT_FLAG="$(MB_GH_FIXTURES="$COST_ENT_LIVE" MB_AZ_MODE=serve MB_AZ_FIXTURE="$TMP/azure-alert.json" run_stub rest)"
COST_ARGS=("${CLEAR_COST_ARGS[@]}")
COST_ENT_FLAG="$(section "$OUT_ENT_FLAG" "== Cost")"
assert_contains "enterprise flag: reads captured usage/summary (net 0 across Actions SKUs)" "$COST_ENT_FLAG" \
  "OK         GitHub usage 2026-07 actions: net 0"
assert_contains "enterprise flag: computes included minutes from captured enterprise usage/summary" "$COST_ENT_FLAG" \
  "OK         GitHub Actions minutes 2026-07, private repos: 1422 of 50000 minutes included (3%); enterprise summary (includes cost centers; public repos not excluded)"
assert_contains "enterprise flag: computes included storage GB-hours from captured enterprise usage/summary" "$COST_ENT_FLAG" \
  "OK         GitHub Actions storage 2026-07, private repos: 0.88 of 37200 GB-hours included (0%); enterprise summary (includes cost centers; public repos not excluded)"
assert_contains "enterprise flag: reads captured budgets from enterprises/<slug>/settings/billing/budgets" "$COST_ENT_FLAG" \
  "OK         GitHub budget actions: amount 0, stop at limit on"
assert_contains "enterprise flag: surfaces stop-off budget from captured enterprise budgets" "$COST_ENT_FLAG" \
  "ALERT      GitHub budget ghas: amount 0, stop at limit off"
assert_contains "enterprise flag: reports enterprise setting layer" "$COST_ENT_FLAG" \
  "enterprise=acme-ent (flag)"

COST_ARGS=("${ENT_POOL_CONFIG[@]}")
OUT_ENT_ENV="$(COST_ENTERPRISE=acme-ent MB_GH_FIXTURES="$COST_ENT_LIVE" MB_AZ_MODE=serve MB_AZ_FIXTURE="$TMP/azure-alert.json" run_stub rest)"
COST_ARGS=("${CLEAR_COST_ARGS[@]}")
COST_ENT_ENV="$(section "$OUT_ENT_ENV" "== Cost")"
assert_contains "enterprise env: COST_ENTERPRISE routes billing to enterprises/<slug>/settings/billing/usage/summary" "$COST_ENT_ENV" \
  "OK         GitHub Actions minutes 2026-07, private repos: 1422 of 50000 minutes included (3%); enterprise summary (includes cost centers; public repos not excluded)"
assert_contains "enterprise env: reports enterprise env layer" "$COST_ENT_ENV" \
  "enterprise=acme-ent (env)"

COST_ARGS=(--enterprise acme-ent "${ENT_POOL_CONFIG[@]}")
OUT_ENT_PREF="$(COST_ENTERPRISE=wrong-ent MB_GH_FIXTURES="$COST_ENT_LIVE" MB_AZ_MODE=serve MB_AZ_FIXTURE="$TMP/azure-alert.json" run_stub rest)"
COST_ARGS=("${CLEAR_COST_ARGS[@]}")
assert_contains "enterprise precedence: --enterprise flag beats COST_ENTERPRISE env" "$(section "$OUT_ENT_PREF" "== Cost")" \
  "OK         GitHub Actions minutes 2026-07, private repos: 1422 of 50000 minutes included (3%)"

jq '.timePeriod = {year: 2026, month: 7} | .usageItems[0].netAmount = 4.25' "$ENT_USAGE_CAPTURE" >"$TMP/ent-summary-charge.json"
COST_ENT_CHARGE="$(section "$(cost_brief --enterprise acme-ent --billing-usage-json "$TMP/ent-summary-charge.json" \
  --billing-budgets-json "$ENT_BUDGETS_CAPTURE" --org-scan-json "$TMP/org-scan-clear.json" --azure-json "$TMP/azure-clear.json" \
  --actions-included-minutes 50000 --actions-included-storage-gb 50)" "== Cost")"
assert_contains "enterprise summary charge: nonzero netAmount alerts" "$COST_ENT_CHARGE" \
  "ALERT      GitHub usage 2026-07 actions: net 4.25"

jq '.timePeriod = null' "$ENT_USAGE_CAPTURE" >"$TMP/ent-summary-bad-tp.json"
COST_ENT_BAD_TP="$(section "$(cost_brief --enterprise acme-ent --billing-usage-json "$TMP/ent-summary-bad-tp.json" \
  --billing-budgets-json "$ENT_BUDGETS_CAPTURE" --org-scan-json "$TMP/org-scan-clear.json" --azure-json "$TMP/azure-clear.json")" "== Cost")"
assert_contains "enterprise summary fail closed: malformed timePeriod is UNREADABLE" "$COST_ENT_BAD_TP" \
  "UNREADABLE GitHub usage 2026-07: could not parse the billing usage"

jq -n '{usageItems: [
  {date: "2026-07-01T00:00:00Z", product: "Actions", sku: "actions_linux", unitType: "minutes", quantity: 1422, repositoryName: "app-private", grossAmount: 7, discountAmount: 7, netAmount: 0},
  {date: "2026-07-01T00:00:00Z", product: "Actions", sku: "actions_storage", unitType: "gigabyte-hours", quantity: 12.5, repositoryName: "app-private", grossAmount: 0.1, discountAmount: 0.1, netAmount: 0}
]}' >"$TMP/billing-usage-ent-casing.json"
COST_ENT_CASING="$(section "$(cost_brief --billing-usage-json "$TMP/billing-usage-ent-casing.json" \
  --billing-budgets-json "$ENT_BUDGETS_CAPTURE" --org-scan-json "$TMP/org-scan-clear.json" --azure-json "$TMP/azure-clear.json" \
  --actions-included-minutes 50000 --actions-included-storage-gb 50)" "== Cost")"
assert_contains "case-insensitive units: capitalized Actions + lowercase minutes count toward included pool" "$COST_ENT_CASING" \
  "OK         GitHub Actions minutes 2026-07, private repos: 1422 of 50000 minutes included (3%)"
assert_contains "case-insensitive units: hyphenated gigabyte-hours count toward included storage" "$COST_ENT_CASING" \
  "OK         GitHub Actions storage 2026-07, private repos: 12.5 of 37200 GB-hours included (0%)"

printf '{"message": "Not Found", "documentation_url": "https://example.invalid/docs", "status": "404"}\n' >"$TMP/billing-404.json"
printf '{"message": "Billing for this organization is managed by an enterprise.", "documentation_url": "https://example.invalid/docs", "status": "403"}\n' >"$TMP/billing-403-ent.json"
COST_404_ORG="$(section "$(cost_brief --billing-usage-json "$TMP/billing-404.json" --billing-budgets-json "$TMP/billing-403-ent.json" \
  --org-scan-json "$TMP/org-scan-clear.json" --azure-json "$TMP/azure-clear.json")" "== Cost")"
assert_contains "org billing 404: degrades with actionable org/enterprise diagnostic" "$COST_404_ORG" \
  "UNREADABLE GitHub usage 2026-07: Not Found (org billing endpoint not found: org may not exist, may be a personal account, or billing may be enterprise-managed; pass --enterprise <slug> or set COST_ENTERPRISE)"
assert_contains "org billing 403 enterprise: degrades with actionable enterprise diagnostic" "$COST_404_ORG" \
  "UNREADABLE GitHub budgets: Billing for this organization is managed by an enterprise. (org billing may be managed by an enterprise; pass --enterprise <slug> or set COST_ENTERPRISE)"

printf '{"message": "Must be an enterprise owner or billing manager.", "documentation_url": "https://example.invalid/docs", "status": "403"}\n' >"$TMP/billing-ent-403.json"
COST_ENT_403="$(section "$(cost_brief --enterprise acme-ent --billing-usage-json "$TMP/billing-ent-403.json" --billing-budgets-json "$TMP/billing-ent-403.json" \
  --org-scan-json "$TMP/org-scan-clear.json" --azure-json "$TMP/azure-clear.json")" "== Cost")"
assert_contains "enterprise billing 403: names enterprise admin or billing manager fix" "$COST_ENT_403" \
  "UNREADABLE GitHub usage 2026-07: enterprise admin or billing manager needed: run gh auth login with an enterprise admin or billing manager account"

COST_ORG_404_LIVE="$TMP/rest-cost-org-404"
mkdir -p "$COST_ORG_404_LIVE"
cp "$COST_LIVE/"*.json "$COST_ORG_404_LIVE/"
rm -f "$COST_ORG_404_LIVE/$(rest_key "orgs/example/settings/billing/usage?year=2026&month=7").json" \
  "$COST_ORG_404_LIVE/$(rest_key "orgs/example/settings/billing/budgets?per_page=100").json"
COST_ARGS=("${ALERT_CONFIG[@]}")
OUT_ORG_404_LIVE="$(MB_GH_FIXTURES="$COST_ORG_404_LIVE" MB_AZ_MODE=serve MB_AZ_FIXTURE="$TMP/azure-alert.json" run_stub rest)"
COST_ARGS=("${CLEAR_COST_ARGS[@]}")
COST_ORG_404_LIVE_SEC="$(section "$OUT_ORG_404_LIVE" "== Cost")"
assert_contains "org billing 404 live: usage degrades with actionable diagnostic" "$COST_ORG_404_LIVE_SEC" \
  "UNREADABLE GitHub usage 2026-07: Not Found (HTTP 404)"
assert_contains "org billing 404 live: usage diagnostic names org/enterprise possibilities and flags" "$COST_ORG_404_LIVE_SEC" \
  "(org billing endpoint not found: org may not exist, may be a personal account, or billing may be enterprise-managed; pass --enterprise <slug> or set COST_ENTERPRISE)"
assert_contains "org billing 404 live: budgets degrades with actionable diagnostic" "$COST_ORG_404_LIVE_SEC" \
  "UNREADABLE GitHub budgets: Not Found (HTTP 404)"

mb_finish "morning-brief-c.test.sh"
