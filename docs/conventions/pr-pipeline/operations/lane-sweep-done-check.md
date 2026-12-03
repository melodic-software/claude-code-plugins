# The lane sweep: done-check digest

On the daily run, the same job's
[`done-check.mjs`](../../../../.github/scripts/maintenance-audit-lane-runs/done-check.mjs) lists the
open issues at Work status confirmed that a merged `Refs:` pull request parked for a done-check
(the admission rule below), in one digest issue from `github-actions[bot]` whose first line is
`<!-- intake-done-check-digest -->`. It creates the digest when the list first fills, rewrites its
body when the list changes, closes it as completed when the list is empty and reopens it when the
list fills again; closing it as not planned mutes it. It closes no listed issue and writes no Work
status. A read that fails fails the step and writes nothing.
