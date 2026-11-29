---
bump: patch
---

### Changed

- pr-verify's `report-status` job runs only for a verdict or a `native-baseline` or `already-judged` resolver reason, the cases its script posts for. Every other skip (such as `not-a-passing-run`, `draft` or `no-single-pr`) now skips the job without a runner instead of starting one to post nothing.
