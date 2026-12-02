---
bump: patch
---

### Fixed

- `/docs-hygiene:audit-noise`: the table branch of the `enum-list` shape needs a slash-command token at a word start, so a table row that names a repository path (`plugins/x/y.md`) no longer reports `enum-list`.
- `/docs-hygiene:audit-noise`: the repo-wide audit's default corpus leaves out every `fixtures/` directory, `testdata/` and `__fixtures__/`, not only `evals/fixtures/`.

### Changed

- `/docs-hygiene:audit-encapsulation`, `/docs-hygiene:extract-ssot`, `/docs-hygiene:write-for-agents` and `/docs-hygiene:write-for-humans`: the "Why this skill exists" section is now "Scope", with its motivation narration cut.
