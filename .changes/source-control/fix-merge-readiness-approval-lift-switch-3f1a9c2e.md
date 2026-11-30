---
bump: patch
---

### Changed

- `pull-request merge`'s readiness check no longer lets a trusted person's approval of the head lift a pr-verify FAIL unless the repository's `docs/conventions/pr-pipeline.yaml` sets `merge.verify-approval-lift: true`. While it is off, the refusal names the approval that would have lifted the FAIL.
