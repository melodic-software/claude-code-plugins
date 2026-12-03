# Models: limits and fallbacks

The field is the issue's state. Writers set it through `write-status.mjs` (`statusWriter`), and a
write that does not land fails the run. `read-status.mjs` decides an issue from its counted field
value: queue-state labels drop out, hold labels still hold on top, and `agent-ready` stays with
its label; an issue with no counted value keeps its labels. A failed field read throws, so a
caller treats the issue as unreadable, never as unheld. Status history merges the REST label
events with the field's changes; a bot's field events before `field-events-since` never count,
and a person's always do. Intake re-entry takes a listed human's release of a hold that exists
only on the field.

Intake splits an issue admission parks as Size Large into native sub-issues before any run
(owner Q93; `.github/scripts/intake-triage/elaborate.mjs`). The model returns either `parts`, groups
of the issue's trusted task-list line numbers, or, when each line repeats over named targets,
`groups` of target names it copies verbatim from those lines (a target-subset split). A
target-subset sub-issue holds every trusted line and one last `Scope:` line naming its targets,
under a header that says so; it counts as its parent's text only when every target is verbatim
text of a trusted parent line. `size-split` in `.github/actions/resolve-config/admission-rules.json`
holds `on-decline` (`subset` allows the target-subset split, `park` does not) and `max-parts`. An
issue with fewer than 2 trusted task-list lines gets the thin elaboration first and splits on its
lines at the next triage. A split that cannot be made leaves the issue parked at Work status `ready`
with no hold label, and the lanes App posts one comment naming the reason, once per reason and
body version (marker `<!-- intake-triage size-split-decline reason=<code> -->`): `not-human`
(a listed human did not file it), `few-lines` (fewer than 2 trusted lines even with the
elaboration), `no-split`, `bad-split`, `bad-subset` (no valid split by line or by target),
`no-type` (an Issue Type admission does not take), or `unbuilt` (a part of a line split checks a
plugin that the default branch lacks and that no line of that part, or of a part the order puts
before it, creates). A line names a plugin as a `plugins/<name>` path, a backticked name next to
the word plugin, or a bare kebab-case word before the word plugin or leading the line when the
issue writes that word in backticks somewhere, so `third-party plugin` names none. A line creates what
it names when it uses a creating verb (`elaborate.mjs` `CREATES`: create, add, new, move, rename and
the like), and checks it otherwise. Elaborate select records which named plugins the default branch
lacks, and apply checks the parts against that list. Each sub-issue carries the issue's `host-run`
and `attended` labels, and a retry adds them to a part it reuses.

work-unblock closes a split parent as completed only when every sub-issue closed with
`state_reason` `completed` by a listed human or a merge and the parent's done-when is covered
(`size-split.mjs` `splitLeftOpen`); that same rule decides whether the lanes App's close counts as done
for what the parent blocks. It checks the rule when a sub-issue closes, and on each sweep for
up to `limits.parent-rescan-per-run` open parents whose sub-issues all show completed and whose
number is the UTC hour modulo 24, so a parent whose last sub-issue closed outside the sweep window
still closes. A sub-issue closed as not planned, as a duplicate or with no reason
leaves the parent open. A split record covers the done-when when its parts number every item and
match the filed sub-issues; a split by hand when its body has a task list whose open items each
cite a sub-issue. An open task item in a listed human's comment on the parent stays the parent's
work, unless a split record took it because the comment was last written before the record. A
parent left open goes through admission's rules like any issue, and a Size Large one is refused
with `SIZE_SPLIT_DONE`, except a finished parent: every sub-issue closed as completed by a close
`subIssueLeftOpen` accepts (`admit.mjs` `finishedParent`). Admission takes that one at any Size
for one issue-lane run that checks the parent's own done-when and closes it `verified-done` or
parks it `verify-unmet` (`.github/scripts/work-resolve-issue/stop-routes.json`), and work-unblock
sends one already parked on `SIZE_SPLIT_DONE` back to intake once its sub-issues finish
(`label-unblocked.mjs` `reenterFinished`).
