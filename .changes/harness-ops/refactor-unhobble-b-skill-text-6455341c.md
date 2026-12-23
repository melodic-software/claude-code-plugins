---
bump: minor
---

### Added

- `/harness-ops:observability` builds its token, cost and cache tables with `scripts/usage-tables.sh`, from the hot and cold tiers together, and takes tokens and cost from ccusage only when the store does not cover the scope.
- `scripts/redact.sh`, the tested filter every observability report goes through.

### Fixed

- The observability redaction rule keeps ordinary lowercase repository paths readable. It still replaces any run of 32 or more characters that holds a digit, so reports print short commit SHAs and session ids, and any run of that length with slashes that mixes upper case, lower case and digits.
- The observability setup pages said cold files hold structure only. By default they keep captured response text, tool payloads, command strings, error text, email and absolute paths for `CC_OTEL_COLD_RETENTION_DAYS` more days; set `CC_OTEL_COLD_KEEP_CONTENT=0` to scrub them.
- `/harness-ops:inventory --docs` lists the documented commands and tools when the binary cannot be read, as on Claude Code 2.1.339 and later. Before, it reported `unavailable` and listed none. It also reads the tools table again, which lost its permission column.

### Changed

- `/harness-ops:inventory` says that built-in extraction stops at Claude Code 2.1.338, and to add `--docs` on later builds and report the documented names as a floor.
- `/harness-ops:plugins sync` asks its install question without loading the two files that explain the script, and `converge` loads the rules behind a row only when you ask about one.
