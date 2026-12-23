---
bump: minor
---

### Changed

- The shipped keep list no longer keeps a one-line pointer to one of the repository's own decision records (`# See docs/adr/0042`). A decision record is inside the codebase, so `necessary` deletes the pointer, and the comment lint reports an added one. `explanatory` still keeps it.

### Removed

- The `comment_adr_dir` setting of `comment-policy.yaml`. Only the comment lint read it, to check that a named record exists. `/code-tidying:setup check` reports a leftover key and `apply` removes it.
