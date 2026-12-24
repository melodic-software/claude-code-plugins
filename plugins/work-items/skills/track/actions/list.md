# Action: `list`

List work items with optional filtering.

## Usage

```text
/work-items:track list [--category <name>] [--label <name>] [--state <open|closed|all>] [--assignee <login>] [--limit <n>] [--search <query>] [--parent <id>]
```

## Flags

- `--category <name>` -- Filter by category label (adds `category:<name>`; for the consuming repo's `category:` values, see [`${CLAUDE_PLUGIN_ROOT}/reference/label-taxonomy.md`](${CLAUDE_PLUGIN_ROOT}/reference/label-taxonomy.md))
- `--label <name>` -- Filter by any label (repeatable, AND logic)
- `--state <s>` -- `open` (default), `closed`, `all`
- `--assignee <login>` -- Filter by assignee (`@me` for self)
- `--limit <n>` -- Max results (default: 30; the per-request maximum: [`gh issue list` options](https://cli.github.com/manual/gh_issue_list#options))
- `--search <query>` -- Free search using the bound provider's search syntax
- `--parent <id>` -- List one container's direct children, any state unless `--state` narrows it (seam `list-sub-items`); the other filters do not combine with it

## Workflow

1. List items filtered by the parsed flags (adapter: "List items", bare read; category/label/state/assignee/limit map to the adapter's filter args; `--search` uses the adapter's "Search items" path). The adapter returns normalized item objects, except GitHub's bare read, whose rows carry no type or `native_status`: there, to fill the Type and Status columns, also read `"$TRACKER" list-items --state <state>` and match its items by the number that ends their `id`. With `--parent`, run `"$TRACKER" list-sub-items '<id>' --state <state>` instead (the dispatcher resolved as in [start.md](start.md); `--state` defaults to `all` here); exit `6` means the provider cannot enumerate children: say so.

1. Parse the result and present as a condensed table (include a `Status` column when any returned item carries a non-null `native_status`, showing `--` for items where `native_status` is `null`):

```markdown
| # | Item | Type | Status | Labels | Assignee | Updated |
|---|------|------|--------|--------|----------|---------|
| 1 | #42 Fix <thing> | Bug | In progress | area: <your-area> | @user | 2d ago |
| 2 | #38 Review <config> | Task | Backlog | area: <your-area> | -- | 5d ago |
```

The `#` column is a sequential index for this listing. When the user references an item by `#`, match it to the item in the most recent listing.

## Search syntax

Provider search qualifiers (label/exclude/assignee/sort/date) are linked from, and the pass-through behavior of `--search` is documented in, the bound adapter's operations reference. GitHub: `${CLAUDE_PLUGIN_ROOT}/tools/work-item-tracker/adapters/github/README.md` "Search items".
