---
bump: patch
---

### Changed

- enable-auto-merge disarms an armed pull request whose newest lanes App pin names another head or was edited only with `merge.pin-hold: true`; absent or false, it logs the moved pin and still judges the arm's hold labels and verdict.
- With `merge.diff-check.path-holds` false, enable-auto-merge no longer arms nothing when the hold paths do not read; it logs that they did not read.
- New `merge.escalation-freeze-on-comment` and `merge.escalation-trusted-push` switches, read through merge-holds.mjs `HOLD_SWITCHES` and off when absent. True restores the old holds: a comment, review or label after the lanes App's needs-human label keeps it through enable-auto-merge's approval lift and clear-escalations; and clear-escalations counts a moved head for a `workflow-staged`, CI-fix or `feedback-not-landed` escalation only when every push came from a listed human. Off, a push by our own bots counts too, and a push by any account off the trusted-actor list still keeps the escalation. Off, each script logs the hold it skipped.
- New `merge.lane-source-hold` switch, on when absent and set true here: a trusted person's pull request that changes a lane source pr-review-main reviews stays unarmed for a person. Only an explicit false arms it, logging the lane sources.
- enable-auto-merge logs a skipped pin hold only when nothing else disarms the pull request. With `merge.pin-hold` off, a moved armed trusted pull request is judged again as a fresh head, disarmed on any hold or when the run cannot finish that judgment, and pinned at its new head when it holds nothing.
