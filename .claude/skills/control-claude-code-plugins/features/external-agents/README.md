# external-agents

The skills of `plugins/external-agents`. Each one is driven with `<plugin-dir>` set to `plugins/external-agents`.

## Parts

- `antigravity`: Delegate a task or read-only review to Google's Antigravity CLI as a background job.
- `codex`: Delegate a task or read-only review to OpenAI's Codex CLI as a background job.

## Sub-features

none

## Entry points

- `/external-agents:<skill> <args>` as the `logs` prompt, in print mode | driven
- `/external-agents:<skill> <args>`, typed at the prompt of the terminal session | driven
- A request in plain words that names the skill's job, typed at the prompt | driven
- The same skill in Claude Desktop | not driven: terms

## Reset

The `## Reset` of the driving tool's `skills/invoke` feature.

## Drive

Drive the skill as the driving tool's `skills/invoke` feature, with `<plugin>` set to `external-agents` and
`<skill>` from Parts. The skill's own `plugins/external-agents/skills/<skill>/SKILL.md` gives its arguments.

## Gotchas

- A skill marked `No slash command.` runs only from its plain-words entry point; one marked `No plain-words entry.` runs only from its slash command.
