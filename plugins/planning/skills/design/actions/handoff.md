# Handoff action: stub files and design view

Read by `/planning:design` on the `handoff` action before and after invoking `/planning:design-handoff`.
`<plugin-root>` and the user config values (`scaffold_stubs`, `medium`) are bound in `SKILL.md` "Variables".

## Stub files (`scaffold_stubs`)

Before invoking the gate, resolve `scaffold_stubs`, lowest layer
first: the default `false`; the plugin's user config (`scaffold_stubs` in `SKILL.md` "Variables", where a
literal unexpanded value means unset); then the `scaffold_stubs` key of the repository's
`docs/conventions/planning.yaml`, which wins when set, read only when the working directory's git
root is neither `$HOME` nor an ancestor of it. Only the bare booleans `true` and `false` are valid:
any other value, a quoted `"true"` included, is named with its file (or user config), key and
value, and that layer is dropped, so a valid higher layer still wins and otherwise the key is
`false`. Report one line naming the value and its layer, e.g.
`scaffold_stubs: true (docs/conventions/planning.yaml)`. Keys and layers:
[`<plugin-root>/reference/config.md`](../../../reference/config.md).

With `true`, add a `## Stub scaffold` section to `design-threads.md` (or to `design-resolution.md`
on an early exit) listing every new file the design introduces, each with the signatures it will
declare (types, function and method signatures, exported constants), from the resolved type
inventory and contracts. Each stub body is the language's ordinary not-implemented form, with no
per-language reference file. After the gate passes, the handoff output names those files and
signatures so `/planning:plan` can place the stub phase. With `false`, write no such section and name no stubs.

## Interactive design view

On PASS, offer an interactive design view of PLAN.md's `## Design` (its sections, a tick for each one
the reader questions, a copy-out of the reply, sent to this session when connected). PLAN.md stays the
record. Build it only with `<plugin-root>/scripts/build-view.mjs` from that record, never
hand-written; it runs the shared medium resolver and publish gate with this plugin's `medium` option
(bound in `SKILL.md` "Variables", or `""` when that reads empty or unsubstituted; never put a
`${user_config.*}` string in a shell command), and you print the report line it prints. Procedure:
[`<plugin-root>/reference/rendered-view.md`](../../../reference/rendered-view.md).
