---
bump: patch
---

### Changed

- The repository that holds the organization's ecosystem records is named by `conventions.standardsRepository` in `automation.json` first, then by `standards_repository` in `docs/conventions/source-control.yaml`. Only merged text counts, as before. `none` names no repository. An `automation.json` that holds the key and cannot be read stops the lookup with one line that gives the fix; the other file does not take its place. Reading it needs `jq` or `node`.

### Fixed

- The reference and the schema of `standards_repository` say what the babysit lane and the comment settings do: without the key, the lane merges a Dependabot update only after a review verdict of `merge`, and the comment settings read the standards repository's file in place of the repository's own. Neither behavior changed.
