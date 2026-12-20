---
bump: minor
---

### Added

- `/multi-agent:route` registers a skill-scoped `PreToolUse` hook on `Read` (`hooks/route-read-gate.mjs`) that denies the lead any `Read` under the `fetch-boards` `--out` directory: raw page files, `.parsed.json` sidecars and records files. `fetch-boards` marks that directory with a `.fetch-boards-out` file. Subagent reads, such as `board-reader`'s, pass.

### Changed

- The route skill's read ban now names `.parsed.json` sidecars and records files alongside fetched page files.
