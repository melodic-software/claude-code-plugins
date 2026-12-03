# The lane sweep: actions

- **file**, a script with no model and `issues: write`, drops a finding whose slice is not its
  unit's, whose workflow is not its A or D unit's, or whose job is not among the failed jobs its A
  unit's data lists, or when any quote is not on its line in the run's main commit, then
  fingerprints it: a hash of the slice, workflow, job and the error signature with numbers, SHAs and
  times removed. A C or D unit, or an A unit whose runs list no failed job, leaves the job unbound:
  a D unit's green samples do not list every job that ran, and its workflow-level findings
  (duplicate runs, reruns) name none of them. The signature is free text in every slice, so
  binding does not stop a steered judge minting fresh fingerprints; they land only as entries in the one digest, at most 3
  per unit. A finding whose fingerprint matches an issue an earlier sweep filed and a person closed
  as not planned or duplicate is skipped, as is one whose `covered_by` names an open item; one
  matching such an issue still open is listed as  tracked there. The rest become the entries of one digest issue, `Review the open findings from the lane sweep`,
  found by its first line `<!-- lane-sweep-digest -->`; each entry opens with
  `<!-- lane-sweep-entry fp=<fingerprint>[ tracked=<issue>] -->`, and the last line,
  `<!-- lane-sweep:fp=<fingerprint> -->`, holds the fingerprint of the entry set and each entry's
  tracking issue. A sweep whose set differs replaces the body with the entries it found, so a fixed
  finding drops off, and adds a comment naming the new and dropped entries and any whose tracking
  issue opened or closed; an empty set closes the digest, and a later finding reopens it. An
  entry's details are not in the fingerprint, so they stay as the last rewrite left them. An
  earlier entry the sweep did not see carries over instead of dropping off only when it could be
  unread: its Where workflow is one whose window the collector read in part (`partial` in
  `collect-status.json`), a unit of its slice and workflow had findings that were not read (a
  failed judge leg, unparsable output), or it names no workflow. Every earlier entry carries when
  the collector stopped before writing every unit (`truncated`), its status or a unit file is
  missing or unreadable, or a findings file is unreadable. A digest closed as not planned or
  duplicate is muted.
  Each field is cut at 2,000 characters, and past 60,000 characters an entry keeps only its title
  and fingerprint. The digest is never labeled
  `needs-triage`; writes run 1 s apart and stop at 50 calls.

CI logs can carry text written to steer the judge, so every model-written field renders inside a
code fence and each title has links, mentions and references defused. Each rewrite takes
`agent-ready` off the digest, since a person vetted the earlier text; a person moves a finding
into its own issue before marking that issue `agent-ready`.

The file job writes with the job's own `GITHUB_TOKEN`, not a lanes App token, so the digest comes
from `github-actions[bot]` and starts no workflow, intake triage included. The kill switch stops
every job.

A fourth job, **triage-sweep**, runs alone every hour and with the daily run, with no model
([`triage-sweep.mjs`](../../../../.github/scripts/maintenance-audit-lane-runs/triage-sweep.mjs)). It
selects open issues, not pull requests, over an hour old, written by a human on the trusted-actors
list or by the lanes App, that have no intake comment, no born-triaged marker and no triage, status,
priority or work-class label. An issue whose Work status is unset or `needs-triage` is untriaged
whether or not intake ran, so an issue whose intake run failed is still selected; one the sweep
already filed a hand-off issue for, found by one search of those issues, is skipped unread. Issues from
`github-actions[bot]`, the lane sweep's own included, are left out. For each it re-dispatches `intake-triage.yml`, at most 5 a pass, and records the runs in
one comment on the issue; after 2 runs that reached intake leave it untriaged it sets the original's
Work status to `needs-triage` and rewrites that comment to name the runs. A run whose `intake-triage` job the kill
switch or another gate skipped, or that was cancelled before it, does not count, read from the run's
jobs; 6 dispatches hand the issue off whatever reached intake. It holds the job's own `GITHUB_TOKEN`
(`actions: write`, `contents: read`, `issues: write`), never a lanes App token, and stops at 120
REST calls.
