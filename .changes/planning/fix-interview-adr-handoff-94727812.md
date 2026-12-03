---
bump: patch
---

### Fixed

- `/planning:interview` now runs the round's Decision record step when it records a reply, the
  last round included, so a resolved system decision reaches `/architecture:adr` (or is recorded
  as an ADR candidate under `domain_docs: off`) before the confirmation instead of being skipped.
  The procedure check's missing-ADR-outcome message points at that step instead of inviting a
  hand-written verdict.
- The `interview-brief-keeps-adr-verdicts` eval accepts the skill's own `declined` verdict beside
  `no ADR`.
