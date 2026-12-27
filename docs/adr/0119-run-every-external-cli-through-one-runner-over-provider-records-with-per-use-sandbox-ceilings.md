# Cap every external CLI run at a configured mode, enforced by one runner

External CLIs act in repositories with operator credentials outside Claude Code's permissions and hooks. One shared runner starts every delegated run over declarative provider records, treating each use's configured mode as both default and ceiling so callers can request less access, never more. Reviews remain read-only, write runs stay inside each CLI's command sandbox unless an Antigravity run passes `--unsandboxed auto`, and any refused action marks the run blocked rather than succeeding silently.

## Considered options

- **Trust exit code 0 or mark workaround runs `ok`**: Codex exits 0 after sandbox refusals, hiding lost work; blocked runs still print output.
- **Run every Antigravity write unsandboxed**: the earlier approach gave host disk and network access whenever the CLI judged a command safe.
- **Add an unsandboxed escape for Codex**: no task needed it, only widening risk.
- **Accept `binary_path` from committed files**: a reviewed branch could choose the executable.

## Consequences

- Reviews warn rather than stop when a branch edits Codex (`.codex/`) or Antigravity (`.agents/`) config, since MCP servers and hooks there run outside the command sandbox.
- Because write mode currently unlocks `--unsandboxed auto`, a follow-up moves it behind an operator-only gate unreachable from committed YAML and defaults sandboxed Antigravity tasks to write.
