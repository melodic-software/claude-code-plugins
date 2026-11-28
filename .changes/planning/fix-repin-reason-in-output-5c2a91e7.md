---
bump: patch
---

### Fixed

- `tests/repin.sh` and `scripts/repin-digests.sh` no longer write the justification into `interview-defenses.test.sh` as a comment above each re-pinned call, which the comment lint rejects. They print it as a `why:` line after the `<label>: <old> -> <new>` lines, for the commit message.
