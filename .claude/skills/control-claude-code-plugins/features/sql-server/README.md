# sql-server

The skills of `plugins/sql-server`. Each one is driven with `<plugin-dir>` set to `plugins/sql-server`.

## Parts

- `choose-environment`: Pick the environment and database for a sql-server MCP call.
- `query-safely`: Read data through the query tool, one plain SELECT per call.
- `run-scripts`: Run a multi-statement script as one transaction, dry run before commit.
- `setup`: Set up, check, change and roll back the sql-server MCP server. No plain-words entry.
- `write-rows`: Change rows through the write tool with a counted expectedRows and a person's approval.

## Sub-features

none

## Entry points

- `/sql-server:<skill> <args>` as the `logs` prompt, in print mode | driven
- `/sql-server:<skill> <args>`, typed at the prompt of the terminal session | driven
- A request in plain words that names the skill's job, typed at the prompt | driven
- The same skill in Claude Desktop | not driven: terms

## Reset

The `## Reset` of the driving tool's `skills/invoke` feature.

## Drive

Drive the skill as the driving tool's `skills/invoke` feature, with `<plugin>` set to `sql-server` and
`<skill>` from Parts. The skill's own `plugins/sql-server/skills/<skill>/SKILL.md` gives its arguments.

## Gotchas

- A skill marked `No slash command.` runs only from its plain-words entry point; one marked `No plain-words entry.` runs only from its slash command.
