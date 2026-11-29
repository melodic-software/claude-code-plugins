---
bump: patch
---

### Changed

- The retrieval role's basis in `reference/defaults.yaml` records the hard-retrieval eval result:
  Sonnet 5.5 and Opus 5.5 at medium effort both passed every run of the three `rt-hard-*` cases,
  so the default stays `sonnet`.
