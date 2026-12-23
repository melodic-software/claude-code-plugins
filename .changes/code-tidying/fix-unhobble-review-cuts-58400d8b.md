---
bump: patch
---

### Changed

- `/code-tidying:batch-simplify` has the simplifier agent hunt leftovers of generated code itself, and sends a separate agent for them only when the bundled `/simplify` did the work.
- `batch-simplify` and `tidy` no longer require a research step or a progress checklist before editing.

### Removed

- The `batch-simplify` checklist template.
