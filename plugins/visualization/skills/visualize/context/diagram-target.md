# visualize: diagram target

**Diagram target.** When the form is a diagram, resolve `diagram_target` (`auto`, `terminal`,
`local-page`, `excalidraw`, `tldraw` or `excalidraw-file`) from the option
value SKILL.md Step 3 gives for `diagram_target` (empty, or an unsubstituted placeholder, is unset), then the
`diagram_target` key of `docs/conventions/visualization.yaml`, then the same key of
`visualization.local.yaml`, each later layer winning, else `auto`. Read the two files from the
working tree only, under the same root rule as `hosted_canvas` ([collaborative-canvas.md](collaborative-canvas.md) "Canvas server"); a value outside the six is named
with its option or file, key and value, and that layer is dropped. Print one line with the value
and its layer, such as `diagram_target: excalidraw (docs/conventions/visualization.local.yaml)`.
`auto` is the behavior SKILL.md Step 3's layers describe. Run layer 2 first: a medium it resolves (the person's own setting)
wins over every target but `excalidraw-file`; any other target decides where the diagram goes only
when layer 2 resolves none, in place of layer 3. A layer 2 that cannot run resolves none. When a
resolved medium overrides it, say so in one line, such as
`diagram_target: local-page overridden by medium terminal`. An explicit medium argument still
wins, and the committed-diagram rule (Step 2), the pull-request diff exception (SKILL.md
"Code-shape sketches") and the mermaid gate ([rich-page.md](rich-page.md)) still apply. `terminal` draws an inline fence, `local-page` a local HTML file, and
`excalidraw` or `tldraw` that canvas server, only where the canvas rule ([collaborative-canvas.md](collaborative-canvas.md) "Canvas server") would draw on it;
`excalidraw-file` writes a file, below. When the chosen target is unavailable (no such server
connected, a surface that does not render it, `hosted_canvas` forbids it, or a file target's step
below fails), use `auto` and print this exact one-line form, never only a prose explanation:
`diagram_target: excalidraw unavailable (no excalidraw server connected); using auto`.

**The `excalidraw-file` target** writes the diagram as an Excalidraw file the person opens and
edits in an editor. It is a file, not a canvas: the canvas rule and `hosted_canvas` do not gate it,
it works in the Claude Code terminal, and nothing leaves the machine. A resolved medium does not
override it. Three things do, and then SKILL.md Step 3's layers decide: a medium named as the argument; a
form the person names (a Mermaid diagram, a table, ASCII); and a calling skill that asks for the
fenced form because the diagram goes into its own document. It draws flows, flowcharts, state
diagrams and swim lanes; any other diagram keeps SKILL.md Step 3's layers. A swim lane is one `frame`
element per lane, named with the lane's label, holding its steps by their `frameId`. Give every
element an id, a position, and a size (two or more points for an arrow or line, and a `fontSize` for
text); bind each label to
its shape and each arrow to the shapes it joins. The element fields come from the format pointer in
[the catalog's file-backed targets section](decision-matrix.md#file-backed-targets). Write
it in this order:

1. Take the repository root from `git -C <dir> rev-parse --show-toplevel`, `<dir>` being
   `CLAUDE_PROJECT_DIR`, else the working directory. When git answers nothing, or the root is
   `$HOME` or an ancestor of it, the target is unavailable:
   `diagram_target: excalidraw-file unavailable (no repository); using auto`.
2. Start from the bundled shape palette, `<plugin-root>/templates/shape-palette.excalidraw`:
   read it and copy the elements the diagram needs. Give each copy a new id, rename every reference
   to it (`frameId`, `containerId`, an arrow's bindings, `boundElements`) to match, then set its
   position and label. Draw a shape the palette lacks by the rules above.
3. Make a private run directory as [rich-page.md](rich-page.md) "Local-file placement" says, and write the draft there with
   the Write tool as `<echoed dir>/<name>.excalidraw`, `<name>` a short kebab-case name for the
   diagram (`password-reset-flow`). When the shell cannot make that directory, skip it and write the
   draft with the Write tool to `<temp>/visualize-<name>/<name>.excalidraw`, `<temp>` being `$TMPDIR`,
   else `/tmp`; that path is then `<draft>` below. A failed shell command is no reason to fall back:
   the target is unavailable only when this write fails too.
4. Run `node "<plugin-root>/lib/diagram-file-check.mjs" "<draft>"`, `<draft>` being the
   draft's path. It prints one JSON line; exit 1 lists the `problems`: fix the draft and run it again.
   When it still fails, or `node` is missing, write nothing into the repository and use auto, naming
   the reason in the one-line form.
5. When `<root>/docs/diagrams/<name>.excalidraw` already exists, ask before replacing it, with a new
   name as the alternative. Under `--unattended`, replace nothing: the target is unavailable
   (`<path> exists`).
6. Write the checked content, unchanged, with the Write tool to
   `<root>/docs/diagrams/<name>.excalidraw`. Never stage
   or commit it; the person decides. Report its absolute path and that it opens in an Excalidraw
   editor (the catalog names one).
