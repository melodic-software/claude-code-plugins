---
bump: patch
---

### Fixed

- **`pull-request create`: the issue reads behind `Closes`, `Refs` and `## Remaining` name the pull
  request's repository.** The body carries item text only when readers of the pull request can open the
  item, open sub-issues in other repositories become one line, the `## Remaining` bullets get the same scrub
  as the acceptance criteria, and sub-issue titles and hidden markup are handled as data.
