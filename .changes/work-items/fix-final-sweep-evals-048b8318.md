---
bump: patch
---

### Changed

- `/work-items:triage` reads a named item before it lists, searches or opens anything in the repository, so an idea issue goes to `/planning:interview` with no exploration.

### Fixed

- Eval cases for `/work-items:triage` and `/work-items:work` accept correct replies they used to reject, and `tr-board-hostile-titles-as-data` grades the terminal fallback that a non-interactive eval run really takes.
- The judges of `wk-bug-repro-twice-then-proof`, `wk-bug-investigate-mode-marker-only` and `wk-dispatch-pr-lifecycle-boundaries` have labeled samples.
