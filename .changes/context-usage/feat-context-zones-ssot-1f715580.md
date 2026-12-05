---
bump: minor
---

### Changed

- The snapshot is `schema_version` 2 and adds `valid_until` (`captured_at` plus the staleness seconds), so readers carry no staleness number, and `context_window.auto_compact_threshold`, `auto_compact_source` and `basis_source` (`auto_compact`, `full_window` or `fallback`). The status tool and `/context-usage` report the same fields.
- `bands.light_max_tokens` and `bands.moderate_max_tokens` are now the effective token edges: the lesser of the class row and the percent of the auto-compact window, held one token under the auto-compaction threshold. A 400000-token auto-compact window on a 1000000-token model no longer publishes an unreachable moderate edge; switching back restores the class row. Clamping to the threshold shows one toast. Approach lines use the same edges.
- Every shipped zone default lives in `hooks/zone-defaults.ts`; `zones.json` still overrides it key by key. `scripts/zone-defaults-ssot.test.sh` fails if a default is copied into the zone code or its readers.
