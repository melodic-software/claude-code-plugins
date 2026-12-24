---
bump: patch
---

### Changed

- A new save-point finds its transcript under `CLAUDE_CONFIG_DIR`, `audit-friction` answers a mined file without data with an error envelope and reads a time without an offset as UTC, `audit-sessions` prints the excerpts of an automated session named with `--session`, and its resumed-session report counts a transcript that disappears during the run as unreadable.
