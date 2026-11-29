---
bump: patch
---

### Fixed

- `rate-guard.mjs` `classify` is the one reader of whether a GitHub answer is a rate-limit refusal. The new `limitWaitMs` turns its verdict into a wait (Retry-After exactly, the time to `x-ratelimit-reset`, or the fallback), and `classify`'s `secondaryOn429` option reads a 429 whose window is not spent as a secondary limit. `retry-fetch.mjs` (apply-patch, pr-unblock, work-resolve-issue) drops its own 403/429 rules, `SECONDARY_WAIT_MS` and secondary-limit regex for `limitWaitMs`, so it now waits the minute on an abuse-detection 403 and, when Retry-After and a spent window disagree, waits for the later reset rather than resending into the spent window. `reconcile.mjs` and `enable-auto-merge.mjs` read the refusal from `classify` in place of their inline header tests.
