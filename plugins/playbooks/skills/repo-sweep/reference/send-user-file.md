# The built-in `SendUserFile` tool: decision records

Detail behind the `## Boundary` section in [SKILL.md](../SKILL.md).

| Decision | Pointer |
|---|---|
| `plan` sends the selection page with the tool, rendered, as well as giving its path, when the tool resolves in this session, because the person may be on a device that cannot open a path on this machine | [Tools reference](https://code.claude.com/docs/en/tools-reference), the `SendUserFile` row of the tool table at the top of the page, above the first section heading, so the table has no section anchor (where it is available, and its `display` input) |
| Sending copies the page off this machine, so `plan` sends only the selection page | Same row, where delivery runs |
