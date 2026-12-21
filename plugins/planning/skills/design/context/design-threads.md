# Design threads: Phase 2 procedures

Read by `/planning:design` during Phase 2. `<plugin-root>` is the value `SKILL.md` "Variables" binds.

## Two-candidate step

Take it when the codebase has nothing to copy for the thread, more than one
approach is workable, and the decision is hard to reverse (a public contract, a stored format, a
boundary other modules will build on):

1. Write the criteria the candidates will be judged by into the thread before drafting any
   candidate.
2. Draft at least two candidates that differ in structure: who owns the state, where the module
   split falls, or what shape the contract takes. A renamed or reordered copy of the first is not a
   second candidate.
3. Judge each against the written criteria, and record the rejected ones with the reason in
   `design-threads.md`.

When the thread is about how a screen or interaction looks or feels, invoke
`/prototype:explore-directions` (if enabled) via the Skill tool. When the
candidates differ in logic or state (the rules, a state machine, a data model, an API surface) and
a run can settle the fork, invoke `/prototype:pressure-test observe` (if enabled) via the Skill tool, because running each candidate on the same inputs shows which one
holds where arguing them only predicts it. The test: name the event sequence or record that the
criteria turn on; when nobody can yet say with confidence how each candidate handles it, a run
settles the fork (pstack's `exhaust-the-design-space` principle). Confirm the scope of the
throwaway with the user before either route. When neither route applies or its skill is
unavailable, run the three steps here, describing each candidate in prose.

## Trigger-based threads

Open these threads when their trigger holds:

- **Shared-state**: a type can be read and changed by more than one concurrent actor (threads,
  processes, overlapping requests, background jobs). Cover which actors write it, what a reader
  sees halfway through an update, and whether the type is confined to one owner, immutable, or
  guarded.
- **Tenancy posture** (early): SaaS or B2B org-scoped products. Single- vs multi-tenant, isolation
  model, shared vs tenant-scoped data catalog.
- **Refactoring posture**: exploration surfaces high coupling, large types, or multi-responsibility
  files (refactor or strangler scope). Characterization-test strategy, seam map, incremental
  extract order, change budget.
- **Test-seam posture**: any feature with a testable surface. Sketch where its tests will attach;
  reuse an existing seam before adding one, put any new seam as high in the stack as it can go, and
  aim for the fewest seams that cover the surface. The change→test-type mapping lives in
  the classification table of `/testing:plan` (if enabled); cite it, or without that plugin
  apply standard test-design judgment. The sketch is input, not the decision: `/planning:plan`'s
  Test strategy names the test boundaries from it and its Step 5 approval settles them; a seam the
  design needs as a contract still goes in Contracts.

Round one names each of these threads whose trigger holds; test-seam's holds for any feature
with a testable surface. One waiting on an unresolved thread is named with it and asked once that
thread resolves.

## Variation-point pass

Always for `integration`, `module`, and `system`; for `library` and
`data`, when the design touches an external system or a domain category. List every variation
point (every external integration is one), ask the two questions (likelihood of a second variant,
cost of change after shipping), and open one thread per point that resolves to a verdict: abstract
now, contain now and abstract later (the default for anything external), or leave inline (internal
one-offs only). Run the leak test on every abstraction and contained boundary, and place seams
where the solution's existing architecture style already puts them. Questions, verdicts, leak test,
autonomy rule, and sources:
[`<plugin-root>/reference/variation-points.md`](../../../reference/variation-points.md).
A variation-intent answer from `/planning:interview` is settled, never re-asked.

## Collaborative canvas mode

When a thread's question is structural (module boundaries,
topology, a data shape, a flow) and the person is present, offer once to work it out on a live
canvas through `/visualization:visualize` (if enabled) in collaborative canvas mode. Offer it on no
other question. When the canvas closes, ask for the fenced form: the written design artifact stays the record.
