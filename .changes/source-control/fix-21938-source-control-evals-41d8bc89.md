---
bump: patch
---

### Fixed

- **`pull-request`: the `create` row says again that the body is written with the Write tool and carries the plan Brief's acceptance criteria when the branch implements a plan.** The always-loaded row had lost that clause, and four of five eval runs then opened the PR with no `## Acceptance criteria` section and no Write call.
