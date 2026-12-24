# Reach other vendors' CLIs through one external-agents plugin and its PATH command

Sessions and `/review:council` once reached Codex through OpenAI's `codex@openai-codex` plugin,
whose hooks run in every session, and council had to find that plugin's install folder to run a
private script. `external-agents` replaces it: one plugin for every official vendor CLI, with a
skill and a provider record each. Other plugins reach it through one public command, in a top-level
`bin/`: `/multi-agent:route` delegates from a script, which cannot invoke a skill, and council reads
the command's fixed status line.

## Considered options

- **Keep the official plugin and work around it.** Its hooks cost every session, and its repository
  took no push between 2026-07-08 and 2026-12-22.
- **One plugin per vendor CLI.** Each would copy the runner, job store and breaker, and the copies
  would drift.
- **A forwarding agent, or a council member that loads the skill.** Either way a model shapes the
  output that the caller has to read.
- **Session hooks, such as a review gate at stop.** They run even when no external CLI is used.
- **Delegate through `codex app-server` or the Codex SDK.** OpenAI documents `codex exec` for
  headless use, and Codex's own help marks the app server experimental. Only the plan-usage reading
  calls the app server.
- **Call the script by path.** Every caller would have to find another plugin's install folder.

## Consequences

- This is the one plugin exempt from the marketplace's `bin/` ban. claude.ai organization sync
  rejects it by default, which costs nothing: it needs CLIs installed on the machine.
- `PATH` delivery can fail silently, so council reports a missing command as a skipped member.
- The command's name and output are a contract with the `review` and `multi-agent` plugins.
