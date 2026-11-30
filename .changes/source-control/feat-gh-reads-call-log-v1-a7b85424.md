---
bump: minor
---

### Changed

- With `SOURCE_CONTROL_GH=reads`, the gh read wrapper logs each call to `gh-calls.v1.log` (a `#gh-calls v1` header, then time, caller, kind, path, status, cache, resource, remaining, reset, used, ms, host and token key), keeps `gh-calls.log` in the hub's ten-column order, answers `gh-reads.sh --budget [resource] [--host H]` from the log with no request, and records the newest installed copy's path in `gh-reads.path`.
