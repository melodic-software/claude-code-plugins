---
bump: patch
---

### Changed

- The bundled `scripts/context-zone.sh` copy no longer rescales the percentage edges by a snapshot's `bands.auto_compact_window`: context-usage now measures `used_percentage` against the auto-compact window itself.
