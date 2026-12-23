---
bump: patch
---

### Changed

- `/planning:interview` under `ask_when: stop-list`: when nothing is left to ask, the Decided list is also the confirmation's Decided part, so each line keeps its fact and source and prints once.
- `/planning:plan review` puts the line that names the Brief's Problem near the top of a plan it re-presents after a divergence.

### Fixed

- Seven eval cases no longer reject correct replies or contradict themselves: `st-plan-2`, `st-plan-4`, `plan-review-replans-major-deviation`, `plan-pasted-approve-lock-not-approval`, `unilateral-decision-not-folded`, `interview-stop-list-decides` and `interview-lightning-confirmation-full`.
