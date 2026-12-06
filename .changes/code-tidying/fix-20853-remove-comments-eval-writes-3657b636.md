---
bump: patch
---

### Fixed

- `/code-tidying:remove-comments` states `<memory_dir>` (default `.work/` under the repository root, not Claude Code's auto-memory directory), `<branch-slug>`, the UTC timestamp, and the findings table columns inline in `actions/remove.md` instead of delegating to `raw.githubusercontent.com` links, preventing auto-memory write denials and offline network fetch denials during eval runs (#20853).
