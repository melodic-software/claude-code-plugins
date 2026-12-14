---
bump: patch
---

### Fixed

- **Evals:** two `pull-request create` graders now read a requested draft's body as the skill writes it.
  `verification-ends-left-out` allows the `Draft:` line and then the attribution line after `Left out:`, and
  `remaining-omits-delivered` stops at the `Draft:` line.
