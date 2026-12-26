---
bump: patch
---

### Removed

- Remove unused `babysit_merge_skip.py` helper and stale `merge.skip-unchanged` pipeline configuration, along with retired hold-policy floor keys and dead `RESOLVED_CONFIG` API-limit overrides.

### Changed

- Update merge-hold messages to direct contributors to re-enable auto-merge rather than referencing the removed `enable-auto-merge` job.
