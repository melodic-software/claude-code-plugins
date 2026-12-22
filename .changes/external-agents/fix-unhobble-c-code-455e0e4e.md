---
bump: patch
---

### Added

- Every delegated prompt now ends with the run's time limit and deadline, and asks for a partial report before it. The run was always stopped at `timeout_seconds`, but the delegated agent was never told.
