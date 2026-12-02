# Action: `stats`

Present a dashboard summarizing the current state of work items.

## Workflow

1. **Fetch category counts** and **status/assignee counts** using the aggregation projections in the bound adapter's operations reference (GitHub: `${CLAUDE_PLUGIN_ROOT}/tools/work-item-tracker/adapters/github/README.md` "Aggregate / count (dashboard + hygiene)", bare reads). An adapter with no aggregation projection (local-markdown: `${CLAUDE_PLUGIN_ROOT}/tools/work-item-tracker/adapters/local-markdown/README.md` "List / frontier") counts the rows of `work-item-tracker.sh list-items --state open`, filtered with `--label <name>` per category; never use the GitHub projection or read the item files directly.

1. **Check recurring due items** (optional, degrading gracefully when the consuming repo has no recurring schedule):

```bash
SCHEDULE="<project root>/.github/recurring-schedule.json"
if [[ -f "$SCHEDULE" ]]; then
  jq --arg today "$(date +%Y-%m-%d)" \
    '[.items[] | select(.next_due != null and .next_due <= $today)] | length' "$SCHEDULE"
else
  echo 0  # no recurring schedule configured
fi
```

`<project root>` is the literal path [`tracker-seam.md`](../../../reference/tracker-seam.md) "Project root" resolves, in its own Bash call before this snippet.

1. **Present:**

```markdown
## Work Items Dashboard

| Category | Open |
|----------|------|
| category:<your-category-1> | X |
| category:<your-category-2> | X |
| (one row per `category:` label the repo defines) | |
| **Total** | **X** |

**Containers:** X open parents with open sub-issues, left out of the counts above (#N, #N)
**Claimed:** X items (assigned: a tracker claim is an assignee + lease)
**Unassigned:** X items (no assignee, available for pickup)
**Recurring due:** X items past their `next_due` date (use `/work-items:track due` to see them)
```

## Notes

- The aggregation projections page to the `--limit` the adapter README sets for each count. When the repo holds more open items than that limit (the claimed projection's `read` reaches it), the counts are approximate. Say so and point at `/work-items:track list` with filters for the full set.
- For the category breakdown, items with no `category:*` label are counted as "uncategorized."
- Every count leaves out a parent with open sub-issues and lists it on the Containers line instead: a split copies the parent's done-when into its children, so the children carry its work. The adapter's projections apply the exclusion; a provider with no sub-items has no Containers line.
