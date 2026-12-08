---
bump: patch
---

### Fixed

- The pull-request merge reference no longer sends the merge session to the retired `pr-rate-merge-risk.yml` workflow for an unarmed pull request's rating.
- The review discipline says what the readiness gate counts: totals, only severity-marked findings, and severity words in your own replies outside a classification row.
