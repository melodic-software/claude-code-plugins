---
bump: patch
---

### Fixed

- Hardening: `audit` uses one rule for which paths it does not look up, shared by `audit-engine.sh`, `check-hook-coverage.sh` and `check-plugin-drift.sh`. On Windows the rule recognizes more ways to write a network path and covers the hook files a plugin's manifest names. A path it does not look up is reported as not checked, as before. Nothing changes on Linux and macOS.
- On Windows, `audit` reads a marketplace, plugin or MCP server whose name starts with a slash.
- Hardening: the hook inventory table from `check-hook-coverage.sh` shows each control character in a name, matcher or command as `?`. The `--json` output was already escaped and is unchanged.
- `audit-pass` refuses a row to append whose `attempt.ordinal` is below 1.
- The README states that the scripts need `jq` 1.6 or later.
