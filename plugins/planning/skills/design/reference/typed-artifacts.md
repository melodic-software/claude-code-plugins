# design: typed artifacts, dialect and scope label

Typing adds a declared dialect and a scope label to artifacts this skill already emits; no new
file. Everything the **Typed artifact** column does not name (`schema-decisions.md`,
`communication-patterns.md`, every `library` and `module` artifact) stays prose with no dialect and
no scope label. `component-map.md` is likewise untyped prose with no scope label whenever
`diagram_dialect.system` is unset, so a downstream lookup finds nothing rather than an unlabeled
diagram.

**The scope label.** Every typed artifact opens with frontmatter naming the producing scope and the
dialect of its fenced block:

```markdown
---
scope: data
dialect: mermaid
---
```

`scope` is one of `data`, `integration`, `system`. `dialect` is one of `mermaid`, `dbml`,
`openapi-3.1`, `likec4`, `c4-plantuml`. `/work-items:decompose` (if enabled) reads the label to inline the artifact under a provenance note naming scope and dialect;
without that plugin the label is inert. The body is one fenced block in the declared dialect,
followed by the artifact's prose. Tag the fence with the renderer name: `mermaid`, `dbml`, `yaml`
for the OpenAPI 3.1 sketch, `likec4`, `plantuml`. An `integration` session labels two artifacts,
one per typed file.

**Resolving the dialect.** `diagram_dialect` is a team-shared convention key split by artifact kind
(`diagram_dialect.data`, `diagram_dialect.system`). Resolve it per session, before writing a typed
artifact, through
[`<plugin-root>/context/authoring-formats.md`](../../../context/authoring-formats.md)
"Resolution ladder", where `<plugin-root>` and `<project-root>` are the values SKILL.md "Typed artifacts: dialect and scope label" gives. This skill takes no dialect argument, so the argument layer is always empty.
`diagram_dialect.data` defaults to `mermaid`, and every degrade writes the data artifact in
`mermaid`. `diagram_dialect.system` has no default: unset or degraded, emit no C4 container view
and behave exactly as with no convention doc at all, reporting its provenance as
`unset (no C4 view emitted)`.

**Diagram craft.** For mermaid layout, readability, and syntax idiom, invoke
`/visualization:visualize` (if enabled) via the Skill tool, asking
for the fenced form, since the diagram goes into the typed artifact. Without
it, emit the plainest correct form of the dialect. The typed artifact is produced either way.

**Collaborative canvas mode.** When a thread's question is structural (module boundaries,
topology, a data shape, a flow) and the person is present, offer once to work it out on a live
canvas through `/visualization:visualize` (if enabled) in collaborative canvas mode. Offer it on no
other question. When the canvas closes, ask for the fenced form: the typed artifact stays the record.
