---
bump: patch
---

### Fixed

- **`check-drift.sh` reports an unreachable host as `[UNREACH]`.** `http_status` printed `000000` when a host could not be reached (curl's own `000` plus the fallback's), so no `000)` arm matched: the installer and zip probes printed `[STALE] ... (unexpected)`, and the tutorial probe printed "article moved again" with advice to update `reference/sources.md`. The 0.7.14 entry's claim that the doubled form never mattered was wrong for those arms. It now prints `000` whether curl cannot reach the host or is absent, and `check-drift.test.sh` covers a reachable host and an unreachable one.
- **`manage` references and the drift report say the techy-notes tutorial was removed, not paywalled.** `reference/sources.md` stated both that the successor article returned HTTP 200 behind a subscription and that it returned 404; the 404 probe is current. The Primary tutorial notes, the Kindle_Key_Finder rows, `reference/troubleshooting.md` and the `check-drift.sh` messages no longer send a subscriber to read an article that no longer exists, and the pointer to an MSIX-successor note that no reference file holds is gone.
