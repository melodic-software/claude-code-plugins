# implement-dispatch: operator hold

- Call the `TaskStop` tool with the agent ID of every worker, attempt and verifier still running. Until the operator lifts the hold, start no new dispatch; queued rows wait.
- Do not use `SendMessage` to carry the hold. While it stands, a stopped worker gets no message at all: a message to a stopped subagent resumes it.
- List every stopped worker in your report with its worktree path and either its last commit or its `git status --porcelain` output. Touch none of those worktrees during the hold: no commit, no revert, no cleanup.

- **Pointer**: for which subagents `SendMessage` resumes, a `TaskStop`-stopped one included, see <https://code.claude.com/docs/en/sub-agents#resume-subagents>.
