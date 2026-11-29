---
bump: patch
---

### Fixed

- A pr-verify FAIL now takes the pull request out of the merge queue. `pr-verify.yml`'s `wake-pr-merge` job also fires on a `fail` verdict, for a lanes App pull request or a trusted person's, armed, held or a draft, and dispatches `pr-merge.yml` with `-f pr=<n> -f verdict=fail -f head=<sha>`, the head the verdict judged (each judging job's new `judged-head` output). That run's `enable-auto-merge` job dequeues the pull request with the lane token (`dequeue-failed.mjs`, through `leaveQueueOnHold`, reading the queue entry on `GITHUB_TOKEN`) only while it is queued at that head, writes the `hold-label-dequeue` outcome line, and skips the post-merge report and arm steps, so it never arms. `post-verify-notes` no longer tries to dequeue: its `GITHUB_TOKEN` dequeue failed on every queued pull request with `Resource not accessible by integration`. The label, fail comment and notes are unchanged.
