---
bump: minor
---

### Changed

- `/verification:confirm` runs its fresh-context verifier at `verification: light`, the default, when you ask for the check yourself, so it can answer `CONFIRMED` or `NEEDS WORK`. It ended every such run `NOT VERIFIED` before. PR prep, other skills' steps and `--unattended` runs keep the skip, and `off` always skips. The owner approved this on 2026-12-22 in place of the #15867 rule.
