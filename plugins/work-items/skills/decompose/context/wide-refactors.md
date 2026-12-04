# decompose: wide refactors, expand, migrate, contract

Some changes are mechanical but reach so many call sites that one item would break every consumer
at the same moment: moving every logging call onto a new structured-logging API, renaming a
configuration key that dozens of packages read, or replacing a message envelope. No vertical slice
fits them. Publish this item set instead, which keeps the default branch green after each merge:

| Item | Lands | Blocked by |
|---|---|---|
| Expand | The replacement, added next to the current form; every consumer still works | nothing |
| Migrate, one item per consumer batch | That batch's call sites on the new form; merges green alone | Expand |
| Contract | The old form removed, once no call site uses it | every migrate batch |

When a shared integration point (a stored schema, a protocol other services speak) forces expand
and contract into one coordinated release window, write that into both item bodies.

**Fallback: one integration branch.** Use it only when migrate batches cannot each merge green into
the default branch, because a shared runtime, a coupled deploy, or a dual write that cannot be
isolated ties them together. The item set and its order stay as in the table, with two changes:
every batch targets one shared **integration branch** instead of the default branch, and one more
item, **integrate-and-verify**, comes last, blocked by every batch. CI has to pass at that item;
nothing earlier promises green. Batches that can each merge green never take this fallback.

`/work-items:work` provisions every item's worktree from the default branch and opens its PR
against the default branch, so items on the integration branch cannot run on that path. They need
a separate workflow on the shared branch: the operator works it directly, or `/work-items:ship run`
runs them onto it. Do not change `/work-items:work` to target the integration branch.
