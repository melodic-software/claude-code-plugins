---
bump: patch
---

### Fixed

- Surface `/implementation:implement`'s `read-verification.sh` resolution and
  `verification: skipped (<level>)` reporting contract directly in `SKILL.md`
  Step 5 (and repeat it in the completion reply alongside `phase-boundary.md`),
  fixing single-phase runs under `verification: light` or `off` that skipped
  reading `context/phase-boundary.md` and omitted the skip token.
