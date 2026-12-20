# Candidate discovery: finding and cross-referencing

Steps 1 and 2 of the workflow in [`../SKILL.md`](../SKILL.md), which runs them after the
role-label preflight and before Step 3 presents anything to the user. The tier ladder these queries
serve stays in the hub; this file owns how each tier is queried and which candidates survive.

## Contents

- [Step 1: Find candidates](#step-1-find-candidates)
- [Step 2: Cross-reference with open items](#step-2-cross-reference-with-open-items)

## Step 1: Find candidates

For each tier, emit the corresponding query:

- **Recurring tiers (1, 4):** filter the schedule locally:

  ```bash
  SCHEDULE="<project root>/.github/recurring-schedule.json"
  if [[ -f "$SCHEDULE" ]]; then
    jq --arg today "$(date +%Y-%m-%d)" \
      '[.items[] | select(.next_due != null and .next_due <where_expr> $today)] | sort_by(.<sort-by>)' "$SCHEDULE"
  fi
  ```

  `<project root>` is the literal path [`tracker-seam.md`](../../../reference/tracker-seam.md) "Project root" resolves, in its own Bash call before this snippet and each later one in this file.

  where `<where_expr>` is `<=` (current/overdue) or `>` (not-yet-due) per the tier's `where` field.
  A schedule row carries no priority: a recurring candidate's priority is its open recurring
  item's, which Step 2's cross-reference reads. Rank tiers 1 and 4 by that priority after Step 2,
  keeping this `next_due` order between equal ranks; a row with no open item has no priority and
  ranks below every candidate with one.

- **Frontier tiers (2, 3):** the seam derives the frontier (open ∧ `blocked_by_count == 0` ∧ unassigned); filter its output by the tier's category/recurring criteria core-side:

  ```bash
  TRACKER="<plugin-root>/tools/work-item-tracker/work-item-tracker.sh"
  [[ -f "$TRACKER" ]] || TRACKER="<project root>/tools/work-item-tracker/work-item-tracker.sh"
  "$TRACKER" list-frontier --autonomous
  ```

  `--autonomous` additionally excludes, on label storage or with an unset Work status, items carrying the human-gated role label (`needs-human` by default, and `needs-human` too when that role is remapped. [`reference/label-taxonomy.md`](../../../reference/label-taxonomy.md) "Canonical roles") or a `hold_labels` label and, on field storage, items whose Work status holds them ([`reference/tracker-seam.md`](../../../reference/tracker-seam.md) "Reading an item's status"). A non-zero exit aborts candidate selection and is reported; it is never an empty frontier. Tier 2 keeps only `area: guardrails` items that do not carry the resolved recurring-maintenance label; tier 3 keeps the rest of that non-recurring set. Both tiers rank by priority (the `work_priority_order` rank in the hub's "Selection Priority"): one `get-statuses --field Priority` read over the frontier ids, and each item's `priority:` label from this read where the field is null. Within a rank, apply tier 3's **oldest-first** ordering by sorting the candidates on the `created_at` each frontier item carries (the tracker seam's `CONTRACT.md`, "JSON output contract") before picking the top one; that ordering needs no further read. A candidate whose `created_at` is `null` or absent sorts after every timestamped one, and those, like equal timestamps, order by ascending item number, a fixed tie-break so the pick is deterministic. Provider search syntax never leaves the adapter, the label filter runs over the labels `list-frontier` already returns.

**Exclude in-flight frontier candidates (open linked PR).** A frontier candidate (tiers 2–3) that already has an open PR targeting it for closure is work already in flight. Drop it from the pickable set so it is not re-picked. For each surviving frontier number, query the bound adapter's *open linked PRs* operation (GitHub: [`<plugin-root>/tools/work-item-tracker/adapters/github/README.md`](../../../tools/work-item-tracker/adapters/github/README.md) "Open linked PRs") and exclude the number when it reports an open PR closing that item. Only a **same-repository** PR counts (its head branch lives in the item's repository): a fork's or another repository's `Closes #N` PR is an outsider's proposal, and counting it would let anyone park an item by opening a PR. The adapter operation applies that filter; never widen it. The **closing-keyword linkage** is the authoritative signal, the same `Closes #N` / native-closing-keyword linkage `pr-issue-linkage` enforces (owned by `/source-control:pull-request`), so an intentional `Refs #N` opt-out does not exclude its issue. Provider search syntax never leaves the adapter, this filter reads only the open-closing-PR boolean the adapter returns per number. **Fail closed when the in-flight check itself fails:** a query that errors (the adapter operation exits non-zero and returns no boolean, expired token, rate limit, network error) is *not* a `false`; exclude the number this cycle rather than treating an unconfirmed check as "no open PR", which would re-dispatch precisely when in-flight state could not be verified. **Fail open when the bound provider exposes no PR host:** the offline `local-markdown` binding is never a coordination surface and touches no network tool ([`<plugin-root>/tools/work-item-tracker/CONTRACT.md`](../../../tools/work-item-tracker/CONTRACT.md) "local-markdown adapter"), so when no PR-host operation is available this filter has nothing to query. Keep the candidate rather than blocking or reaching for a network tool.

Tiers flagged `last-resort: true` are skipped if any prior tier yielded a candidate.

## Step 2: Cross-reference with open items

For tier 1 and tier 4 (recurring candidates), cross-reference against open items, the recurring-issues automation may have already created one (adapter: "List items", `--label <resolved recurring-maintenance label>`, with bodies). Pass an explicit `--limit` covering every open recurring issue: the default truncation would silently drop rows, so a bare read can miss an existing recurring issue and wrongly fall through to the create path below, duplicating it. Page per the adapter "List items" note if they exceed the max page size. An item belongs to the row whose `id` its body's `<!-- recurring-schedule id=<id> -->` line names, exactly, never matched by title ([`reference/issue-conventions.md`](../../../reference/issue-conventions.md) "Recurring marker"), so a retitled item still holds its row and no row can claim another row's item. This mirrors the same marker rule in the `/work-items:track due` action.

**Due-recurring tiers (`where: 'next_due <= today'`):** if no open item exists, create one via the `/work-items:track add` action pattern before claiming. Create it only for the candidate finally selected, once its precondition below has passed: the cross-reference that feeds ranking only reads existing items and creates none, so a row the precondition skips never gets an item. While any open labeled item has no marker, create none: it may be the selected row's item from before the marker, so report it as needing a marker and skip the create rather than risk a duplicate. These items are actionable now. Dead-ending without an item to hold would strand work.

**Last-resort recurring tiers (`last-resort: true` AND `where: 'next_due > today'`):** by design the consuming repo's recurring-issues automation typically creates items only when `next_due <= today`, so there is usually no open item to hold. Since picking early shifts the cadence, **skip last-resort candidates that have no open item and advance to the next candidate**. Only hold/claim a last-resort item when an open one already exists. If every last-resort candidate is skipped for lack of an item, report "no actionable work" rather than forcing one into existence.

**Standing-item preconditions (tiers 1 and 4).** After Step 2 has cross-referenced every row in the tier once against existing items (a read only) and ranked them, and before the due-recurring create path and claim, evaluate any `precondition` on the top-ranked candidate's schedule row; when it skips that candidate, evaluate the next one in rank order ([`reference/standing-item-preconditions.md`](../../../reference/standing-item-preconditions.md)):

```bash
SCHEDULE="<project root>/.github/recurring-schedule.json"
EVAL="<plugin-root>/scripts/evaluate-schedule-precondition.sh"
[[ -f "$EVAL" ]] || EVAL="<project root>/plugins/work-items/scripts/evaluate-schedule-precondition.sh"
"$EVAL" "$SCHEDULE" "<schedule-item-id>"   # add --operator-confirmed when the operator affirmed
```

- Exit `0` with `met` or `no-precondition` → proceed.
- Exit `2` with `needs-confirmation` → surface the printed `prompt` inline, **skip this candidate**, and do not claim. Autonomous invocations must skip without claiming unless the invocation explicitly records operator confirmation for that schedule id (then pass `--operator-confirmed`).
- Exit `1` with `unmet` → skip the candidate and report why.
