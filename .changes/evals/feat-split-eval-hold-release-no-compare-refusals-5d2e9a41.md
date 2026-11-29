---
bump: minor
---

### Added

- `select-cases.py --no-compare-refusals` skips the repository's `select-plugins.mjs`, so a run over a checkout that is not trusted executes none of its files. The blocks then name no refused paths.
