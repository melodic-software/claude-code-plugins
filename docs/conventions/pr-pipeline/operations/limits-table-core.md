# Limits: table core

The optional `limits` block sets when the lanes restart work the usage limit stopped. Durations
are whole hours, at most 720; stop caps are at most 10 and `restarts-per-run` at most 50, so a
typo cannot let a forged limit stop restart a lane without bound. resolve-config emits every key
with its default.

| Key | Default | What it sets |
|---|---|---|
| `fallback-reset` | 5 | Hours after a limit stop that names no reset time (every `auth` stop) before the limit counts as reset. |
| `reset-clamp-min` | 1 | Fewest hours after a stop before a restart, whatever reset the stop names. |
| `reset-clamp-max` | 168 | Most hours after a stop before a restart, whatever reset the stop names. |
| `restarts-per-run` | 5 | Issues one work-unblock sweep restarts or re-fires. |
| `refire-queue-per-slot` | 2 | Kill-switch re-fires' queue target per issue-lane slot (`SLOTS`, the effective lane level `lane-level-value.mjs` reads): a sweep re-fires breaker-stranded issues, oldest first, only until the unfinished work-resolve-issue runs reach this times `SLOTS`, within `restarts-per-run`. At most 10. |
| `refire-budget-per-slot` | 1 | Budget-stop re-fires' queue target per issue-lane slot: a sweep re-fires issues whose run the start gate stopped on a low GITHUB_TOKEN budget, oldest run end first, only until the unfinished work-resolve-issue runs reach this times `SLOTS`, so each can start inside the 20-minute window after the reset. They also count toward `refire-queue-per-slot`'s room; other re-fires keep that target. At most 10. |
| `stale-queued-minutes` | 60 | Minutes after it was created past which a work-resolve-issue run still at status `queued` is left out of the unfinished runs `refire-queue-per-slot` counts: its first job never got a runner, so GitHub lost it and it never starts. The sweep logs how many it left out. A reopened fix issue's in-flight check also ignores such a run when it names no issue; one that names the issue still holds it. At most 1440. |
| `sweep-gap-minutes` | 15 | Minutes after a full work-unblock sweep (a run that uploaded `work-unblock-verdicts`) finished during which the sweep a finished work-resolve-issue run starts skips its work and requests no lane token. A scheduled sweep or an issue close never skips; a read that fails runs the sweep. 0 turns it off; at most 60. |
| `readmit-per-run` | 20 | Open issues at Work status `ready` one work-unblock sweep runs intake's admission rules on, oldest updated first; at most 100. Only an issue that reaches the rules counts: a hold or refuse label, an open blocker or sub-issue (outside its once-a-day check while no admission decided it), a `ready` neither a listed human nor the lanes App set, or a standing move off `agent-ready` leaves it out uncounted. |
| `parent-rescan-per-run` | 5 | Open issues whose every sub-issue is completed and whose number is the UTC hour modulo 24 that one work-unblock sweep reads to close a finished split parent, oldest updated first; at most 100. A parent whose last sub-issue closed outside the sweep window closes on its hour; one that stays open logs why. |
| `limit-stops-per-head` | 3 | Limit stops on one PR head after which pr-unblock stops dispatching it again; also the failed `resolve-conflicts` runs and the failed or `not-applicable` `fix-ci` runs across base moves one head gets, and the red or held `fix-docs` runs in the run listing that one PR gets. |
| `limit-stops-per-issue` | 3 | Limit and funding stops since a person last set `agent-ready` before work-unblock stops restarting the issue: it comments with `outcome=failed` (signal 9 reports it) and sets Work status `confirmed`. Also the most immediate re-fires `report-outcome` makes of runs that stopped on stale workflow files, since a person last set `agent-ready` or a run last reported; past it, work-unblock's sweep re-fires them. |
| `wip-cap` | 60 | The issue lane's WIP cap when the lane merge rate cannot be read ([WIP cap](wip-cap-thresholds.md)); at most 500. |
| `turn-cap-restarts` | 0 | Restarts after a run reaches its turn cap, since a listed human last set `agent-ready`, before report-outcome stops the issue on the `turn-cap-spent` route; at most 5, and 0 never restarts. |
