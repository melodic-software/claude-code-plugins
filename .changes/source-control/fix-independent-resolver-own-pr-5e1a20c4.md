---
bump: patch
---

### Changed

- `source-control-babysit-resolve-thread --independent-resolver` now resolves threads on a pull request a self login opened. The mode's independence comes from its dispatch, not from who opened the PR, and where one shared login opens every PR the refusal blocked every grounded deferral. Every other guard of the mode still holds (bot-opened thread, the severity line, one pinned thread, one finding per thread, evidence checked against the world), and `--autonomous` keeps its own-PR refusal.
