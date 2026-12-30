---
bump: major
---

### Removed

- **Breaking:** the `doc_max_lines` setting of `comment-policy.yaml`, which limited how many lines a doc comment may hold. No source supported a number, and `doc_scope` still decides which doc comments stay. `/code-tidying:remove-comments` no longer shortens doc comments. Migration: run `/code-tidying:setup apply`, which removes the key from `docs/conventions/comment-policy.yaml`. In an organization file or another convention home, delete the key by hand, and `docMaxLines` under `conventions.commentPolicy` in the root `automation.json` too; nothing replaces it.
