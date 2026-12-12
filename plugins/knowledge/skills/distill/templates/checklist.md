# distill checklist

Copy into `<plugin-data>/{project-slug}/{target-skill-slug}/{book-slug}-checklist.md`. Derive both slugs per SKILL.md Phase 1.4 (`{project-slug}` is the progress key `work-root.mjs --progress-key` prints). Tick as each phase completes; the ticked state is the cross-session resume pointer.

## Phases

- [ ] Phase 1, Setup: book file path; output skill target (existing skill to extend OR new skill creation); chapter list extracted
- [ ] Phase 2, Chapter-by-chapter distillation: per-chapter pass; key claim extraction; citation back to page/section
- [ ] Phase 3, Shared file merges: merge `{concept}-{author}.md` files whose concept several authors cover
- [ ] Phase 4, SKILL.md update: integrate distilled content into the target skill body or `reference/` files; respect the 500-line SKILL.md cap + progressive disclosure
- [ ] Phase 5, Quality polish: cross-references resolve; routing-table stress test; quick decision guide complete; web corpus test for a corpus

## Skip criteria

- Phase 3 SKIPPED for single-chapter or thin books
