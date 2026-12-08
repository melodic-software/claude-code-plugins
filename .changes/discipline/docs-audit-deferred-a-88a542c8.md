---
bump: patch
---

### Fixed

- The correctors read the `verification` level from `discipline.yaml` in the repository's bound convention home, the file `/discipline:setup apply` writes, instead of always reading `docs/conventions/discipline.yaml`. The settings reference, the setup skill, the schema, the `lever_scope` option description and `lever_scope`'s reader name the same `<home>/discipline.yaml`.
