# engineering-guidance

The skills of `plugins/engineering-guidance`. Each one is driven with `<plugin-dir>` set to `plugins/engineering-guidance`.

## Parts

- `add`: Add one engineering position to its guidance topic file and open a pull request there.
- `check`: Deterministic pass/fail check of a guidance directory and its index.
- `load`: Load the guidance that fits a problem into the session as advisory context.

## Sub-features

none

## Entry points

- `/engineering-guidance:<skill> <args>` as the `logs` prompt, in print mode | driven
- `/engineering-guidance:<skill> <args>`, typed at the prompt of the terminal session | driven
- A request in plain words that names the skill's job, typed at the prompt | driven
- The same skill in Claude Desktop | not driven: terms

## Reset

The `## Reset` of the driving tool's `skills/invoke` feature.

## Drive

Drive the skill as the driving tool's `skills/invoke` feature, with `<plugin>` set to `engineering-guidance` and
`<skill>` from Parts. The skill's own `plugins/engineering-guidance/skills/<skill>/SKILL.md` gives its arguments.

## Gotchas

- A skill marked `No slash command.` runs only from its plain-words entry point; one marked `No plain-words entry.` runs only from its slash command.
