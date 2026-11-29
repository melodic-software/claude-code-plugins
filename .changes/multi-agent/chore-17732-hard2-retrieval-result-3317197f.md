---
bump: patch
---

### Changed

- The retrieval role's basis in `reference/defaults.yaml` records the harder `rt-hard2-*` eval
  result: Sonnet 5.5 and Opus 5.5 at medium effort again passed every run, so these cases also sit
  at their ceiling and cannot tell the models apart. The result is inconclusive, and `sonnet` stays
  the default as the status quo.
