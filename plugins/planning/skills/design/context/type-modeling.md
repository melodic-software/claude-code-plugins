# Type modeling: Phase 3 procedures

Read by `/planning:design` during Phase 3 before writing `type-inventory.md`.

## Call sites and operations

The phase ends with a `type-inventory.md` in which every type traces to a call site that needs it,
and each type's shape is set by the operations its busiest paths run on it. Two checks prove it:

- **Call sites before types.** From consumer code, sketch two or three brief calls into the new
  contract, written as its users will write them, before any type has a name; for a library or
  API, at least one sits inside the importing package. A type enters the inventory only if those
  calls need it, given the capabilities.
- **Operations set structure.** Each entry lists its operations (lookup by key, ordered walk,
  append, bulk replace) with the busiest-path ones flagged, and its structure is the one those
  flagged operations favor.

## Type inventory coverage

Apply [`../reference/type-discipline.md`](../reference/type-discipline.md): Phase 3 meets each of its
situations while it fills `type-inventory.md`, so find the row that matches and make its decision.

The inventory covers:

- Records, enums, strongly-typed IDs, value objects
- Contracts: interfaces with method signatures
- Read and follow the consuming project's naming conventions (interface naming, context-relative
  naming, collisions with common library types, namespaces) before naming
- Follow the project's codified design principles (e.g. Law of Demeter, dependency direction,
  disambiguating overloaded terms) where declared; otherwise low-coupling/high-cohesion defaults
- Invoke `/domain-driven-design:ubiquitous-language curate` (if enabled) via the Skill tool
  the moment a domain term resolves, so the glossary owner applies the consumer's format,
  placement, and context routing; without it, record the resolved term and rejected synonyms in
  the design artifacts

Produce: `type-inventory.md`

## Closing audit

Close Phase 3 by auditing the inventory: for each type, follow one value from where it is made to
where it is read. A fault at any stop sends that type back to the design threads.

1. **Where it is made.** When a schema, spec or migration already describes the shape, the entry
   derives from it instead of redrawing it. A value from outside the program becomes this type
   where it arrives, and nothing further in validates that input again.
2. **What it holds.** Try to write a mix of field values the domain forbids; a type that accepts it
   is too loose. For each type the design strengthened, name the function that would fail on part
   of its input without the extra strength; with none, the strength guards nothing, and that is a
   fault too.
3. **Where it is read.** Picture one more variant: every reading site must then fail to compile,
   not keep running silently. On the same path, every cast, assertion or suppression has a check
   in front of it.

Once type modeling stabilizes, run the `terminology` action ([`../actions/terminology.md`](../actions/terminology.md)) over the whole inventory; per-type
naming during modeling does not replace it.
