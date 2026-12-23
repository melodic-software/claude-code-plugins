---
bump: minor
---

### Changed

- `audit`, `write-css`, `write-animation` and `setup` run `detect.mjs --signals-only`, which makes no `claude` CLI calls and prints no routing. `audit` also takes a named concern's row from `--concern` instead of the whole concern table.
- `design` takes its routes and its install offers from `detect.mjs --choices`, which applies the routing tests. The written tests stay for a run where detect cannot start.
- `audit`, `write-css`, `write-animation` and `design` write no options file when every CSS option is at its default, so a default is no longer reported as set by the user.
