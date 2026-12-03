---
bump: patch
---

### Changed

- Intake's issue refinement is now named elaboration: `refine.mjs` is `elaborate.mjs`, the `apply-refinement` activity is `apply-elaboration`, and the intake jobs and funding ids `refine-*` are `elaborate-*`. The `refine` stage and `pr-refine` keep their names, and the stored comment marker `<!-- intake-triage refinement -->` is unchanged. The comment's `**Elaboration.**` heading, its close question, the size-split decline and admission's reasons now say elaboration; the comment footers keep `Automated refinement`, since admission matches them on posted comments.
