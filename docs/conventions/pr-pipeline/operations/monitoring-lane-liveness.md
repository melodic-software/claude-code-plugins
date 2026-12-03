# The monitoring lane: liveness

Every run's job summary lists every signal's state (clear, on with how long, on and record-only, the
incident it holds, muted, or not read) and, per current finding, the key, the owning area and the evidence inside a text
fence as inert lines. That summary is the status record. No run comments on a state change.

An incident issue has a plain title set per signal in `issues.mjs` `FILING`, Issue Type `Bug`, Work
status `needs-triage` and a Priority by signal severity (critical for `main-red` and `lane-variables`; high for what blocks
the pipeline), set at filing; Size, Complexity and Uncertainty are left to triage. Its first body line is
`<!-- factory-monitor key=incident:<signal> fp=<state> -->`; the body names the signal and, per
finding, the key, the owning area, and the summary and the evidence each inside a text fence. The
state fingerprint covers the findings' keys only, so new evidence for the same key writes nothing and
a body an admission read stays as it was; no finding is the clear state.

`monitor.incidents.<signal>` in `pr-pipeline.yaml` sets, per signal, `open-hours` (how long the signal
stays on, in unbroken hourly runs, before an incident opens; 0 opens at once, as `main-red` does) and
`close-hours` (how long it stays clear before its open incident closes). A clear run restarts the open
timer and an on run restarts the close timer, so a signal that flaps inside its thresholds opens no
issue and writes nothing. The timers are carried in the `monitor-signals-jobs` artifact; a carry that
is missing or over 6 hours old restarts them, which delays an incident and never opens one early. The
newest incident for a signal decides: open with the same keys, nothing is written; open with new keys,
the body is rewritten; past `close-hours` clear, it is closed as completed; closed as not planned or
duplicate, the signal is muted, and reopening that issue ends the mute; closed otherwise, a later
episode past its open threshold files a new incident, except that a person's close holds while the
keys are the same and no finding is newer than the close.

A run that could not read one of a signal's sources leaves that signal's timers and open incident as
they are, so a partly read signal neither clears nor loses findings (signal 13's partly-read gap files and keeps its incident on what it read, and only stops it clearing); a source the lane does not map,
or thresholds it cannot read, leaves every signal as it is. Each rewrite moves the issue's Work status from `agent-ready` to `needs-triage`, since a person vetted the earlier text. Issues of every age are read, page by page until a
short page; a run that spends its call
budget there stops before writing. An open issue with an earlier marker (`key=family:<signal>` or a
per-key form) is retired: closed as not planned with a comment pointing at the job summary, its
history left in place. It
writes 1 s apart and stops at 250 REST calls. A source it
cannot read is listed in the step summary and the other signals still run. Failed runs are read 100
to a page, up to 5 pages, until 12 lane runs are kept, so fork and pull-request runs dropped after
the read cannot hide one; 5 full pages that keep fewer are a gap for signal 3. Signal 11 reuses the `pr-merge` run list the budget read makes, lists the report artifacts once, and downloads reports newest first until one is readable: 2 calls while the check reads, at most 5 while it does not. Signal 12 shares one read with signals 5 and 8: the summary artifact list, then a run read per artifact and a download per trusted summary, newest first, until one listed: 3 calls while the listing reads, at most 17 through a hold. Signals 5 and 8 read the sweep that listed; no such sweep in the newest 8 summaries, or one over 70 minutes old for any reason, leaves them no sweep and is a gap for those two, and signals 3 and 12 still read the held sweeps.

It holds the job's own `GITHUB_TOKEN` (`actions`, `checks`, `contents` and `pull-requests` read,
`issues: write`), never a lanes App token, so its issues come from `github-actions[bot]` and start no
workflow. The kill switch stops it. The lanes App reading in signal 2 is what pr-merge's token sees
at the start and end of each run, not the broker's own quota record, which this token cannot read.
