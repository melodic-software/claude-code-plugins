---
bump: major
---

### Changed

- **Breaking:** the shipped keep list no longer keeps a one-line pointer to one of the repository's own decision records (`# See docs/adr/0042`). A decision record is inside the codebase, so `necessary` deletes the pointer. The comment lint reports an added one, and `comment_lint: block` stops the change. Migration: delete the pointer. To keep such pointers, name them in a keep list of your own (`comment_keep_list`) and in a `comment_lint_allow` pattern.

### Removed

- **Breaking:** the `comment_adr_dir` setting of `comment-policy.yaml`. Only the comment lint read it, to check that a named record exists. Migration: run `/code-tidying:setup apply`, which removes the key from `docs/conventions/comment-policy.yaml`. In an organization file or another convention home, delete the key by hand; nothing replaces it.
