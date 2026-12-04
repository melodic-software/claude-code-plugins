---
bump: major
---

### Changed

- **Breaking:** the module computes the snapshot's `context_window.used_percentage` itself, as `total_input_tokens` over the auto-compact window, rounded and capped at 100, and never reads the percentage the mods API reports. It matches the status line's meaning since Claude Code 2.1.336 and stays fixed if an upstream percentage changes basis again. The window it measures against is published as `context_window.auto_compact_window`, and the status tool returns it too.
- **Breaking:** `bands.auto_compact_window` is gone. A reader of that key, such as a status line, reads `context_window.auto_compact_window` instead.
- The percentage edges, `thresholds` and approach margin in `zones.json` are no longer rescaled for a lowered auto-compact window: they are percentages of that window as written. The fallback resolver `scripts/context-zone.sh` compares `used_percentage` with them unscaled. Token bands are unchanged.
