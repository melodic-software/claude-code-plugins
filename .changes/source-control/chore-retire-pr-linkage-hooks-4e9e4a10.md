---
bump: major
---

### Removed

- **Breaking**: Retired the Claude-only PR-linkage `PreToolUse` hooks (`pr-body-linkage-gate.sh`, `pr-linkage-mcp-gate.sh`), their `hooks/pr-linkage-validator.sh` and `hooks/pr-linkage-scope.sh` helpers, and their `userConfig` options (`pr_body_linkage_gate_enabled`, `pr_linkage_mcp_gate_enabled`, `linkage_gate_uses_pattern`). This plugin no longer checks PR bodies created outside `/source-control:pull-request`; supply your own harness-agnostic preflight (such as `gh preflight`, `AGENTS.md`, or `lefthook`) or CI check instead. The repository-level `linkage_gate_uses_pattern` key in `docs/conventions/source-control.yaml` stays valid (used by `guardrails`), and `/source-control:pull-request` retains its skill-side section, negated-closer, and gate-line checks in `scripts/check-body-sections.sh` and `scripts/check-gate-lines.sh`.
