---
bump: patch
---

### Fixed

- `run-validity.py` no longer fails `session started` for a read-only refusal on a workspace path the shell sandbox write-protects by design, such as `.claude/agents` when a `git clean` tries to remove it; a read-only path outside that list still fails the run.
