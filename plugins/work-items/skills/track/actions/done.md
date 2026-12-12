# Action: `done`

Close a work item with a completion comment.

## Usage

```text
/work-items:track done <number or text match> [--summary "completion summary"] [--pr <number>] [--not-planned]
```

## Flags

- `--summary "text"` -- Completion summary (required -- will prompt if missing)
- `--pr <number>` -- Link the closing PR
- `--not-planned` -- Close as "not planned" instead of "completed" (items decided against, superseded, or a duplicate with no native duplicate close, see the "Duplicate close" note). Superseded and duplicate items never close as "completed"

## Workflow

1. **Resolve the item.** Every item read and write below targets the item's own repository (the qualified ID's `<owner>/<repo>`, else the current one). If a qualified ID (`<provider>:<owner>/<repo>#<n>`) or a number is given, use it directly. If text, search open items (adapter: "Search items").

1. **Check if recurring.** Read the item's body and labels (adapter: "View item"). When it carries the resolved `recurring-maintenance` label (`config.role_labels["recurring-maintenance"]` from the binding, default `recurring`) and its body has a `<!-- recurring-schedule id=<id> -->` line ([`reference/issue-conventions.md`](../../../reference/issue-conventions.md) "Recurring marker"), check that `<id>` against `.github/recurring-schedule.json`; the title plays no part. Skip gracefully when the repo has no recurring schedule:

```bash
SCHEDULE="<project root>/.github/recurring-schedule.json"
if [[ -f "$SCHEDULE" ]]; then
  jq --arg id "<id from the marker>" '[.items[] | select(.id == $id)] | length' "$SCHEDULE"
else
  echo 0  # no recurring schedule configured
fi
```

`<project root>` is the literal path [`tracker-seam.md`](../../../reference/tracker-seam.md) "Project root" resolves, in its own Bash call before this snippet.

If it's a recurring item, warn: "This is a recurring item. Did you mean `/work-items:track recheck` instead?" Proceed only if the user confirms.

1. **Build the closing comment:**

```markdown
**Done (YYYY-MM-DD):** {summary}

{if --pr: Fixed in #{pr_number}}
```

The summary is institutional memory someone reads later, so lead with what was decided or delivered: invoke `/writing:be-concise` via the Skill tool when the `writing` plugin is enabled; otherwise apply that discipline inline. Brevity never drops a decision, a number, or the linked PR.

1. **Close the item, unless an unmerged `--pr` will auto-close this item.** This item's link text comes from the bound adapter, never written by hand: `bash "${CLAUDE_PLUGIN_ROOT}/tools/work-item-tracker/work-item-tracker.sh" change-link <id> --repo <PR's owner>/<repo>` returns its `closes` line (`Closes #42` on GitHub, `null` where a merge closes nothing) and its `refs` line (`${CLAUDE_PLUGIN_ROOT}/tools/work-item-tracker/CONTRACT.md` "Change links"). On exit `6` (an adapter that predates `change-link`), use `Closes #<N>` and `Refs #<N>`, `<N>` being the number after `#` in the id. When `--pr` names an unmerged PR, run the keyword step below first and branch on what it leaves on the PR body:
   - **This item's `closes` line is present (or the keyword step just added it)** → do not close manually: post the completion summary as a plain comment (adapter: "Comment on item") and report "will auto-close when #{pr} merges".
   - **The PR body carries a deliberate opt-out for this item (its `refs` line, any other opt-out marker the adapter "PR closing-keyword mechanics" section lists such as GitHub's `Refs #<num>`, or `No related issue:`), or `closes` is `null`, so a merge will not close it** → do not claim auto-close. Post the completion comment and leave the item open, reporting that #{pr} will not close it. For an opt-out, which was intentional, ask the user if they actually want it closed; for a `null` `closes`, close it with this action once the PR merges. A closing line for a *different* item never counts as this item's auto-close.

   Closing now would mark the item done before the work has landed. A failed or abandoned PR would leave it wrongly closed. Before any direct close, run "Dependents on close" in [`reference/issue-conventions.md`](../../../reference/issue-conventions.md); a `completed` close is the delivered case. Close directly (adapter: "Close item", WRITE via the adapter's identity policy), passing the closing comment and `--reason completed` (or `not planned` for `--not-planned`), only when there is no `--pr` or the named PR has already merged.

   The seam claim is a lease (assignee + lease comment), not a label. Closing removes the item from the frontier, so no `status:*` label cleanup is part of this flow.

   After a direct close succeeds, dual-write the item's native lifecycle status through the seam (`"$TRACKER" set-native-status '<id>' --status Done` for `completed`, `"Not planned"` for `--not-planned`, or `"Duplicate"` for a duplicate close; exit `6` means native statuses are unavailable on the bound provider or repository and is ignored cleanly without failing `done`).

1. **Belt-and-suspenders: verify PR body keyword presence.** Primary path is `/source-control:pull-request create`'s pre-create linkage gate. This step fires when `/work-items:track done` is invoked without having gone through `/source-control:pull-request create` (rare, the manual close path). Only runs when `--pr` is provided and `closes` is not `null`.

   Apply the read-modify-write keyword check + prepend from the adapter "PR closing-keyword mechanics" section, keyed to this item: if the (unmerged) PR body carries neither a closing keyword for this item (its `closes` line, or any of the provider's other closing keywords the adapter section lists) nor an opt-out marker for it (its `refs` line, an opt-out marker that section lists, or `No related issue:`), prepend the `closes` line. A closing keyword targeting a *different* item does not count. If an opt-out marker for this item is present, leave the body alone (Step 4's opt-out branch handles it); if merged, the keyword can no longer auto-fire and Step 4's close is the only path.

1. **Check the decomposed parent.** When this run closed the item, its body has a `## Parent` section opening `Refs #<parent>` and the `<!-- work-items:born-triaged -->` marker, and that parent is open, run "Decomposed parent close" in [`reference/issue-conventions.md`](../../../reference/issue-conventions.md) for that parent, and report what it did.

1. **Confirm:** "Closed **#N**: {title}. Summary: {summary}". When the adapter's close reports the item was already closed, say "**#N** was already closed; summary added" instead. When the close fails after the summary was posted, say "**#N**: note posted, close failed" with the error, and retry only the close.

## Notes

- Always require a completion summary. Summaries are institutional memory of what was decided/learned.
- If no `--summary` provided, ask for one before closing.
- The `done` action closes with `completed` (default), or `not planned` when `--not-planned` is given, for items decided against, superseded, or no longer relevant. Superseded and duplicate items never close as `completed`.
- **Duplicate close.** Close a duplicate via the adapter's native duplicate mechanic when it has one (adapter: "Close item", GitHub's `--duplicate-of`: [`gh issue close` options](https://cli.github.com/manual/gh_issue_close#options)); otherwise fall back to appending a `## Duplicate of <ref>` body section, `#<M>` for a same-repo duplicate or the qualified `<owner>/<repo>#<M>` reference or issue URL for a cross-repo one, and closing with `--not-planned`, linking the original in a comment.
