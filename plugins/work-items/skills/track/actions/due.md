# Action: `due`

Show recurring items that are past their `next_due` date.

## Usage

```text
/work-items:track due
```

## Workflow

1. **Resolve the recurring-maintenance role label before any tracker read.** Read
   the binding the seam resolves (the `tracker` mapping of `<home>/work-items.yaml`) at action
   entry and resolve
   `config.role_labels["recurring-maintenance"]`; use `recurring` when the file or entry is
   absent (the documented default, no warning). Stop on a malformed, empty, or non-string
   configured value. Use the resolved string in every adapter filter below, and never also query
   the default `recurring` literal once a remap resolves.

1. **Read the recurring schedule:**

Read `.github/recurring-schedule.json` and filter items where `next_due <= today`. When the file is absent, report "no recurring schedule configured" and stop. Use jq for the initial filter:

```bash
SCHEDULE="<project root>/.github/recurring-schedule.json"
if [[ -f "$SCHEDULE" ]]; then
  jq --arg today "$(date +%Y-%m-%d)" '
    [.items[] | select(.next_due != null and .next_due <= $today)]
    | sort_by(.next_due)
    | map({id, title, cadence, last_checked, next_due})
  ' "$SCHEDULE"
else
  echo "no recurring schedule configured"
fi
```

`<project root>` is the literal path [`tracker-seam.md`](../../../reference/tracker-seam.md) "Project root" resolves, in its own Bash call before this snippet and each later one in this file.

For days-overdue computation, calculate `(today - next_due)` in days when presenting the table (parse the ISO dates and subtract).

1. **Cross-reference with open items.** For each due recurring item, check if one already exists
   (adapter: "List items", `--label <resolved recurring-maintenance label>`, with bodies, bare
   read; on local-markdown, `work-item-tracker.sh list-items --label <label>` lists the items
   without bodies, so read each one's body from its file, `<storage_dir>/<number>.md`). An item matches the row whose `id` its body's `<!-- recurring-schedule id=<id> -->` line
   names, exactly, never by title
   ([`reference/issue-conventions.md`](../../../reference/issue-conventions.md)
   "Recurring marker"). List an open labeled item with no marker under the orphaned entries as
   `unlinked: #<n>`, never matched to a row.

1. **Check for orphaned entries.** Only **due** entries can be orphaned. The recurring automation creates a tracker item only once an entry reaches `next_due <= today`, so a healthy future entry (`next_due > today`) legitimately has no open item and is not orphaned. Filter to due entries before flagging missing items:

```bash
SCHEDULE="<project root>/.github/recurring-schedule.json"
if [[ -f "$SCHEDULE" ]]; then
  jq -r --arg today "$(date +%Y-%m-%d)" \
    '.items[] | select(.next_due != null and .next_due <= $today) | .id' "$SCHEDULE"
fi
```

1. **Present:**

```markdown
## Recurring Items Due

| # | Item | Cadence | Last Checked | Days Overdue | Open Item |
|---|------|---------|-------------|--------------|-----------|
| 1 | Review dependency manifest | quarterly | 2026-03-23 | 15 | #52 |
| 2 | Review linter config | quarterly | 2026-03-23 | 15 | -- |

**Orphaned entries** (in schedule but no matching item):
- {id}: {title} -- create item or remove entry
- unlinked: #{number} -- add its recurring-schedule marker
```

If nothing is due: "All recurring items are current. Next due: **{item}** on **{date}**."

## Notes

- Cadence is a minimum interval, not a lock. On-demand rechecks are always allowed via `/work-items:track recheck`.
- The `triggers` field in each schedule item lists external events that warrant early recheck regardless of cadence.
- When the user mentions a trigger event (e.g., "a new major framework release shipped"), proactively suggest relevant rechecks even if they aren't technically due yet.

## Documentation freshness (optional)

After presenting due items, when the user asks for a doc audit or maintenance is the focus, hand off to the consuming repo's documentation-audit tooling if it provides one (e.g. a doc-drift subagent or skill scoped to the repo's docs and rules) and surface the summary alongside the due table. Degrade gracefully, skipping when no such tooling is present.
