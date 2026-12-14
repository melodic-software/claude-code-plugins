---
bump: patch
---

### Fixed

- `scripts/path-inside.sh` follows a dangling symbolic link one hop at a time with plain `readlink` instead of GNU-only `realpath -m`, so on BSD and macOS a missing path under a dangling link that points inside the checkout reads `missing`, not `outside`; a link loop reads `outside`.
- `audit --phase classify` states that a `lines N` count mismatch refuses every entry as `path check count mismatch`, ahead of the per-line reason.
