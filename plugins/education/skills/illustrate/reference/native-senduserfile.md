# The built-in `SendUserFile` tool: decision record

Detail behind the `## Boundary` section in [SKILL.md](../SKILL.md). Each row records our
decision and the pointer to read live.

| Decision | Pointer |
|---|---|
| Step 4 sends a built, unpublished page with `SendUserFile` when the tool resolves in this session, and still gives both paths | The `SendUserFile` row of the [tools reference](https://code.claude.com/docs/en/tools-reference) table, for what the tool sends and its `display` input (the table has no section anchor of its own) |
| We pass `display: "render"`, since the page is meant to be read, not downloaded | Same row |
| We never assume the tool is present: we gate on it resolving, and the page's path is the delivery that always works | Same row, for when the tool is available; [Remote Control](https://code.claude.com/docs/en/remote-control) |
