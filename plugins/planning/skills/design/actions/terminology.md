# Terminology pass (`terminology` action)

Read by `/planning:design` on the `terminology` action over the full type inventory, once type
modeling stabilizes:

1. Check interface-naming form and context-relative naming against the project's conventions
2. Check collisions with common library/framework type names (e.g. a bare `Result<T>` when the
   stack already ships one)
3. Check overloaded-term disambiguation and domain accuracy against the project's domain
   vocabulary
4. Record decisions in a terminology table inside `type-inventory.md`
5. Invoke `/domain-driven-design:ubiquitous-language curate` (if enabled) via the Skill tool to sync resolved
   terms and rejected synonyms into the project's glossary; the table above is the standalone
   fallback
