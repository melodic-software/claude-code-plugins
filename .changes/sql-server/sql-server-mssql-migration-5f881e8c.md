---
bump: minor
---

### Added

- One registration serves an allow-list of environments given as repeated `--environment` launch arguments; every tool takes an optional `environment` argument, and `describe_environments` lists what the registration serves.
- Connections run through one pool registry per environment and principal, with a guard batch, an `expect` identity check, result and wall-clock bounds, and three read modes (`filtered-admin`, `impersonated-reader`, `read-only-principal`).
- Credentials resolve through `env` or `command` secret references (no shell, exit code 75 marks a soft failure), with an optional owner-only last-known-good cache under `--data-dir` or the plugin data directory.
- Four instruction-only usage skills (choose-environment, query-safely, write-rows, run-scripts), also served over MCP as `skill://` resources under protocol revision 2026-07-28, with tool annotations and cache hints. The script tools are not shipped yet, so run-scripts tells the agent to stop until they are.

### Changed

- The plugin now needs Node.js 22.20 or later (it was 22.0); the setup check fails on 22.0 through 22.19.

### Fixed

- refuse a result whose column names alone exceed the result bound

  When the column metadata alone took more than limits.maxResultChars, a
  query returned an oversized result marked untruncated. Such a result now
  ends with result-too-wide before any row is read.
