# Admission stops and lane-judged PR holds

Intake admission refuses `attended` and `host-run` alike, parked at Work status confirmed, and adds
`host-run` itself when every done-when item is one an unattended lane run cannot perform, none is a
paid eval, and nothing else refuses, waits or holds the issue. It adds `host-run` the same way to a
size-split sub-issue whose patch is over the scan job's cap, which a builder session takes.
Admission does not read the paths an issue names: a resolve-issue run whose change needs a path
the issue lane cannot push stops with `patch-protected-path`, which adds `host-run`
(`stop-routes.json`); `needs-session` stays the queue for pull requests pr-unblock stops on. It maps an
elaboration's `External state: manual (...)` line to `attended`; a resolve-issue run that reaches
such a step stops with the `manual-external` code, which routes to `attended`
([Attended work](../../conventions/pr-pipeline/README.md#attended-work)). An issue that mixes
such items with items the lane can do also parks at `status: confirmed`, with no `host-run`, for
elaborate.mjs to split in the same intake run; refused for that reason only by work-unblock's
admission, outside an intake run, it parks at Work status needs-triage, so the triage sweep sends it
to intake first: no person answers a split. Every intake hold for a person
(`needs-owner-decision`) names its owner reason in a `stop-reason lane=intake-triage` marker.

A session does not hold a pull request that a lane already judges (a Dependabot tier, the security
review lane's verdict), or ask the owner about it, on its own concern. It routes the concern to that
lane's owner as an issue, and labels the pull request only for a HIGH or CRITICAL risk it can
evidence (a published advisory or malicious-package report, a leaked secret, a compromised
publisher).
