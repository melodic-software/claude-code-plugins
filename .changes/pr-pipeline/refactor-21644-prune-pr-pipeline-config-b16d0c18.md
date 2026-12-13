---
bump: patch
---

### Removed

- Pruned dead activity, lane, model profile/route, limit, WIP, test-scope, post-merge, attended, branch-cleanup, monitor, and unused `merge.*`/`loop.*`/`review-threads.*` keys from `docs/conventions/pr-pipeline.yaml` and `pr-pipeline.schema.json` (including nine `script:` paths pointing at retired `.github/scripts/{apply-patch,work-resolve-issue,work-unblock,intake-triage,work-prototype-issue}/` files, and the `verify-pr` `high` vs live `medium` drift), while keeping every live reader key (`activities.resolve-issue.applies-when.labels-absent`, `models.issue-dimensions`, `models.issue-status`, `loop.{review-rounds,findings-after-first-review}`, `red-main`, `adoption`, `review-threads.reviewer-ids`, and live `merge.*`) and the schema definitions tested by `log-api-budget` and `compute-max-in-flight`.
