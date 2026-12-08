---
bump: patch
---

### Fixed

- `discovery:research-sweep` runs its `docs-fetcher` agents on the retrieval role's fan-out variant (`sonnet` at `medium` when no roles are passed) instead of the worker role's, and the result's `roles` names the `fetch` variant.
