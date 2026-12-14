---
bump: patch
---

### Fixed

- **`pull-request create`: the issue reads behind `Closes`, `Refs` and `## Remaining` name the pull
  request's repository.** The body carries item text only when readers of the pull request can open the
  item, open sub-issues in other repositories become one line, the `## Remaining` bullets get the same scrub
  as the acceptance criteria, and sub-issue titles and hidden markup are handled as data.
- **`pull-request create`:** the action table states where the plan is and how its acceptance criteria are
  carried into the body, in the terms `create.md` §2.4.1 uses.
