# Red main: detection

When a full `pr-require-checks` run on `main` (scheduled or dispatched) fails, the
`report-red-main` job of
[`post-merge-file-demotion-issues.yml`](../../../../.github/workflows/post-merge-file-demotion-issues.yml) applies
this rule after the file-demotion-issue job has filed its post-merge record. It runs no model; its scripts and
tests are in
[`.github/scripts/post-merge-demotion-alert/`](../../../../.github/scripts/post-merge-demotion-alert/).

The full run pr-merge starts after each merge uses `GITHUB_TOKEN`, so its completion raises no
`workflow_run` event. When that run ends red, pr-merge's `dispatch-post-merge-runs` job sends its run id
to the alert workflow through `workflow_dispatch` on its next scheduled run while the lane is
live (kill switch and report-only off), up to 30 minutes later. A dispatch `pr-require-checks.yml`'s main-dispatch concurrency group replaced before it
started (cancelled, no job) is no signal: it is never sent, and neither the alert nor the
post-merge check reads it as red. The alert accepts the id only from
`github-actions[bot]` or a listed human (`trusted-actors.json` on `main`), never the lanes App,
and only for attempt 1 of a red `pr-require-checks.yml` run on this repository's `main` that
`github-actions[bot]` dispatched. Red is any conclusion `babysit_postmerge.py` counts as failed:
`failure`, `timed_out`, `cancelled`, `startup_failure` or `action_required`, so a run cancelled
on a time-budget overrun files its record and fix issues too; only a `failure` reaches this
report (rule 1). A red run gets its one re-run from pr-merge's `dispatch-post-merge-runs` job when it
is inside a lane merge's attribution window, or was created within `confirm-wait-minutes` plus
50 minutes (90 by default) and demotes by the affected-set rule; any other red run gets none. Both jobs
wait for a re-run for up to `confirm-wait-minutes`, so the record, its fix issues and this report
follow the merge instead of the next scheduled run. A dispatched red, whether its re-run failed or
never finished within that wait, files nothing once a newer `pr-require-checks` run on this
repository's `main` has succeeded: `main` already recovered, and the alert logs so and files no
record, fix issue or report. A failed lookup files as before. The dispatch also names the run's
head SHA, which the alert checks against the run, so a dispatch and a `workflow_run` event of the
same run share one concurrency group by signal and SHA. Records, fix issues and report comments
dedupe as they do for any run: records by signal and SHA or by failing run, fix issues by check,
and reports by run and attempt.
