---
bump: minor
---

### Added

- `audit-permission-state` (`permission-plane-lint.awk`): added `C6-mcpParam` to report the three MCP parameter rule shapes Claude Code v2.1.352+ skips when loading settings (`mcp__<server>(...)`, `mcp__<server>__*(...)`, and MCP `allow` rules with parentheses).

### Changed

- `draft-auto-mode-rules`: warned in Phase 2 and Phase 4 to keep secrets out of `soft_deny` and `hard_deny` rule text because Claude can read and quote deny rules in auto mode (Claude Code v2.1.353).
