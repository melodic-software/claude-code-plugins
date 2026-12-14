---
bump: patch
---

### Fixed

- `scripts/path-inside.sh` follows a dangling symbolic link one hop at a time with plain `readlink` instead of GNU-only `realpath -m`, so on BSD and macOS a missing path under a dangling link that points inside the checkout reads `missing`, not `outside`.
- `scripts/path-inside.sh` resolves `..` on disk (`cd -P`), and a `..` left after a missing directory reads `outside`, so a dangling link whose target climbs out through `..` is no longer reported `missing`.
- `audit --phase classify` states that a `lines N` count mismatch refuses every entry as `path check count mismatch`, ahead of the per-line reason.
