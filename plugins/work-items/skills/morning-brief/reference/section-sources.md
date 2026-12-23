# morning-brief: section sources

## Degraded sections

- **Cost section:** failed sub-reads print `UNREADABLE` with fix alongside working lines (exit `6`; exit `5` only if every line failed). `ALERT` never fails exit code. Capped reads print `PARTIAL`.
- **List caps & empty-search guard:** capped lists print `PARTIAL` (`N+` for queues, `--stuck-limit` cap on stuck, search caps). Zero-count queue/stuck searches are cross-checked against REST listing; nonzero/failed REST prints `count unavailable` on a `PARTIAL` line. A zero open agent-decided search is confirmed the same way; unconfirmed prints `PARTIAL` and keeps the bookmark.
- **Cloud proxy REST fallback:** on GraphQL 403 ([GitHub proxy](https://code.claude.com/docs/en/cloud-environments#github-proxy)), sections 1–4 fall back to REST (`review=n/a`, up to `--pr-limit` default 50, retrying null `mergeable` per [REST pulls](https://docs.github.com/en/rest/pulls/pulls#get-a-pull-request)); Stranded findings, Stuck, Agent-decided, and Owner touches print `UNREADABLE`.
- **Clean PR verification:** compares each clean PR against base tip up to `--pr-limit` ([compare](https://docs.github.com/en/rest/commits/commits#compare-two-commits); [test merge commit changelog](https://github.blog/changelog/2026-02-19-changes-to-test-merge-commit-generation-for-pull-requests)); PRs that are behind base, whose comparison failed, or that fell past the cap print `UNVERIFIED` (plus `PARTIAL` if capped).
- **Lanes day-slicing:** re-reads per UTC day when the week's search returns fewer runs than its `total_count` ([workflow runs](https://docs.github.com/en/rest/actions/workflow-runs?apiVersion=2022-11-28#list-workflow-runs-for-a-workflow)).

## Work status

Reads `models.issue-status` from default-branch `docs/conventions/pr-pipeline.yaml` (no tracker binding needed; falls back to labels alone when absent) per [`tracker-seam.md`](../../../reference/tracker-seam.md) ("Reading an item's status"). Display reader only (no setter check). GraphQL reads open issues (1,000 cap, `PARTIAL` past cap) with labels, Work status, and field/label events (Stuck dates by newest field event; Owner touches drop bot changes before `field-events-since`). Over REST, Queues and Parked read field values (1,000 cap) and Stuck is `UNREADABLE`. Failed model/field reads mark dependent sections `UNREADABLE`.

If native GitHub Issue Statuses (`GET /repos/{owner}/{repo}/planning-statuses`) are enabled and non-null, Queues also prints `Native statuses (open):` (omitted cleanly on `404`/`403` or all-null; `UNREADABLE`/`PARTIAL` on other errors; `--native-status-json <file>` for fixtures).

## What each section reports

| Section | Source | Key behavior |
| --- | --- | --- |
| Queues | Label counts or Work status open-issue read | Defaults to `DEFAULT_QUEUE_LABELS` in [scripts/morning-brief.sh](../scripts/morning-brief.sh) filtered to existing repo labels (`--queue-labels` pins). Excludes parents with open sub-issues (`(+N with open sub-issues)`) |
| Stuck | Paged GraphQL per shown queue label (`LABELED_EVENT`) | Open issues and PRs older than `--stuck-days` (default 7), oldest first, capped at `--stuck-limit` (default 20, `PARTIAL` past cap). Missing timeline event prints `days unknown`. Read-only |
| Merge-ready PRs | Non-draft `CLEAN` PRs (`gh pr list` / REST) | Glance signal (`reviewDecision` shown, not required; `n/a` on REST); compares head vs base up to `--pr-limit` (`UNVERIFIED` if behind/failed/capped) |
| Parked decisions | Open issues with decision label (`needs-owner-decision` or binding remap) | Surfaces the first `RECOMMENDED` line per issue with its source, `(issue body)` or `(comment by <login>)`. Text after the marker beats text only before it; within each, uppercase wins, case-insensitive fallback; `--decision-label` pins |
| Lane telemetry | Loop-lane telemetry issue comments | Per-lane `last-cycle` age (`STALE` past `--stale-hours`, default 6) and `flags:`, with `(comment by <login>)`. Logins print as each source returns them, so one App can read differently over REST and GraphQL |
| Stranded findings | Merged PRs with unresolved review threads **created after merge** | One line per PR at worst severity + count, since older of `--stranded-days` (default 3) and bookmark |
| Landed | Merged PRs since local `landed_at` (first run: 1 day) | Count + `--landed-sample` (default 3) evenly spaced links ("Read these"); advances `landed_at` only on complete read; `UNREADABLE` on REST |
| Agent-decided | `agent-decided` issues since local `agent_decided_at` | Links newest `**Agent decision recorded.**` comment by lane identity; notes owner `**Decision recorded.**` returns issue to triage; `UNREADABLE` on REST |
| Lanes | Last 7 days of lane workflow runs + job annotations (`--lane-read-limit`, default 200) | Runs, failures by class (rate-limit, max-turns, auth, shell-failed, review-unposted, other), limit stops, restarts, max/p90 turns (`CHECK` at ≥80% cap), `KEY:` alerts (`auth`/`credit-stop`), `SPEND:` API-key daily estimates ([Manage costs](https://code.claude.com/docs/en/costs#track-your-costs)), and model-usage table (`RECOMMENDED` past `--max-turns-hits`). Leaves `handoff: true` legs out of the lane rows and the model table; `KEY:`/`SPEND:` still count them |
| Owner touches | Last `--touch-days` (default 2) UTC days via GraphQL | Operator approvals/merges/lifts, hold waits, untouched-PR share (bots/lane-identity excluded; merge is not a touch), trusted `work-items:escalation` breakdown by lane/kind/reason, top 10 items; `UNREADABLE` on REST |
| Cost | GitHub org billing/budgets/collaborators/workflows + Azure budgets/Defender/Log Analytics/Advisor | `OK`/`ALERT`/`INFO`/`UNREADABLE` per check (nonzero net spend, Actions usage ≥ `--usage-alert-percent` default 50% (usage lines are `INFO` when included minutes/storage are unset), GitHub budgets above 0 or not stopping at their limit, non-admin collaborators, `pull_request_target`/`workflow_run` `_CLAUDE_`/inherited secrets, Azure budget/anomaly/expiry/log-cap/Defender spend/write alerts). Fixture runs stay offline unless `--org`/`--subscription` passed |

## Upstream pointers

The Owner touches section reads timeline items by type and a per-day `updated:` range. Read the
item types and the qualifier live:

- **Pointer**: <https://docs.github.com/en/graphql/reference/issues#enum-issuetimelineitemsitemtype>,
  <https://docs.github.com/en/graphql/reference/pulls#enum-pullrequesttimelineitemsitemtype> and
  <https://docs.github.com/en/search-github/searching-on-github/searching-issues-and-pull-requests#search-by-when-an-issue-or-pull-request-was-created-or-last-updated>.

It pages that search 50 at a time, not 100. No docs page covers the page size's effect on item
timelines; check it with the probe:

- **Pointer**: probe: run the section's search over one day at `first:100` and at `first:50`, and
  count the results whose label timeline comes back empty; the larger page must not lose any.
- **As of**: 2026-10-29
- **Recheck trigger**: the probe shows no loss at `first:100`, or a day's counts change with the
  page size.

The Stuck section depends on two GraphQL facts, the result cap of a search and the fields of a
labeled event. Read both live:

- **Pointer**: <https://docs.github.com/en/graphql/reference/search#query-search> and
  <https://docs.github.com/en/graphql/reference/issues#object-labeledevent>.

The Agent-decided section reads the same two facts, and its closed-issue search uses the `closed:`
qualifier with a time and a UTC offset. Read the qualifier live:

- **Pointer**: <https://docs.github.com/en/search-github/searching-on-github/searching-issues-and-pull-requests#search-by-when-an-issue-or-pull-request-was-closed>.

The Lanes section parses text two components write: the lane-outcome record the repo's lanes
emit, and the action's turn-cap annotation. When a row's classes or turns look wrong, read the
current shapes live:

- **Pointer**: the lane-outcome record and its classes, at the `lane-outcome record contract:`
  line under the Lanes heading (the `lane_outcome_contract_ref` key under `morning_brief:`). With
  no such line the repo points at no record documentation; the brief reads records with `v` 1,
  and their `lane`, `outcome`, `class`, `turns`, `maxTurns`, `models`, `handoff`, `shellFailed`,
  `credential` (`kind`, `role`, `secret`), `fallback` and `costUsd`, from the JSON after the
  `lane-outcome` marker in a job's annotations.
- **Pointer**: the turn-cap annotation, claude-code-action
  [`base-action/src/run-claude-sdk.ts`](https://github.com/anthropics/claude-code-action/blob/main/base-action/src/run-claude-sdk.ts).

A pipeline lane's activity is read from the name of the job that carries the record, which the
pipeline lanes name after the activity, so it costs no read beyond the jobs read. The
`<lane> / <activity>` check runs the pipeline posts copy the same record and are not read. The
job-name shape this relies on is not documented upstream; the shape assumed is the jobs fixture
of the probe below:

- **Pointer**: probe: the case "rest: the activity comes from the caller job of the job that
  carries the record" in [`morning-brief-a.test.sh`](../morning-brief-a.test.sh), checked against a live
  pipeline run's jobs read.
- **As of**: 2026-10-17
- **Recheck trigger**: a pipeline lane's model-usage rows show only the lane name, or GitHub
  documents how it names a reusable workflow's jobs.

The Cost section's reads are meant to cost nothing and change nothing. Microsoft's pricing for these
services, and the ways a Defender plan starts billing: the pointers below. The activity line watches
Defender plan, policy assignment and role assignment writes; the Defender charges line reads the
month's Defender cost. Two Azure reads are POSTs that read only, both through `az rest --method
post`: the Cost Management query and the Log Analytics Usage-table query (the Logs query API, so no
az extension is needed); every other Azure read is a GET. A throttled or failed query is `UNREADABLE` and is not
retried; the brief makes one Cost Management query per run and reads its next pages, up to 20,
only from the same query endpoint (a `nextLink` naming any other path is `UNREADABLE`, never POSTed). What a Log Analytics query of the Usage table costs: the table
plans pointer below.
The GitHub org scan lists the org's repos and admins once, then per live repo reads its direct
collaborators and the workflow files in `.github/workflows` at its default branch, at most
`--workflow-read-limit` files per run.
The script never passes `--refresh` to `az advisor recommendation list`, never calls `az graph`,
and runs az with dynamic extension install set to `no`, carried through `WSLENV` to a Windows az
under WSL. A GitHub billing 403 whose message names admin rights, a billing manager or an
organization owner is `UNREADABLE` with the org-admin fix; any other 403 is `UNREADABLE` with its
message (who may call these endpoints: the GitHub pointers below).

Each pointer below is followed by its recheck trigger.

- Foundational CSPM and the secure score:
  <https://learn.microsoft.com/en-us/azure/defender-for-cloud/concept-cloud-security-posture-management#plan-pricing>.
  Recheck: that section prices Foundational CSPM.
- How paid plans and the trial start:
  <https://learn.microsoft.com/en-us/azure/defender-for-cloud/connect-azure-subscription#enable-all-paid-plans-on-your-subscription>.
  Recheck: that section adds a way a plan starts billing.
- A policy assignment that can turn plans on:
  <https://learn.microsoft.com/en-us/azure/defender-for-cloud/onboard-management-group#optional-policy-definition-modifications>.
  Recheck: the policy's default `pricingTier` changes.
- Plan management in the Defender portal:
  <https://learn.microsoft.com/en-us/azure/defender-for-cloud/release-notes#cloud-security-plan-management-in-the-defender-portal>.
  Recheck: that entry leaves preview or migrates subscriptions on its own.
- The activity log's retention and charge, and its CLI read:
  <https://learn.microsoft.com/en-us/azure/azure-monitor/fundamentals/activity-log#retention-period>.
  Recheck: that section adds a charge.
- What `--refresh` does: <https://learn.microsoft.com/en-us/cli/azure/advisor/recommendation#az-advisor-recommendation-list>.
  Recheck: the parameter's description changes.
- `az graph` and its extension: <https://learn.microsoft.com/en-us/cli/azure/graph#az-graph-query>.
  Recheck: the command moves into the core CLI.
- Advisor's price: <https://azure.microsoft.com/en-us/products/advisor#Pricing>. Recheck: that
  section names a charge.
- Budgets and their current spend:
  <https://learn.microsoft.com/en-us/azure/cost-management-billing/costs/tutorial-acm-create-budgets#costs-in-budget-evaluations>.
  Recheck: that section changes what current spend counts.
- The dynamic-install setting and its environment variable:
  <https://learn.microsoft.com/en-us/cli/azure/azure-cli-configuration#cli-configuration-values-and-environment-variables>.
  Recheck: `extension.use_dynamic_install` or the `AZURE_{section}_{name}` rule changes.
- Cost Management's price: <https://azure.microsoft.com/en-us/pricing/details/cost-management/>
  (the page has no section anchor). Recheck: the page names a charge for Azure.
- The cost query's `UsageDate` column and `nextLink`:
  <https://learn.microsoft.com/en-us/rest/api/cost-management/query/usage#examples>. Recheck: the
  Daily example drops `UsageDate` or changes its format.
- What a query of a Log Analytics table costs, by table plan:
  <https://learn.microsoft.com/en-us/azure/azure-monitor/logs/cost-logs#table-plans>. Recheck: that
  section changes what a query charges.
- The Logs query endpoint, its token audience and its `tables` response:
  <https://learn.microsoft.com/en-us/azure/azure-monitor/logs/api/overview#query-endpoint> and
  <https://learn.microsoft.com/en-us/azure/azure-monitor/logs/api/access-api#public-api-endpoint>;
  a `200` with an `error` beside `tables` is a partial result, read as `UNREADABLE`:
  <https://learn.microsoft.com/en-us/azure/azure-monitor/logs/api/response-format#azure-monitor-log-analytics-api-errors>.
  Recheck: the endpoint, its `v1` path, the `columns`/`rows` table shape or the partial-error
  shape changes, or `az monitor log-analytics query` moves into the core CLI.
- The query's rate limits and how often to query:
  <https://learn.microsoft.com/en-us/azure/cost-management-billing/costs/manage-automation#data-latency-and-rate-limits>.
  Recheck: that section changes its limits or its query frequency.
- Defender meter names in Cost Management:
  <https://learn.microsoft.com/en-us/azure/defender-for-cloud/disable-plans#confirm-resource-level-defender-is-off>.
  Recheck: Defender charges appear under a service or meter category without "Defender" or
  "Security Center".
- Who may call the GitHub billing usage endpoint:
  <https://docs.github.com/en/rest/billing/usage#get-billing-usage-report-for-an-organization>.
  Recheck: that section changes its role requirement or documents its 403 text.
- Who may call the GitHub budgets endpoint:
  <https://docs.github.com/en/rest/billing/budgets#get-all-budgets-for-an-organization>.
  Recheck: that section changes its role requirement or documents its 403 text.
- Which Actions usage is free and how storage accrues:
  <https://docs.github.com/en/billing/concepts/product-billing/github-actions#how-use-of-github-actions-is-measured>
  and <https://docs.github.com/en/billing/concepts/product-billing/github-actions#how-storage-billing-works>.
  Recheck: either section changes what is free or how storage is measured.
- The amounts each plan includes:
  <https://docs.github.com/en/billing/concepts/product-billing/github-actions#included-compute-usage-and-storage>.
  Recheck: that table changes, or a multiplier applies to minutes.
- The org repo list and its `visibility`:
  <https://docs.github.com/en/rest/repos/repos#list-organization-repositories>. Recheck: the field
  is renamed or the usage report starts naming visibility.
- Org admins: <https://docs.github.com/en/rest/orgs/members#list-organization-members>; direct
  collaborators: <https://docs.github.com/en/rest/collaborators/collaborators#list-repository-collaborators>;
  workflow files: <https://docs.github.com/en/rest/repos/contents#get-repository-content>.
  Recheck: any of these changes its parameters or access rule.
- Fork-triggered events:
  <https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#pull_request_target>
  and <https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#workflow_run>.
  Recheck: another event gains access to secrets on a fork's change.
- What a Log Analytics query on an Analytics-plan table is charged:
  <https://learn.microsoft.com/en-us/azure/azure-monitor/logs/cost-logs#table-plans>; the Usage table's
  plans: <https://learn.microsoft.com/en-us/azure/azure-monitor/reference/tables/usage#table-attributes>.
  Recheck: the Analytics query row changes, or the Usage table supports another plan.
- The daily cap: <https://learn.microsoft.com/en-us/azure/azure-monitor/logs/daily-cap#how-the-daily-cap-works>.
  Recheck: `workspaceCapping.dailyQuotaGb` or its no-cap value changes.
- Budgets with their forecast: <https://learn.microsoft.com/en-us/rest/api/consumption/budgets/list#response>.
  Recheck: the script's pinned `api-version` is retired, or `forecastSpend` moves.
- Scheduled actions (the anomaly alert):
  <https://learn.microsoft.com/en-us/rest/api/cost-management/scheduled-actions/list#response>.
  Recheck: the script's pinned `api-version` is retired, or `schedule.endDate` moves.

The bookmark is one file per repo under the plugin data dir. After a full read of the section it
moves to this run's `--stranded-days` floor; a failed or partial read leaves it where it was. A
merge therefore leaves the window only after a full read covered it and it fell behind that run's
floor, however long the gap between runs.

A review that lands after a merge has nowhere to go: the merge gate already passed, the babysit
lane works *open* PRs, and nothing on a merged PR surfaces its open threads. This section is the only
place they appear. The comment-vs-merge timestamp comparison is the discriminator, a thread
that predates the merge was visible to the gate and is an ordinary unresolved thread, not this
failure mode.

The telemetry issue is auto-discovered by title; pass `--telemetry-issue N` to pin it.
When no such issue exists (e.g. a consuming repo without loop-lane telemetry), that
section reports "no telemetry issue found" and the rest of the brief still renders.
A search that could not run is a different state: the section is `UNREADABLE`.

Queue labels default to the plugin's label taxonomy and are filtered to labels
that actually exist in the target repo on live runs, so a consuming repo with a
different scheme does not show misleading `0`/`?` rows. Pass `--queue-labels` to
pin a custom comma-separated set; pass `--decision-label` to pin the parked-decision
label. When none of the configured queue labels exist, the Queues section reports
"no queue labels found" and the rest of the brief still renders.
