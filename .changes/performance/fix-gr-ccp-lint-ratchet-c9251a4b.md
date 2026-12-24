---
bump: minor
---

### Added

- `ratchet.py check --base-ref <ref>` compares the ceilings file with the merge base. It fails on a raised or new ceiling, a changed command, field or ceiling shape, a removed counter, and `break_glass` switched on, unless the file's new `reasons` object gives a reason that the merge base does not have. A renamed file keeps its ceiling when the old path gives it up, and a new counter needs no reason.

### Changed

- When a count is above its ceiling, `ratchet.py check` also prints by how much, the command that prints the counts, how to fix it, and what is not a fix.
