---
bump: patch
---

### Changed

- Raised merge-queue watchdog defaults and live thresholds (`release-pr-max-age-hours: 16`, `unconsumed-fragment-max-age-hours: 28`) to align with the 2x/day (`41 6,18 * * *` UTC) plugin release train.
