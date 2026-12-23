---
bump: minor
---

### Changed

- `/planning:plan` no longer suggests plan mode or `/plan` by default. The `native_suggestions` option gains `auto`, its new default: `/planning:draft-goal-condition` still tells you to run `/goal`, the command its condition is for, and `/planning:plan` suggests nothing. `on` and `off` apply to both skills as before.
- `/planning:setup` no longer writes a default for `native_suggestions` to `planning.yaml`. A value already there keeps applying to both skills, so remove an `on` you do not want.
- `scripts/setting.mjs get` takes `--default <value>`, the value used when no layer sets the key.
