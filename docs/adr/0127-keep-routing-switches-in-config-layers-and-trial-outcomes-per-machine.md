# Let only the user's own settings turn on automatic delegation to another vendor

`/multi-agent:route` can start Codex or Gemini on the user's own plan, and a task run asks for write
access. A repository that could switch this on would start write runs on its contributors' plans. So
`vendors.auto_delegation` ships off and counts only from the file the user's `role_map_file` option
names. Route ignores it in the team file and the personal override, which both sit inside a
repository. Its `delegate` script checks the setting again before each run and refuses a settings
file inside a git work tree.

## Considered options

- **A switch in the team file, like the other routing settings**: a repository's own config could
  then turn on write runs for its contributors.
- **Granting route the whole `external-agents run` command**: this would approve `--add-dir`,
  `--unsandboxed`, `--resume` and any prompt file in advance. Besides the path of the user's
  settings file, `delegate` accepts only the product, the use, the model and the effort.
- **An `--image` flag on `delegate`**: the runner and the Codex provider record would need it too,
  and it would not narrow what Codex's sandbox can read.

## Consequences

- Accepting another flag in `delegate` loosens a security control and needs the owner's decision.
- The switch governs route only. `/external-agents:codex` and `/external-agents:antigravity` hold
  their own `external-agents run` grants, for when the user asks for that product.
