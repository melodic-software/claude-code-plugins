# The built-in `init` command: records

Detail behind the `## Boundary` section in [SKILL.md](../SKILL.md).

| Decision | Pointer | As of | Recheck when |
|---|---|---|---|
| A repository with no CLAUDE.md or AGENTS.md, or a request for a CLAUDE.md from scratch, goes to `/init` first; this skill then trims the result | [commands: all commands](https://code.claude.com/docs/en/commands#all-commands), the `/init` row, for what it generates and its options |  |  |
| The model may invoke `/init` itself, so the route is a model instruction gated on the command resolving in this session, not a line for the person | The `/harness-ops:inventory` extraction of the installed 2.1.333 binary (`init`: type `prompt`, model-invocable and user-invocable, not gated) | 2026-12-01 | A release renames or removes `/init`, or changes its invocability |
