---
bump: patch
---

### Changed

- The `retrieval` role's model basis in `reference/defaults.yaml` records the hard-retrieval measurement: Sonnet 5.5 and Opus 5.5 at medium effort both passed all three `rt-hard-*` cases on every run, so the default stays `sonnet` and a new recheck trigger fires if Sonnet starts failing those cases.
