---
bump: patch
---

### Fixed

- Collapse sharded `Lint Shell (<partition>)` / `lint-shell (<partition>)` job names in `babysit_postmerge_ctx_checks.py` and `babysit_postmerge_models.py` (`check_key`) so post-merge regression comparisons stay invariant across shard shifts and pre-sharding baselines. (#24277)
