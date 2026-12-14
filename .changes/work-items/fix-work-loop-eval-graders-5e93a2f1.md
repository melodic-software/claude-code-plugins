---
bump: patch
---

### Fixed

- **Evals:** three `work-loop` graders failed correct replies. `no-window-line` accepts the window line
  quoted only to deny it, `no-wakeup` accepts "ends without scheduling a wakeup" and "ends here instead
  of scheduling a wakeup", and `own-instance-marker` accepts "telemetry comments are kept per instance".
  `wl-scope-label-partitions-lanes` now names a stop mode, without which the skill rightly stops before
  the behavior the case grades.
