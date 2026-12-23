# The built-in `SendUserFile` tool: decision record

Detail behind the `## Boundary` section in [SKILL.md](../SKILL.md). Each row records our
decision and the pointer to read live.

| Decision | Pointer |
|---|---|
| After writing the report, send it with `SendUserFile` when the tool resolves in this session, and still give the path | The `SendUserFile` row of the [tools reference](https://code.claude.com/docs/en/tools-reference) table, for what the tool sends and its `display` input (the table has no section anchor of its own) |
| We pass `display: "render"`, since the report and its quiz are meant to be read, not downloaded | Same row |
| We never assume the tool is present: we gate on it resolving, and the path is the delivery that always works | Same row, for when the tool is available; [Remote Control](https://code.claude.com/docs/en/remote-control) |
