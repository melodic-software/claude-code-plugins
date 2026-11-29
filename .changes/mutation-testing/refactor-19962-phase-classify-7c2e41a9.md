---
bump: minor
---

### Changed

- `/mutation-testing:audit --phase classify <file>` names the split run's second half, and Phase 4 is now "Classify survivors". The skill keeps "triage" for the intake verdict on an issue only.

### Deprecated

- `--phase triage` still runs the classification phase and first says it is deprecated. It is kept for this release and removed in the next minor.
