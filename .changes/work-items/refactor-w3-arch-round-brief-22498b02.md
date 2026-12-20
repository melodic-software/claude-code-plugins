---
bump: patch
---

### Changed

- Extract a table-driven section-source registry and `resolve_source` helper in `plugins/work-items/skills/morning-brief/scripts/lib/section-source.sh`, replacing per-section `NEEDS_LIVE_*` flags and duplicated fixture/GraphQL/REST fallback and validation blocks across `morning-brief.sh`.
