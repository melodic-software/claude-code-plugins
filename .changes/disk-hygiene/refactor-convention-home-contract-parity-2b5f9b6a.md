---
bump: patch
---

### Fixed

- Align `policy_cascade.convention_home` with the shared convention-home
  contract: prefer `automation.json#conventions.home` ahead of `AGENTS.md` and
  `CLAUDE.md`, ignore pure `@AGENTS.md` shims, verify non-symlink target
  directories, and fail closed on malformed or declined regions instead of
  falling back to `docs/conventions`.
