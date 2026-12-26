---
bump: major
---

### Removed

- **Breaking**: Retired the Claude-only PR-linkage `PreToolUse` hooks (`pr-body-linkage-gate.sh`, `pr-linkage-mcp-gate.sh`), their `hooks/pr-linkage-validator.sh` and `hooks/pr-linkage-scope.sh` helpers, and their `userConfig` options (`pr_body_linkage_gate_enabled`, `pr_linkage_mcp_gate_enabled`, `linkage_gate_uses_pattern`). PR preflight validation is now harness-agnostic via `gh preflight`, `AGENTS.md`, and `lefthook`, while `/source-control:pull-request` retains its skill-side section and gate-line checks in `scripts/check-body-sections.sh` and `scripts/check-gate-lines.sh`.
