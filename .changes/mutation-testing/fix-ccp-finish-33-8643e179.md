---
bump: patch
---

### Changed

- `suppression-lint.sh` exits 2 on a `suppressions:` value it cannot grade, such as an inline mapping, accepts a trailing comment on that line, and reads stdin once, so a repeated `-` is graded again instead of refused and no temporary copy is left behind.
