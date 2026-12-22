# Collaborative canvas mode

The person and the agent draw and revise one live canvas over several turns, then the agent writes
the final text diagram. Run it when the person asks for it, directly or by accepting a calling
skill's offer, and never under `--unattended`: nobody is there to revise with. It draws only where
the `excalidraw` or `tldraw` target would: such a server connected, a surface that renders it, and
`hosted_canvas` allowing it, under the canvas rule in `SKILL.md` Step 3. That rule's
committed-diagram exception does not stop this mode: the canvas is a working surface, never the
committed diagram, and the text written at Close is what a document commits. Use the server
`diagram_target` names when it is one of the two; otherwise the one connected canvas server, asking
which when both are. When none qualifies, say in one line what is missing and use `auto`.

1. **Open.** Draw the first version through the connected server's own tools, from what the
   conversation holds.
2. **Revise.** Each turn, read the canvas's current state through the server before changing it,
   so the person's own edits on the canvas survive, then apply only the change the person directs.
   When the server returns no canvas state, say so once, revise from your last drawn version, and
   ask the person to describe any edit they made by hand.
3. **Close.** When the person calls the canvas done, write the final text diagram from its last
   state: a Mermaid fence through the mermaid gate in `SKILL.md` Step 3, or the fenced form a
   calling skill asked for, which that skill writes into its own document. That text is the lasting
   record. Never save, export or link the canvas from the repository.

## Canvas server

A canvas server is an MCP server whose tools draw a diagram in an interactive
view, such as an Excalidraw or tldraw server; detect one by the session's MCP tool names. In the
Claude Code terminal, never draw there: use the forms SKILL.md Step 3 names, a Mermaid or ASCII fence inline or a
local page. On a surface that renders MCP Apps, with a canvas server connected, you may draw there
instead of a page, except for a diagram that will be committed (Step 2). A canvas stands in only
for a page, so a resolved medium with no page (`page` false) draws none, and one that keeps delivery
on the machine (`publishes` false) uses a local server only, as under `deny` below. The surface facts behind
this rule, and the optional servers a person can install, are in
[the catalog's canvas section](decision-matrix.md#mcp-app-canvas-connected-canvas-server).

Before drawing on a canvas, and not otherwise, resolve `hosted_canvas` (`allow` or `deny`) by running

```bash
node "<plugin-root>/lib/diagram-settings.mjs" hosted_canvas --option '<option value>'
```

with the option value and `<plugin-root>` SKILL.md gives. It reads the option, the repository's
`docs/conventions/visualization.yaml` (the working tree and the default branch) and the personal
`visualization.local.yaml`; `deny` in any of them wins, and a default-branch read that fails counts as
`deny`. Copy every line it prints into the reply word for word, such as
`hosted_canvas: deny (docs/conventions/visualization.yaml)`. When it cannot run, for example with no
`node`, use `deny` and say why on that line: `hosted_canvas: deny (node is missing)`.

With `deny`, send no diagram content to a hosted canvas server, one reached over the network; a
local server, one that draws on this machine without sending the content on, stays allowed. Neither
tool names nor an MCP configuration prove that (a process started locally can forward to a remote
service), so count a server as local only when the person says in this session that it is;
otherwise treat it as hosted and render locally.
