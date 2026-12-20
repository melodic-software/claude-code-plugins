---
bump: patch
---

### Changed

- Split over-page reference spokes in `inventory` (`reference/extraction.md` -> `reference/extraction.md` + `reference/extraction-verification.md`), `plugins` (`context/sync.md` -> `context/sync.md` + `context/sync-update-sweep.md` + `context/sync-install-and-report.md`), and `audit-performance` (`reference/known-performance-issues.md` -> `reference/known-performance-issues.md` + `reference/windows-token-leak.md`) so every procedural spoke fits in a single Read page (`<= 45,000 B`), preserving all rules verbatim and updating cross-references.
