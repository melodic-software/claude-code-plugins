---
bump: minor
---

### Added

- Added optional `--effort <level>` (`low|medium|high|xhigh|max`) passthrough and best-effort `effort=<val>` / `cli_version=<val>` `USAGE` telemetry logging to `verify-load.sh`, `remove-shims.sh`, and `cutover-check.sh` while preserving default `claude -p` behavior when `--effort` is omitted.
