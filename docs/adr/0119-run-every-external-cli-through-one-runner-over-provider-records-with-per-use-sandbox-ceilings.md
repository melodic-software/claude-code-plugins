# Cap every external CLI run at a configured mode, enforced by one runner

External CLIs act in the user's repositories with the user's credentials, outside Claude Code's
permissions and hooks. So one runner starts every delegated run and review, and the configured mode
of each use is both its default and its ceiling: a caller can ask for less, never more. Reviews are
always read-only. Codex tasks may write; tasks for agy, the Antigravity CLI, are read-only unless
configuration allows writes. In a write run, shell commands stay in the CLI's own sandbox, unless an
agy run passes `--unsandboxed auto`. A run with any refused action is recorded `blocked-by-mode`.

## Considered options

- **A runner per CLI.** The safety rules would drift apart.
- **Trust exit code 0.** Codex runs whose writes were refused still exited 0.
- **Call a run `ok` when the CLI worked around a refusal.** That can hide lost work. A blocked run
  still prints its answer.
- **Let agy write by default.** Rejected when agy's write mode had no network isolation. Its
  commands are now sandboxed, but the setting that allows writes also allows `--unsandboxed auto`.
- **agy's auto mode for every write.** The earlier approach. Commands agy judged safe ran outside
  its sandbox with full disk and network access. It is now chosen per run.
- **The same per-run escape for Codex.** No task needed it, so it would only add a way out.
- **Accept `binary_path` from a committed file.** A reviewed branch could choose the program that
  runs.

## Consequences

- MCP servers and hooks from Codex configuration run outside its sandbox. A review warns when the
  branch changes that configuration, but does not stop.
- agy's sandbox covers shell commands only; a workspace setting limits its file edits instead.
- agy's sandbox can hide user-local toolchains such as mise and nvm, so a build can fail in a
  default write run. That once ruled the sandbox out; it is now a cost of the default.
- A run can be recorded as blocked although its answer is right.
