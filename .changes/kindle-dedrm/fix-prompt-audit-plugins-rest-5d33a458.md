---
bump: patch
---

### Fixed

- **`check-drift.sh` reports an unreachable host as `[UNREACH]`.** `http_status` printed `000000` when a host could not be reached (curl's own `000` plus the fallback's), so no `000)` arm matched: the installer and zip probes printed `[STALE] ... (unexpected)`, and the tutorial probe printed "article moved again" with advice to update `reference/sources.md`. The 0.7.14 entry's claim that the doubled form never mattered was wrong for those arms. It now prints `000` whether curl cannot reach the host or is absent, and `check-drift.test.sh` covers a reachable host and an unreachable one.
