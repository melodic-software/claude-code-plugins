---
bump: patch
---

### Fixed

- Observer: the cache-miss finding's rule names `observer_cache_miss_tokens` after its text, so the host's secret redactor no longer reads `observer_cache_miss_tokens: a ...` as a key and value and writes `[REDACTED] turn rewrites` into the band and the running-retro ledger.
