---
bump: major
---

### Removed

- **Breaking:** the `doc_max_lines` setting of `comment-policy.yaml`, which limited how many lines a doc comment may hold. No source supported a number, and `doc_scope` still decides which doc comments stay. `/code-tidying:remove-comments` no longer shortens doc comments. Migration: delete the key from `comment-policy.yaml` and `comment-policy.org.yaml`.
