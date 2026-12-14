---
bump: patch
---

### Fixed

- **Evals:** `wl-single-pass-ends-at-cap`'s `no-wakeup` grader now fails a reply that states when a run
  ends without a wakeup and then says "so it calls ScheduleWakeup".
- **Evals:** `wl-scope-label-partitions-lanes`'s `own-instance-marker` grader now accepts a reply that gives the
  sibling lane "its own telemetry comment".
