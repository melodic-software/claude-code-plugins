# WIP cap: admission

Queued work is the open `agent-ready` issues no open lane PR names, plus the held lane PRs. A lane
PR names its issue on its first body line (`Closes #<n>` or `Refs: #<n>`, as report-outcome writes
it), or else by its head branch `work-resolve-issue/issue-<n>-<run>-<attempt>`: the search answer
carries no head ref, so each open lane PR whose first line names no issue (a person edited it) costs
one pull request read, and one that fails leaves the PR unmatched. A dimension-skipped issue
whose report-skip failed keeps `agent-ready` with no run; work-unblock's sweep re-fires that failed
run like any other, and the fresh run's report-skip hands the issue back. The queued cap is
`max(limits.admission-factor × lane merges per hour, limits.admission-min-per-hour) ×
merge-rate-window-hours`, with the floor alone when the merged count cannot be read. At or over it,
on or after `pause-from`, new admissions pause: the step output `admission-open` is `false`, and
the log and step summary carry one line
`admission paused: reason=queued queued=<issues> held=<held PRs> cap=<cap>` (a `::notice`
annotation titled `admission paused`). Under it, `admission_room` is how many more issues may be
admitted now. The queued cap gates only new `agent-ready` writes, never a run: a queued issue
leaves the count only by running, so pausing runs on it would hold the count shut. A queued read
that fails leaves `admission-open` `true` (`admission_basis: fail-open`) and changes no run pause;
intake admission and work-unblock read that basis as no room and admit nothing. A
search that answers `incomplete_results: true` (a degraded search can answer a false empty) is
unknown, not failed: admissions pause whether or not `pause-from` is set or reached
(`admission_basis` and `admission_reason` `search-incomplete`), with a `check-wip-cap` warning,
and work-unblock's deferral log names that reason. A base config the check cannot read (a failed
resolve-config import, as after a failed `npm ci` of its dependencies) leaves the caps unknown, so
admissions pause the same way (`admission_basis` and `admission_reason` `config-unreadable`), with
a `check-wip-cap` warning; the run holds, as on any failed read the pause depends on. The queued cap itself still
pauses only on or after `pause-from`, and no run pause changes.
The queued issues come from the `Work status` field listing (open issues whose field holds
`agent-ready`, oldest first), not the search index, whose results carry no recency guarantee. A
listing that fails leaves the queued count unread (`admission_basis: fail-open`).

work-unblock is the one lane that sets a new issue's Work status to `agent-ready`. Past the room it
sets a ready issue to `deferred` instead, and each sweep revisits the open `deferred` issues oldest
first, before the issues closed in its window. Only an issue whose newest `deferred` was set by the
lanes App or a listed human (by id) is revisited; any other is left as is with a warning
annotation, since re-admitting it records the App's `agent-ready`. Of those, one still ready moves
to `agent-ready` within the room, a held one stays deferred, and any other leaves `deferred`. After
the closed issues, the sweep runs intake's admission rules on the open issues at `ready` (no hold or
refuse label, no open blocker or sub-issue), at
most `limits.readmit-per-run` of them, oldest updated first. One with an open blocker or sub-issue
goes to the rules too, once a day on the sweep whose UTC hour is its number modulo 24, while no
lanes App admission comment is newer than its newest `ready`. Either way the sweep writes as intake does, with one
exception: a refusal whose only reason is done-when items an unattended lane run cannot perform
beside items it can (no trusted `host-run`, no paid eval) parks at Work status needs-triage, not
confirmed, since elaborate.mjs splits those items off only inside an intake run. Before that write it
posts a hand-back comment opening with `<!-- work-unblock unparked triage -->`, once per body
version, so the triage sweep starts a new dispatch cycle and sends the issue to intake, whose
admission parks it at confirmed for the split. A person's `deferred` mark refused that way
parks the same. A born-triaged issue whose filer has not yet set the Size or Uncertainty the rules refuse it for, and
nothing else, waits with no write and uses none of that cap; a person's mark on such an issue instead
comments why it is not admitted yet and sets Work status back to `ready`, so the sweep admits it once the
fields land. If the fields never land, the triage sweep sends it to intake. Restarts, re-fires and relabels re-run issues already admitted and are never
paced. This queued cap replaces the admission window (`limits.admission-window-hours`) and owner
decisions Q2, Q17 and Q22 of the 2026-10-21 lane-flow interview.
