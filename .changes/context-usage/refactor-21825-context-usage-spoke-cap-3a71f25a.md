---
bump: patch
---

### Changed

- Split `reference/reader-contract.md` along its H2 boundary into `reference/reader-contract.md` (reader interface, snapshot shape, capability detection, occupancy/combination rule, module behavior, evidence-degraded marker) and companion `reference/reader-contract-semantics.md` (compaction semantics, prompt cache, `zones.json` tuning, session-id discovery, idle/no-writer sessions, invariants, and consumers) so both files stay under the single-Read-page spoke cap, and updated internal and caller links.
