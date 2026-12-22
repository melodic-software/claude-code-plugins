---
bump: minor
---

### Changed

- `visualize` and `present` resolve `hosted_canvas`, `diagram_target` and `native_suggestions` with `lib/diagram-settings.mjs`. Without `node`, `hosted_canvas` is `deny`, `diagram_target` is `auto` and `native_suggestions` is `on`.

### Removed

- `visualize`: the "What this skill does NOT do" list, which repeated rules stated elsewhere.
