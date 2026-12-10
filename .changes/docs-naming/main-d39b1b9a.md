---
bump: minor
---

### Added

- `/docs-naming:audit-file-names` inventory takes `--json` (a `candidate-handoff/v1` envelope), `--repo` (an alias of `--root`) and `--unattended`.

### Fixed

- The inventory classifies every path in one pass instead of rescanning the exempt lists per file, so a full scan of a repository with thousands of exempt paths finishes in about a second instead of timing out; its TSV rows are unchanged.
