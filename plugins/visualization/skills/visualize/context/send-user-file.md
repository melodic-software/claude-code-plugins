# The built-in `SendUserFile` tool: decision records

Detail behind the `SendUserFile` part of the `## Boundary` section in [SKILL.md](../SKILL.md).

| Decision | Pointer |
|---|---|
| We send a page written as a local HTML file with the tool, rendered, as well as reporting its path, when the tool resolves in this session, because the person may be on a device that cannot open a path on this machine | [Tools reference](https://code.claude.com/docs/en/tools-reference), the `SendUserFile` row of the tools table (where it is available, and its `display` input) |
| We do not send the page when the resolved medium keeps delivery on the machine (`publishes` false), because the tool's delivery leaves this machine | Same row, where delivery runs |
