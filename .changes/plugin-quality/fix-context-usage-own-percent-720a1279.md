---
bump: patch
---

### Changed

- The bundled `scripts/context-zone.sh` copy no longer rescales the percentage edges by a snapshot's `bands.auto_compact_window`: context-usage now measures `used_percentage` against the auto-compact window itself. A snapshot written by an earlier context-usage under a lowered auto-compact window now reads as of the full window, so update context-usage with this release.
