---
bump: patch
---

### Fixed

- hand an interview's weighed decision to `/architecture:adr` before the confirmation

  The `## ADR outcomes` check ran only once the Brief existed, after the
  user confirmed, so an engineering interview could reach its restatement
  without the Decision record step and lock a weighed design choice with no
  ADR. `check-open-questions.sh --procedure --engineering` now runs that check
  at Step 3, and the interview's pre-confirmation procedure check passes it.
