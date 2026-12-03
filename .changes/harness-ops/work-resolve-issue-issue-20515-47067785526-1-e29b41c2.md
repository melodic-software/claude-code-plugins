---
bump: minor
---

### Added

- **`behavior-probes` cases can load an MCP server.** A case's new `mcp_config` field names a config file in its own directory, which the runner passes as `--mcp-config <file> --strict-mcp-config`; validation refuses a path that leaves the case directory.
- **`behavior-probes` has an `mcp-tools` area.** Its cases load a toy stdio server with one no-op tool flagged `_meta["anthropic/requiresUserInteraction"]: true` and one unflagged, and check that under `claude -p` in default mode the flagged call is denied while the unflagged control runs. The skill states that interactive-terminal outcomes for these tools are out of the runner's reach.
