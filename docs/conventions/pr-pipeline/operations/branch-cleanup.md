# Branch cleanup

A branch lives as long as its issue is open and is deleted once the issue closes (owner decisions
W-7, 2026-10-21, and #8958). No dates are involved.
[`maintenance-delete-stale-branches.yml`](../../../../.github/workflows/maintenance-delete-stale-branches.yml)
runs daily and sorts every branch; its rules and tests are in
[`.github/scripts/branch-cleanup/`](../../../../.github/scripts/branch-cleanup/). It runs no model.

1. **Never touched.** The default branch, `release/*`, `dependabot/*` and `gh-readonly-queue/*`.
2. **Kept.** A protected branch or one a ruleset applies to; one with an open pull request; a lane
   branch (`work-resolve-issue/issue-<n>-...`) while issue `n` is open; any other branch while an
   issue its newest pull request's body links with `Closes`, `Fixes`, `Resolves` or `Refs` is
   open.
3. **Never deleted, reported.** A branch that never had a pull request (a lane branch excepted), a
   merged branch with commits ahead of the default branch after its tip moved, a closed-unmerged
   branch whose tip moved, and any branch a read failed on. The step summary lists them for a
   person.
4. **Deleted.** The newest pull request closed unmerged or merged at the branch tip, or merged
   with the tip moved and 0 commits ahead of the default branch, and every linked issue closed;
   or a lane branch with no pull request whose issue closed. A lane run's stop or resume marker
   on the issue does not keep the branch once the issue is closed.

While the issue is open, its next lane run deletes a stopped run's lane branch that has no pull
request in any state (owner decision on #7948,
[`pr-run-activity.md`](../pr-run-activity.md#issue-mode)); this daily rule is unchanged.

Two jobs run it. The select-stale-branches job, whose token writes nothing (`contents`, `issues` and
`pull-requests` read), sorts the branches, prints how many it will delete, and hands at most
`max-deletes-per-run` candidates, in listing order, to the delete job as the run's
`branch-cleanup-candidates-<run>-<attempt>` artifact. It leaves the delete job one call plus five
per planned delete from its call budget before evaluating, and stops evaluating once it has found
`max-deletes-per-run` deletable branches or spent the rest of the budget. Each run starts at a
different point in the listing, moved by the run number and wrapping around, so branches kept
early in the listing do not hide the later ones from every run.

The delete job alone holds `contents: write` (with `pull-requests` read) and reads no issue or pull
request text: it refuses a candidate list for another repository, over the cap, or with an entry
outside the rule's shape. Before each delete it re-reads the tip and the open pull requests from
and into the branch, skips it when the tip moved or one opened, and appends `{repo, branch, sha,
rule, issue, pr, deletedAt}` to the step summary and the run's
`branch-cleanup-ledger-<run>-<attempt>` artifact. The delete is one GraphQL `updateRefs` per
branch whose `beforeOid` is the listed tip and whose `afterOid` is all zeros, so GitHub checks the
tip and deletes in one step; a push that lands after the re-read makes GitHub refuse the delete,
the branch is reported as skipped, and a second ledger line `{repo, branch, sha, notDeletedAt,
reason}` records that it still stands. The ledger SHA of a branch with no such line restores the
deleted tip:
`git push origin <sha>:refs/heads/<branch>`. A scheduled run deletes; a manual run is a dry-run
unless `dry-run` is set to false, and a dry-run starts no delete job. The kill switch, checked by
each job, stops it.

| Key | Default | What it sets |
|---|---|---|
| `max-deletes-per-run` | 25 | Deletes per run at most; 0 to 100, and 0 deletes none. |
