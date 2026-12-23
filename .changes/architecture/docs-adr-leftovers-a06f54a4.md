---
bump: patch
---

### Changed

- `/architecture:map-landscape` records a GitHub remote as `https://github.com/<owner>/<repo>`, whatever URL the checkout was cloned with.
- `/architecture:adr audit` proposes, for one decision recorded in several repositories, one kept record and the others retired with their citations moved to it.

### Fixed

- `/architecture:map-landscape` draws no edge to a repository that only a `*-test-lib.*` helper names.
- The `adr_template` example in the configuration reference uses a path outside the ADR folder, where the setting takes effect.
