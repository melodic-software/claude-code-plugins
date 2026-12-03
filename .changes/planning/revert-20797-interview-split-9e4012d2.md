---
bump: patch
---

### Changed

- `/planning:interview` returns to its single-file layout again: the re-landed split's post-merge evals lost on two cases (the skill called `/architecture:adr` with ADR handoff off, and the shipped-plugin quality-bar recommendation dropped), which the eval loss rule counts as a revert. The split comes back with those fixes, measured before merge.
