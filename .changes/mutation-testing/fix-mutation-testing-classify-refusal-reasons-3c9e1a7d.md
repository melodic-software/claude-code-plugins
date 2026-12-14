---
bump: patch
---

### Security

- `audit --phase classify` also refuses a survivor whose `path` names no regular file in the checkout (the root, a `.`-only path, a directory), and names every refusal with its reason: `path names no file in the checkout`, `path check count mismatch`, or `path outside the checkout`.
- `scripts/path-inside.sh` keeps a trailing newline in a resolved path instead of dropping it, and reports a missing path that would sit outside the checkout (under a symbolic link pointing out, dangling or not) as `outside`, not `missing`.
