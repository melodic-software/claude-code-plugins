# Refine before review

A PR's path, in order: build, refine, review, fix, verify, merge, each a stage above.

`pr-refine.yml` runs the Refine passes. Its `select-passes` job lists the PR's changed files and picks each
activity with `stage: refine` whose `applies-when` `paths` match a changed file that no
`paths-ignore` glob matches, so a changelog fragment alone (`.changes/**`) starts no `fix-docs`.
Adding a pass is an activity entry with `stage: refine`, its globs, an `order` and a `group`, and
its jobs in `pr-refine.yml`. The plan also outputs `batches`: in `order`, a pass joins the batch
before it when it is not `serial`, shares that batch's `group`, and matched none of the batch's
files; otherwise it starts a new batch. No job reads `batches` yet, so every planned pass starts at
once; a second pass's first job must also wait on the batch before it. A PR that matches no pass ends the run
at the plan, every later job skipped and no model turn. The plan reads the lane's slots as the
runner's config reader expands them, so a disabled slot or a slot's own `applies-when` counts, and
a pass taking `changed-paths` needs a file left after instruction surfaces and owned paths are
dropped. A changed-files list the plan cannot read holds: no pass runs and `fix-docs-head-held`
logs a `PR head hold` notice; a plan that fails logs `refine-failed` for `pass=plan`. Each job has
a `timeout-minutes`, its own or its reusable workflow's input.

## Signals

| Signal | Means |
|---|---|
| A push to a branch | Work in progress. |
| A non-draft PR | The author is done. |
| A `refine-pass` notice per pass in `pr-refine`'s `record-passes` job: `pass=<name> files=<n> outcome=<pushed\|none\|superseded\|failed> seconds=<n>` | What each pass did, and how long since the plan started. A failed pass also logs a `refine-failed` warning, which [signal 13](../operations/monitoring-lane-collection.md) counts as a `pr-refine` hold. |
| Refine's push | A new head to review. The hosted review lanes do not wait for Refine: each reviews every ready head as it lands. Refine's push carries the lanes App token (`pr-run-activity-write.yml`), so it fires a `pull_request` `synchronize` run, which reviews only the files changed since the lane's last completed review. |
