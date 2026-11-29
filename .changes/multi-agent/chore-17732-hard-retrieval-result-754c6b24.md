---
bump: patch
---

### Changed

- The retrieval role's basis in `reference/defaults.yaml` records the hard-retrieval eval result:
  Sonnet 5.5 and Opus 5.5 at medium effort both passed every run of the three `rt-hard-*` cases,
  so the cases sit at their ceiling and cannot tell the models apart. The result is inconclusive,
  and `sonnet` stays the default as the status quo.
