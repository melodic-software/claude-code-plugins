# Cap every external CLI run at a configured mode, enforced by one runner

External CLIs run with operator credentials outside Claude Code's permissions and hooks. One shared
runner launches every delegated run from declarative provider records, treating each use's mode as
both default and ceiling so callers can only narrow access. Tasks default to sandboxed workspace
writes; investigations default to read-only and reviews always run read-only.

Antigravity's `--unsandboxed auto` requires a write run and a separate
[operator grant](../../plugins/external-agents/README.md#antigravity-auto-mode) re-checked on
resume. Grants and binary overrides (`antigravity_binary_path`, `codex_binary_path`) come only from
regular, untracked, non-linked user or managed settings outside the workspace.

## Considered options

- **Trust exit code 0:** Codex exits 0 after sandbox refusals, hiding lost work.
- **Unsandboxed Antigravity writes:** grants host disk/network access on model judgment.
- **Local YAML consent or `binary_path`:** a sandboxed write or reviewed branch could authorize its
  own run or pick the host executable.
- **Unsandboxed Codex escape:** unneeded risk.

## Consequences

- Reviews warn on `.codex/` or `.agents/` edits whose MCP servers and hooks bypass the sandbox.
- Repo/local YAML may set write mode, never `binary_path` or auto grants.
- An invalid operator mode blocks writes for that use; unreadable settings block all writes while
  keeping read-only runs available. Refused flags exit `2`; refused actions mark jobs
  `blocked-by-mode`.

## Confirmation

Verified by [`runner.test.mjs`](../../plugins/external-agents/tests/runner.test.mjs) and
[`unsandboxed.test.mjs`](../../plugins/external-agents/tests/unsandboxed.test.mjs).
