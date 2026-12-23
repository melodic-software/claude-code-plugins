---
bump: minor
---

### Changed

- `visualize` resolves `hosted_canvas` with `lib/diagram-settings.mjs` before it draws on a canvas, and works through the written rules only where the script cannot run.

### Removed

- `lib/diagram-settings.mjs`: the `diagram_target` and `native_suggestions` keys, which nothing called.
