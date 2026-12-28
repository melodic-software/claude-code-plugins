# Cap every external CLI run at a configured mode, enforced by one runner

External CLIs act in repositories with operator credentials outside Claude Code's permissions and hooks. One shared runner starts every delegated run over declarative provider records, treating each use's configured mode as both default and ceiling so callers can request less access, never more. Tasks default to sandboxed workspace writes for both Codex and Antigravity. Investigations default to read-only and reviews always run read-only.

Antigravity's `--unsandboxed auto` requires a write run and a separate [operator grant](../../plugins/external-agents/README.md#antigravity-auto-mode), checked again on resume. The grant and the executable overrides `antigravity_binary_path` and `codex_binary_path` come only from user or managed settings outside the workspace. Each source must be a regular, untracked file without symbolic or hard links.

## Considered options

- **Trust exit code 0 or mark workaround runs `ok`**: Codex exits 0 after sandbox refusals, hiding lost work; blocked runs still print output.
- **Run every Antigravity write unsandboxed**: the earlier approach gave host disk and network access whenever the CLI judged a command safe.
- **Treat untracked local YAML as operator consent.** A sandboxed write run could create that file and authorize its own next run.
- **Add an unsandboxed escape for Codex**: no task needed it, only widening risk.
- **Accept `binary_path` from any repository YAML.** A reviewed branch or an earlier task writing a gitignored `external-agents.local.yaml` could choose the next host executable before sandboxing starts.

## Consequences

- Reviews warn rather than stop when a branch edits Codex (`.codex/`) or Antigravity (`.agents/`) config, since MCP servers and hooks there run outside the command sandbox.
- Team and personal YAML can set write mode. The runner ignores `binary_path` and auto grants in both layers.
- An invalid operator mode blocks writes for that use. Unreadable settings, malformed JSON or failure to list managed settings block all writes. Read-only runs remain available.
- A refused flag exits `2` before any CLI starts. A refused action during a job marks it `blocked-by-mode` and preserves the output.
