# Scope budget reference

How tidy applies the PR scope budget. The target, the hard cap, and what counts toward them belong to the shared PR scope budget convention, shipped with this plugin as [`<plugin-root>/reference/pr-scope-budget.md`](../../../reference/pr-scope-budget.md); read the numbers there. This file holds what the convention leaves to each adopter: tidy's overflow priority order and its deferred-items template.

If a focus area consistently overflows the cap, the focus area scope is too coarse. Split the focus area, don't raise the cap.

---

## 1. Overflow protocol

When the hunt phase produces more candidates than fit in the budget:

1. **Sort candidates by priority.** Default priority order, highest first:
   - Tidyings that resolve a build warning, lint warning, or analyzer hit
   - Tidyings that fix a stale cross-reference (P-2) or dead link (P-1), with high reader-experience impact
   - Tidyings that improve reading order (Beck 5, P-4) in files reviewers visit often
   - Tidyings that delete dead code (Beck 2) or redundant comments (Beck 15)
   - Other Beck/Fowler/prose tidyings, all roughly equal priority

2. **Take the top-priority subset that fits.** Greedy selection: take the highest-priority candidate; if adding it would exceed the cap, skip and try the next; stop when the cap is reached or no remaining candidate fits.

3. **Defer the rest.** Keep every unselected candidate, a trivial micro-tidying included, as a deferred item with the fields of the template below: nothing the budget cuts is dropped unlisted. Do not file work items by default in any mode. Only when the user explicitly asks to file, invoke `/work-items:track add` (if enabled) via the Skill tool; otherwise `gh issue create`, one item per deferred candidate with the template's title and body, at the point SKILL.md's "Deferred items contract" names (once Phase H has opened the PR the item links to; under `in-place` or a stop before Phase H, before the report prints, linking the branch).

4. **List the deferred items** under a `## Deferred items` section, in Phase H's follow-up PR comment when `source-control` is enabled, otherwise directly in the PR body (under `in-place`, the printed report). Each entry carries the template's Proposed work fields (tidying, files with LOC delta, estimated scope, focus area) and why it was deferred, plus its issue number when the user asked to file it (in the PR body's case, the numbers go in the `## Deferred items filed` comment SKILL.md's contract names, since filing follows `gh pr create`). This makes the PR's review obvious-by-default: "here's what I did, here's what I parked for next time."

### Greedy vs. optimal selection

Bin-packing-optimal selection is not worth the complexity. Greedy by priority captures nearly all of the value, and reviewers do not notice whether the PR contained the mathematically optimal subset.

---

## 2. Deferred-items message template

The Phase H report lists each deferral with this template's Proposed work fields. When the user asks to file a deferral, use this body shape and the labels below so the filed items are findable and pre-filled for the next tidy run.

### Title

Read the house style (`<plugin-root>/reference/issue-house-style.md`) before filing by `gh issue create` and hold the title to it; `/work-items:track add` does this itself. The title describes the tidying without specifying its full implementation.

### Body format (use as-is, fill in the angle-bracket placeholders)

The sections follow the `task` type of the org issue-body contract, which `/work-items:track add`
reads from its plugin's `reference/issue-body-contract.json`: Context, Proposed work and Acceptance
criteria are its required fields, so the item passes intake's body check.

```markdown
## Context

Deferred from tidy run on `<branch-name>` (anchor: `<anchor-sha>`). The hunt found this candidate but did not include it: <reason deferred, e.g. the PR scope budget's hard cap was reached, or the change is behavioral>.

## Proposed work

- Tidying: <one of the named tidyings from reference/tidyings.md, e.g., "Beck 5: Reading Order">
- Files: `<path/to/file1.ext>` (<estimated LOC delta>), `<path/to/file2.ext>` (<estimated LOC delta>)
- Estimated scope: ~<N> LOC across <M> files; should fit the scope budget's target as a future tidy run.
- Focus area: `<area-name>`

## Acceptance criteria

- [ ] Tidying applied per `reference/tidyings.md` definition
- [ ] Build + tests + lint pass for the affected ecosystem
- [ ] Squash-merge title follows the repository's commit convention

## Notes

<any context the next agent / reviewer needs that wasn't obvious from "what" alone>
```

### Labels (when supported by the issue tracker)

- `type:refactor` / `type:docs` / `type:chore` / `type:test` (matches the focus area's commit type)
- `area:<area-name>`
- `tidy-deferred` (umbrella label so all tidy-deferred issues are findable)

### Frequency

No upper bound on deferred items per run. If a single run defers >10 items, that's worth noting to the user. The focus area may be scope-creep'd or the watch-for list may be too aggressive.

---

## How to apply the budget during a run

1. **Phase D (Hunt + prioritize + scope-budget enforce)**: after building the prioritized findings table, sum the LOC deltas. Apply the greedy selection.
2. **Phase E (Implement)**: periodically check actual LOC delta against the running estimate (`git diff --stat origin/<default-branch>...HEAD`; under `in-place`, `git diff --cached --stat`, since the tidyings are staged on a branch that may carry unrelated commits). The default form measures the full branch diff, all commits since the branch point, not just uncommitted changes relative to HEAD. If actual exceeds estimated by >25%, stop the current tidying mid-flight and re-budget.
3. **Phase H (Ship)**: the `## Deferred items` section (follow-up comment, or PR body when `source-control` isn't enabled) comes directly from this protocol's deferred list.

If the budget numbers themselves need to change, that is a change to the shared convention, not a tidy. See the SELF-UPDATE EXTRA HARD list in `reference/exclusions.md`.
