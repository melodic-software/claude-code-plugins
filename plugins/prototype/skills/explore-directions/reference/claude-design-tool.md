# Retired `ClaudeDesign` tool: verification record

Historical record for the former `ClaudeDesign` boundary in [SKILL.md](../SKILL.md) and
[boundaries.md](boundaries.md). The `visualization` plugin's `visualize` skill keeps its own
record against the same surface.

## Status

Standalone Claude Design at `claude.ai/design` has closed (Claude Code v2.1.349 removed
`/design-login`, `/design consent`, and `/design revoke`, and `/design-sync` now targets Design
System artifacts). Routing to `ClaudeDesign` is retired; hand-editable design canvases now use
the bundled `/design` skill (Design Artifacts).

## Records

| Claim | Basis | As of | Recheck when |
|---|---|---|---|
| Standalone Claude Design at `claude.ai/design` has closed and `/design-login`, `/design consent`, and `/design revoke` were removed in v2.1.349 | Docs: <https://code.claude.com/docs/en/commands>, <https://code.claude.com/docs/en/artifacts#sync-to-a-design-system-that-moved-from-standalone-claude-design>, and <https://code.claude.com/docs/en/changelog#2-1-349> | 2026-12-26 | A release introduces a replacement built-in Design project-editor tool |
| The Claude Code 2.1.358 binary states "Standalone Claude Design has closed, so this server no longer works. Claude Design now lives in Claude." and no longer ships the standalone `ClaudeDesign` project-editor operations (`list_members` removed) | Probe: string search of the Claude Code 2.1.358 binary | 2026-12-26 | A release adds a new built-in Design editor tool |
