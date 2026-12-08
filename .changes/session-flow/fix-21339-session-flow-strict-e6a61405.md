---
bump: patch
---

### Fixed

- The session observer's hooks module type-checks under `claude plugin validate --strict`: its relative imports use the `.js` form, the reply parser narrows the finding category before returning it, and the observer tests type their engine, hooks and mocks from `claude-code` and `claude-code/testing` instead of `any`. The shared `hooks/context-zone-reader.ts` copy still reports one error until its canonical `lib/` file is fixed.
