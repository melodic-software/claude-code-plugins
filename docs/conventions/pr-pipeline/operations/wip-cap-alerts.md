# WIP cap: alerts

Neither intake nor the sweep sets a new `agent-ready` on an issue whose work a merged pull request
may already have done: one in this repository whose body names the issue on a `Refs:` line
(`Refs: #<n>`, a list of issues holding it, or either with a parenthesized note), merged after the issue's
newest decision comment (a listed human's `**Decision recorded.**`) or lanes-App elaboration
comment, or since it opened when it has neither. The issue is parked at Work status `confirmed` and
gets the admission comment naming the pull requests.
An agent checks the work: it closes the issue when the pull request finished it, or posts a
`**Decision recorded.**` comment saying what is left, which intake-reenter sends back through
intake with the cutoff past that pull request. Each pass reads its issues in one GraphQL call (at
most 50 issues a call); a read that fails admits as though no such pull request merged. The lane
sweep's daily triage-sweep job lists the issues parked this way in one digest issue, so a session
finds them.

work-unblock's `label-unblocked` job runs one at a time across the repository (one `concurrency:`
group with one waiting run, which a newer run replaces), so a burst of closes or finished issue runs,
or a close run beside a scheduled sweep, cannot each admit the full room. The next sweep does a
replaced run's work: it reads the whole state, and its closed-issue window repeats a close run's. An `agent-ready` set moments before may still be missing from
the Work status listing, so a run right after another may read the room as one admission too wide.

Intake's own admission (apply-verdict) runs once per issue, so runs for different issues can read
the same room at once. Under a room it first claims a place with a fresh `deferred`, then
sets `agent-ready` only while fewer issues than the room count ahead of it. Those are the open
issues the Work status listing shows at `agent-ready` or `deferred`, each
placed by its newest `deferred` write (else its first `agent-ready` write) since 10 minutes
before the status read; a tie, or an issue whose add its events do not show yet, counts as ahead.
Otherwise, or when that read fails, the issue stays deferred for work-unblock's sweep. An issue
counted both there and in check-wip-cap's queued count only makes the check stricter: it defers
to the sweep, never stalls. The 10 minutes start well before the status read, since a run that
claimed before the read may set `agent-ready` after it.

The queued cap paces only work-unblock's and intake admission's new `agent-ready` writes. Every
other writer is exempt by design (owner decision 2026-10-22, #8966), and the issues it labels still
count as queued work:

| Writer | Paced |
|---|---|
| work-unblock adding `agent-ready` to an unblocked or deferred issue | Yes |
| Intake admission (apply-verdict) adding `agent-ready` to a newly triaged issue | Yes |
| work-unblock's restarts, re-fires and relabels (remove and re-add on an admitted issue) | No: they re-run work already admitted |
| A person adding the label by hand | No |
| A person-run skill: `/work-items:triage`, `/work-items:decompose`, `/work-items:attend-queue`, `/work-items:track` | No: a person's account, their call |
| `post-merge-file-demotion-issues.yml` red-main fix issues | No: it files them unlabeled and reopens one on a repeat failure keeping the `agent-ready` a person gave it, which work-unblock relabels; guardrail work |

The check publishes its status as one flat JSON object: the step output `wip`, the step summary
and the log line `check-wip-cap: <json>`. `capped` is `true` only while runs pause or hold;
`admission-open` is `false` only while new admissions pause. A job that reads only `capped`
(pick-slot) passes `reads: pause`: the check then makes just the
open listing and the merged count, and leaves the admission fields null with `admission_basis`
`not-read` (`search-incomplete` or `config-unreadable` when either applies).
