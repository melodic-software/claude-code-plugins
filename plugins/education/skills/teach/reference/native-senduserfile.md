# The built-in `SendUserFile` tool: decision record

Detail behind the `## Boundary` section in [SKILL.md](../SKILL.md). Each row records our
decision and the pointer to read live.

| Decision | Pointer |
|---|---|
| After writing a lesson file or primer page, send it with `SendUserFile` when the tool resolves in this session, and still hand back the path | The `SendUserFile` row of the [tools reference](https://code.claude.com/docs/en/tools-reference) table, for what the tool sends and its `display` input (the table has no section anchor of its own) |
| We do not send a lesson when the medium resolver returned a medium whose `publishes` is false (the learner chose to keep the view on the machine), since the tool's delivery leaves this machine | Same row, for where delivery runs |
| We pass `display: "render"`, since a lesson is meant to be read, not downloaded | Same row |
| The send runs on remote, web and SSH hosts too, where the lesson is not opened locally: those are the hosts it helps most | Same row, for where the tool is available; [Remote Control](https://code.claude.com/docs/en/remote-control) |
| We never assume the tool is present: we gate on it resolving, and the path is the delivery that always works | Same row |
