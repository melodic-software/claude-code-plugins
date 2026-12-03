# The work-unblock sweep: sweep cadence

`work-unblock.yml` sweeps on its schedule every 15 minutes, at minutes 13, 28, 43 and 58, from
`main` only; its `publish-lane-level` job runs only after the minute-28 sweep, so it still decides
once an hour. A sweep applies the close path's rules to every issue a listed human or a merge (a
merged pull request or a commit) closed in the last three hours, so one missed run loses nothing.
An issue a bot closes (the lanes App, or a PR merge a bot ran) starts no close run, since the broker
would refuse that mint; the sweep covers it. Two other events start the same sweep:

- **A finished issue lane run.** Each `work-resolve-issue` run that finishes, unless it ran no job,
  starts it at once through `workflow_run`, so a freed slot admits the next deferred issue then,
  unless a full sweep finished under `limits.sweep-gap-minutes` ago. That run executes `main`'s
  code only, for a same-repository run, and reads no artifact of the triggering run; it reads only
  the `work-unblock-verdicts` artifact of `main`'s own last successful sweep (`verdict-carry.mjs`,
  `sweepRun`).

- **A hand start.** A `workflow_dispatch` runs exactly as the schedule's sweep: after an outage
  ends it re-fires the runs the upstream-status stop skipped without waiting for the next scheduled
  sweep. It mints only where the token broker lists `workflow_dispatch` among `work-unblock.yml`'s
  events, and then only for a listed human.

After an outage or a kill switch, the next of these sweeps is the probe: nothing re-arms it.

Basis for the two sweep limits, measured 2026-11-24 from the sweeps' annotations and logs.
`limits.sweep-gap-minutes` (5) skips a sweep a finished issue run starts within that many minutes
of a full sweep. It guards the lanes App's 5,250 calls an hour, but a full sweep now spends at most
109 of them (55 sweeps in six hours), where the 800 it once spent (2026-11-10, run 42898100951)
set the old value of 15. Against the 15-minute schedule, 15 skipped 12 of 21 such sweeps, so a
freed slot waited for the next scheduled one; 5 still skips the sweeps of runs that finish just
after a full sweep. Re-derive it when a full sweep's `lanes-app=` annotation passes 250 calls: the
busiest hour measured held 21 sweeps, which at 250 each reach the App's limit. `limits.restarts-per-run` (10) never deferred a restart in 69 full sweeps over 32 hours
spanning both schedules, so it stays: lower leaves slots idle between sweeps, far higher lets
queued runs go stale on a lane workflow change.

Each sweep also does the following, with at most `limits.restarts-per-run` restarts, re-fires and
relabels a run in all:

- **Restarts** an issue the usage limit stopped: once the limit has reset, the lanes App removes
  clears Work status and sets it to `agent-ready` again. After `limits.limit-stops-per-issue` limit
  or funding stops since a person set `agent-ready`, it stops restarting the issue and sets its Work
  status to `confirmed`.

- **Re-fires** the same way an issue whose `work-resolve-issue` run did no work and left no report:
  a crash; a rerun the token broker refused as `workflow-modified` (a rerun keeps its first event's
  workflow files); a run that waited in its slot past a lane workflow change and stopped at
  `Stop on stale workflow files` (its own report-outcome re-fires it at once, until its mint is
  refused or `limits.limit-stops-per-issue` re-fires; then the sweep does); or a run cancelled after
  `check-admission` and before `resolve-issue` started (`pick-slot`'s timeout). A run a newer
  `agent-ready` run replaced is not re-fired. It re-fires once per issue per version of the lane's
  two workflow files on `main`, recorded in a comment, and after that on a backoff (its cause's
  `limits.stranded-backoff-hours`, doubling each time, at most 24), recorded in one comment it
  edits; it never adds `needs-human` for it. An open pull request of a listed human's for the issue
  counts as work running on it.

- **Relabels** a red-main fix issue `post-merge-file-demotion-issues.yml` reopened on a repeat
  failure: that reopen keeps `agent-ready` but, made with the workflow's `GITHUB_TOKEN`, starts no
  run. Matched by the issue's `<!-- post-merge-fix check=... -->` first line and the workflow's
  recurrence comment, the App clears Work status and sets `agent-ready` again once per such comment, unless the
  issue is held, has an open lane PR or a lane run in flight.

- **Hands back** an `agent-ready` issue whose lanes App PR merged with `Refs:` or was closed
  unmerged: after a comment, the App sets its Work status to `needs-triage`, so the hourly triage sweep sends it back to intake triage. A `Refs:` PR merging or closing
  unmerged also lifts a `needs-human` refs-hold already on the issue for it; report-outcome does not
  set that hold, so only an existing one is lifted.
