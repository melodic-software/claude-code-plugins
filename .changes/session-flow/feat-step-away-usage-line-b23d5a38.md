---
bump: minor
---

### Added

- The `/session-flow:step-away` launch message reports each usage window's use and reset time from `mcp__rate-limits__status`, as facts for the person: usage never calls for pausing or for lowering model, effort or review depth, and switching accounts stays the person's call. When the tool is absent, one line says the usage check was skipped, and the launch asks nothing more. The new `sa-usage-tool-absent-line` eval covers the absent-tool case.
