# WIP cap: thresholds

The optional `wip` block sizes the issue lane's work in progress from the lane merge rate. The WIP
cap check (`.github/actions/check-wip-cap`) runs before work-resolve-issue takes a slot, and
work-unblock runs it before a re-fire and before adding `agent-ready`. It reads, one request at a
time and none once `x-ratelimit-remaining` reaches 0, the lanes App's open pull requests, those
merged in the window, those opened in it, and the open `agent-ready` issues that carry no hold
label (`needs-human`, `needs-owner-decision`, `needs-reporter-info`).

| Key | Default | What it sets |
|---|---|---|
| `target-lead-time-hours` | 2 | Target open-to-merge hours. The WIP cap is merged lane PRs per hour times this, rounded up, at least `min-cap`. |
| `min-cap` | 1 | Floor under the computed WIP cap, so a day with few merges cannot shrink the cap until the lane stalls. This repository's value is in `docs/conventions/pr-pipeline.yaml` `wip`. |
| `merge-rate-window-hours` | 24 | Rolling window for the merged and opened counts. |
| `opened-to-merged-ratio` | 0.8 | Lane PRs opened in the window may be at most this share of those merged in it. Not `limits.admission-factor`, which sizes the queued cap. |
| `held-cap` | 60 | Held lane PRs at or above which the held buffer raises a warning alert (does not pause admission). This repository sets 10. |
| `held-alarm-hours` | 24 | Age past which a held lane PR raises the alarm. |
| `pause-from` | empty | UTC date or date-time from which runs pause over the WIP cap, and new admissions over the queued cap; empty never pauses, so intake admission has no queued cap. This repository sets 2026-10-22. |

A held lane PR carries `needs-human` or `do-not-merge` in any case. Held PRs never count against the WIP cap; countable PRs are the open
lane PRs that are not held. Over the WIP cap (countable at or above it), over the held cap, over
the admission share, at or over the queued cap, or with a held PR past the alarm age, the check
writes a warning annotation. Over the WIP cap on or after `pause-from` it pauses runs: work-resolve-issue
starts no run, work-unblock re-fires none, and the log and step summary carry one line
`admission paused: reason=wip countable=<n> wip_cap=<n> held=<n> held_cap=<n>`
(a `::notice` annotation titled `admission paused`). When the open listing or
the base config cannot be read, or a search answers `incomplete_results: true`, the pause is
unknown and the run holds ([outage posture](../lanes/outage-posture.md) elements 2 and 3):
`capped` is `true`, `pause_basis` is `unknown`, and the log and step summary carry one line
`WIP cap hold: <what could not be read>, ...` (a `::notice` annotation titled `WIP cap hold`).
pick-slot starts resolve-issue only on `capped` `false`, so a check that fails or sets nothing
holds too, with the same notice from pick-slot's `Hold on an unknown WIP cap` step. The job ends
green, and work-unblock's sweep re-fires the issue as a WIP cap skip, whose run reads again. No
stored state decides the pause. Without a merged count the cap is `limits.wip-cap`, a configured
default, so that failure holds nothing. A held PR's age runs from when it opened.
