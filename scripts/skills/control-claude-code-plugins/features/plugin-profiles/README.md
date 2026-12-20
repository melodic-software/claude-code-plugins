# plugin-profiles

The skills of `plugins/plugin-profiles`. Each one is driven with `<plugin-dir>` set to `plugins/plugin-profiles`.

## Parts

- `profile`: Choose, apply, check or clear the named set of plugins switched on for a folder or session.

## Sub-features

none

## Entry points

- `/plugin-profiles:<skill> <args>` as the `logs` prompt, in print mode | driven
- `/plugin-profiles:<skill> <args>`, typed at the prompt of the terminal session | driven
- A request in plain words that names the skill's job, typed at the prompt | driven
- The same skill in Claude Desktop | not driven: terms

## Reset

The `## Reset` of the driving tool's `skills/invoke` feature.

## Drive

Drive the skill as the driving tool's `skills/invoke` feature, with `<plugin>` set to `plugin-profiles` and
`<skill>` from Parts. The skill's own `plugins/plugin-profiles/skills/<skill>/SKILL.md` gives its arguments.

## Gotchas

- A skill marked `No slash command.` runs only from its plain-words entry point; one marked `No plain-words entry.` runs only from its slash command.
