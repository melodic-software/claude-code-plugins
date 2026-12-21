# Relationship to other skills

Read by `/planning:design` when checking how adjacent skills compose before, during, or after design.

| Skill | Relationship |
|-------|-------------|
| `/planning:interview` | **Before.** Locks the brief (scope + constraints); design explores the solution space within them |
| `/domain-driven-design:ubiquitous-language curate` (if enabled) | **During.** Owns project-glossary updates when design resolves domain language; not type or boundary design |
| `/visualization:visualize` (if enabled) | **During.** Owns visual-form choice and mermaid craft for a typed artifact's fenced block |
| `/naming:name-it-better` (if enabled) | **During.** Proposes candidates for a name the design leaves undecided; the human picks, and the pick is recorded in the terminology table |
| `/architecture:principles` (if enabled) | **During.** Supplies the module-design terms the topology uses when the work changes module structure (Phase 4) |
| `/architecture:improve` (if enabled) | **Before.** Finds which existing modules to reshape; design decides the new shape |
| `/architecture:adr` (if enabled) | **During.** Records the ADR for a one-way door when its thread resolves ([`../reference/reversibility.md`](../reference/reversibility.md)) |
| `/work-items:decompose` (if enabled) | **After.** Reads a typed artifact's `scope` and `dialect` label to inline it into the spec container with a provenance note, and quotes each slice's part of PLAN.md's `## Design` into that slice's body |
| `/discovery:explore` (if enabled) | **Before.** Maps existing code; design creates what should exist |
| `/discovery:research` (if enabled) | **Before + parallel.** Gathers external facts; deferred research items can run in parallel |
| `/planning:design-handoff` | **The gate.** Owns the design→plan gate criteria and the plan-ready summary |
| `/planning:plan` | **After the handoff gate.** Produces HOW; when design artifacts exist it consumes them instead of re-deriving design |
