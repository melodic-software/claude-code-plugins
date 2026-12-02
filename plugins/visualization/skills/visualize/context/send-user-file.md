# The built-in `SendUserFile` tool: decision records

Detail behind the `SendUserFile` part of the `## Boundary` section in [SKILL.md](../SKILL.md).

| Decision | Pointer |
|---|---|
| We send a page written as a local HTML file with the tool, rendered, as well as reporting its path, when the tool resolves in this session | [Tools reference](https://code.claude.com/docs/en/tools-reference), the `SendUserFile` row of the tools table, for where it is available and its `display` input |
| We do not send the page when the resolved medium keeps delivery on the machine (`publishes` false) | Same row, for where delivery runs |
