# Command results as evidence

Detail behind the deviations-log evidence rule in [non-interactive-divergence.md](non-interactive-divergence.md) and the evidence rule in
the `phase-verifier` agent. It is guidance only. This plugin ships no logging hook.

## What counts

A claim that a command ran and what it returned ("tests pass", "build green", "lint clean") is
evidence only when the harness recorded the run. In order of preference:

1. **A run the citing agent made itself.** The orchestrator's main-side build/test gate and the
   verifier's own read-only checks come back as tool results the harness wrote. Cite the command
   and its result, not a summary of it.
2. **A harness- or hook-written record of someone else's run**, such as a log a consuming project's
   hook appends per Bash call, or a transcript tool result matched by its tool-use id. Cite the
   entry.
3. **Never a worker's return prose, a `DEVIATIONS.md` line, or the orchestrator's own memory of a
   run.** These are claims. Promote them by re-running the command (1) or finding the record (2),
   or mark the entry `unverified`.

Basis: the evidence guidance in
[best practices: give Claude a check to run](https://code.claude.com/docs/en/best-practices#give-claude-a-check-to-run);
this pipeline itself writes no harness-recorded artifact of another agent's run, so item 2 comes from a project's own hook or a transcript tool result.

## Before relying on a hook-written log

A project that wants item 2 as a hook must probe the hook input first. Read what the hooks
reference documents for Bash tool output and for when PostToolUseFailure fires (pointer below);
whether every non-zero Bash exit reaches PostToolUseFailure, and in what shape, was not probed. Run
a deliberate failing command with a logging hook on both PostToolUse and PostToolUseFailure and
read what arrives before keying a log or a Stop gate on exit status. A log keyed on a field that
never arrives records every run as green.

Do not count an empty `PostToolUse` success as command evidence (v2.1.352): on Bedrock, Vertex, and
Foundry, or with telemetry off, a subagent's Bash command running longer than a minute can move to
the background when a message arrives, leaving `PostToolUse` with an empty success and no output
while the command is still running.

- **Pointer**: [hooks: PostToolUse](https://code.claude.com/docs/en/hooks#posttooluse) and
  [hooks: PostToolUseFailure](https://code.claude.com/docs/en/hooks#posttoolusefailure), and the
  evidence guidance in
  [best practices: give Claude a check to run](https://code.claude.com/docs/en/best-practices#give-claude-a-check-to-run).
