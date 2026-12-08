---
bump: patch
---

### Fixed

- `/code-tidying:tidy` Phase G dispatches a fresh-context reviewer for scope creep and conventions no linter checks, at verification level `standard` and `strict`; under `light`, the default, and `off` it dispatches none and reports `verification: skipped (<level>)`.
