---
bump: patch
---

### Changed

- The documented default for phase verification now matches what `implement-dispatch` does.
- `implement-dispatch` names the recipe its parallel workers share once, and records a skipped step in the run summary, not in a worker's brief.

### Removed

- `/implementation:implement` no longer carries a separate gotchas file; its rules were already in the steps it described.
