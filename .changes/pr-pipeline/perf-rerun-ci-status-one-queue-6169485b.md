---
bump: patch
---

### Changed

- After a PR Verify verdict or `verify-status` marker, `pr-dispatch-feedback.yml`'s `post-verify-notes` re-runs ci-status as its last steps, after its label changes, running the same `rerun-ci-status.sh`, so the re-run no longer waits for a second runner. The job holds `actions: write` for the re-run and a 25-minute limit. `rerun-ci-status` keeps the review and approval triggers and no longer needs `post-verify-notes`, whose `verdict-pr` and `verdict-head` outputs are gone.
