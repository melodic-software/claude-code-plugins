# Problem space decomposition: Phase 1 scan

Read by `/planning:design` during Phase 1 after reading the Brief (or brainstorm handoff) and
consumer standards.

Scan the whole problem space broadly before diving into any single capability. For each capability
or concern:

- Domain concepts (nouns, verbs, relationships)
- Invariants (rules that must always hold)
- Storage needs (stateless? persistent? app-specific?)
- Cross-app reuse: shared-library-worthy vs app-specific, following the consuming project's
  library-organization and dependency-preference conventions when it declares them

When the work adds a requirement to existing code, ask before Phase 3: had this requirement been
known when the code was first written, which types and boundaries would it have? Take that answer
as the target shape, not the current shape with the requirement bolted on.

Produce: `capability-matrix.md` (library scope) or equivalent per scope.
