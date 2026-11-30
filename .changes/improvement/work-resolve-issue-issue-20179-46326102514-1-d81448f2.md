---
bump: patch
---

### Changed

- `scripts/org-standards.sh` resolves a checkout's physical path once per run and checks each index row against it without forking `realpath`, unless the row's path passes through a symbolic link. It also skips the per-row `awk` escape for plain ASCII text, so `guidance --cached` and `index --cached` no longer run `realpath` or `awk` for each row. A row that is, or passes through, a link out of its checkout is still dropped.
