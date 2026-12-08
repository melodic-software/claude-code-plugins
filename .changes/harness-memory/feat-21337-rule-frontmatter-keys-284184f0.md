---
bump: minor
---

### Added

- `/harness-memory:audit` reports two deterministic FAIL findings from the new `scripts/rule-frontmatter-check.sh`: RF1, a `.claude/rules/` file scoped with `globs`, `applyTo`, `alwaysApply` or `path` and no `paths`, and RF2, rule front matter that does not parse. Claude Code loads either rule in every session. Each finding names the file and line, carries the file's provenance, and rewrites nothing. `audit-spine.sh` runs the check, counts it in its header, and emits both findings in its `--json` envelope.
